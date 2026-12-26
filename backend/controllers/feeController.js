const pool = require('../config/db');
const { asyncHandler } = require('../middleware/errorHandler');

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const VALID_MODES = new Set(['Cash', 'UPI', 'Bank']);

function parseMonthYear(monthInput, yearInput) {
  const now = new Date();
  const month = monthInput !== undefined ? Number(monthInput) : now.getMonth() + 1;
  const year = yearInput !== undefined ? Number(yearInput) : now.getFullYear();
  if (!Number.isInteger(month) || month < 1 || month > 12) {
    return null;
  }
  if (!Number.isInteger(year) || year < 2000 || year > 2100) {
    return null;
  }
  return { month, year };
}

async function generateMissingFees(month, year) {
  const [result] = await pool.execute(
    `INSERT IGNORE INTO fees (student_id, month, year, amount, status)
     SELECT s.id, ?, ?, b.monthly_fee, 'unpaid'
     FROM students s
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE s.is_active = 1`,
    [month, year]
  );
  return result.affectedRows || 0;
}

exports.listFees = asyncHandler(async (req, res) => {
  const parsed = parseMonthYear(req.query.month, req.query.year);
  if (!parsed) {
    return res.status(400).json({ error: 'Valid month (1-12) and year are required' });
  }
  const { month, year } = parsed;
  const statusFilter = req.query.status ? String(req.query.status).toLowerCase() : 'all';
  const batchId = req.query.batch_id && req.query.batch_id !== 'all' ? Number(req.query.batch_id) : null;
  const search = req.query.search ? String(req.query.search).trim() : '';

  if (!['all', 'paid', 'unpaid'].includes(statusFilter)) {
    return res.status(400).json({ error: 'Invalid status filter (all, paid, unpaid)' });
  }

  // Auto-generate unpaid fee records for all active students when a month is opened
  await generateMissingFees(month, year);

  const conditions = ['f.month = ?', 'f.year = ?', 's.is_active = 1'];
  const params = [month, year];

  if (batchId && Number.isInteger(batchId)) {
    conditions.push('s.batch_id = ?');
    params.push(batchId);
  }
  if (search) {
    const term = `%${search}%`;
    conditions.push('(s.name LIKE ? OR s.parent_name LIKE ?)');
    params.push(term, term);
  }

  // Fetch all matching month records first to compute accurate totals regardless of status chip
  const [allRows] = await pool.execute(
    `SELECT f.id, f.student_id, f.month, f.year, f.amount, f.status,
            f.paid_date, f.payment_mode, f.note,
            s.name AS student_name, s.phone AS student_phone,
            s.parent_name, s.parent_phone, s.batch_id, b.name AS batch_name
     FROM fees f
     INNER JOIN students s ON s.id = f.student_id
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE ${conditions.join(' AND ')}
     ORDER BY f.status ASC, s.name ASC`,
    params
  );

  let collectedAmount = 0;
  let pendingAmount = 0;
  let paidCount = 0;
  let unpaidCount = 0;

  for (const row of allRows) {
    const amt = Number(row.amount || 0);
    if (row.status === 'paid') {
      collectedAmount += amt;
      paidCount += 1;
    } else {
      pendingAmount += amt;
      unpaidCount += 1;
    }
  }

  const filtered =
    statusFilter === 'all' ? allRows : allRows.filter((r) => r.status === statusFilter);

  return res.json({
    month,
    year,
    totals: {
      total_amount: collectedAmount + pendingAmount,
      collected_amount: collectedAmount,
      pending_amount: pendingAmount,
      paid_count: paidCount,
      unpaid_count: unpaidCount,
    },
    fees: filtered,
  });
});

exports.generateFees = asyncHandler(async (req, res) => {
  const { month, year } = req.body || {};
  const parsed = parseMonthYear(month, year);
  if (!parsed) {
    return res.status(400).json({ error: 'Valid month (1-12) and year are required' });
  }
  const createdCount = await generateMissingFees(parsed.month, parsed.year);
  return res.status(201).json({
    ok: true,
    month: parsed.month,
    year: parsed.year,
    created_count: createdCount,
  });
});

exports.markFeePaid = asyncHandler(async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid fee ID' });
  }

  const { payment_mode, paid_date, note } = req.body || {};
  const mode = payment_mode && VALID_MODES.has(payment_mode) ? payment_mode : 'Cash';
  const today = new Date().toISOString().slice(0, 10);
  const resolvedDate = paid_date && DATE_RE.test(paid_date) ? paid_date : today;
  const resolvedNote = note ? String(note).trim().slice(0, 255) || null : null;

  const [result] = await pool.execute(
    `UPDATE fees
     SET status = 'paid', paid_date = ?, payment_mode = ?, note = ?
     WHERE id = ?`,
    [resolvedDate, mode, resolvedNote, id]
  );

  if (result.affectedRows === 0) {
    return res.status(404).json({ error: 'Fee record not found' });
  }

  const [rows] = await pool.execute(
    `SELECT f.id, f.student_id, f.month, f.year, f.amount, f.status,
            f.paid_date, f.payment_mode, f.note,
            s.name AS student_name, s.parent_name, s.parent_phone, b.name AS batch_name
     FROM fees f
     INNER JOIN students s ON s.id = f.student_id
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE f.id = ? LIMIT 1`,
    [id]
  );

  return res.json({ fee: rows[0] });
});

exports.markFeeUnpaid = asyncHandler(async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid fee ID' });
  }

  const [result] = await pool.execute(
    `UPDATE fees
     SET status = 'unpaid', paid_date = NULL, payment_mode = NULL, note = NULL
     WHERE id = ?`,
    [id]
  );

  if (result.affectedRows === 0) {
    return res.status(404).json({ error: 'Fee record not found' });
  }

  const [rows] = await pool.execute(
    `SELECT f.id, f.student_id, f.month, f.year, f.amount, f.status,
            f.paid_date, f.payment_mode, f.note,
            s.name AS student_name, s.parent_name, s.parent_phone, b.name AS batch_name
     FROM fees f
     INNER JOIN students s ON s.id = f.student_id
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE f.id = ? LIMIT 1`,
    [id]
  );

  return res.json({ fee: rows[0] });
});

exports.getStudentFeeHistory = asyncHandler(async (req, res) => {
  const studentId = Number(req.params.id);
  if (!Number.isInteger(studentId) || studentId <= 0) {
    return res.status(400).json({ error: 'Invalid student ID' });
  }

  const [studentRows] = await pool.execute(
    `SELECT s.id, s.name, s.parent_name, s.parent_phone, b.name AS batch_name, b.monthly_fee
     FROM students s
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE s.id = ? LIMIT 1`,
    [studentId]
  );
  if (studentRows.length === 0) {
    return res.status(404).json({ error: 'Student not found' });
  }

  const [rows] = await pool.execute(
    `SELECT id, student_id, month, year, amount, status, paid_date, payment_mode, note
     FROM fees
     WHERE student_id = ?
     ORDER BY year DESC, month DESC`,
    [studentId]
  );

  return res.json({
    student: studentRows[0],
    fees: rows,
  });
});
