const pool = require('../config/db');
const { asyncHandler } = require('../middleware/errorHandler');

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

exports.listStudents = asyncHandler(async (req, res) => {
  const { search, batch_id, include_inactive } = req.query;

  const conditions = [];
  const params = [];

  if (include_inactive !== 'true') {
    conditions.push('s.is_active = 1');
  }
  if (batch_id && batch_id !== 'all') {
    const bId = Number(batch_id);
    if (!Number.isInteger(bId) || bId <= 0) {
      return res.status(400).json({ error: 'Invalid batch_id' });
    }
    conditions.push('s.batch_id = ?');
    params.push(bId);
  }
  if (search && String(search).trim() !== '') {
    const term = `%${String(search).trim()}%`;
    conditions.push('(s.name LIKE ? OR s.parent_name LIKE ? OR s.parent_phone LIKE ?)');
    params.push(term, term, term);
  }

  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';
  const [rows] = await pool.execute(
    `SELECT s.id, s.name, s.phone, s.parent_name, s.parent_phone, s.batch_id,
            b.name AS batch_name, b.monthly_fee, s.joining_date, s.is_active, s.created_at
     FROM students s
     INNER JOIN batches b ON b.id = s.batch_id
     ${whereClause}
     ORDER BY s.is_active DESC, s.name ASC`,
    params
  );

  return res.json({ students: rows });
});

exports.getStudent = asyncHandler(async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid student ID' });
  }

  const [rows] = await pool.execute(
    `SELECT s.id, s.name, s.phone, s.parent_name, s.parent_phone, s.batch_id,
            b.name AS batch_name, b.monthly_fee, s.joining_date, s.is_active, s.created_at
     FROM students s
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE s.id = ? LIMIT 1`,
    [id]
  );
  if (rows.length === 0) {
    return res.status(404).json({ error: 'Student not found' });
  }
  return res.json({ student: rows[0] });
});

exports.createStudent = asyncHandler(async (req, res) => {
  const { name, phone, parent_name, parent_phone, batch_id, joining_date } = req.body || {};

  if (!name || typeof name !== 'string' || name.trim().length < 2) {
    return res.status(400).json({ error: 'Student name is required (min 2 characters)' });
  }
  if (!parent_name || typeof parent_name !== 'string' || parent_name.trim().length < 2) {
    return res.status(400).json({ error: 'Parent name is required' });
  }
  if (!parent_phone || typeof parent_phone !== 'string' || parent_phone.trim().length < 6) {
    return res.status(400).json({ error: 'Valid parent phone number is required' });
  }
  const bId = Number(batch_id);
  if (!Number.isInteger(bId) || bId <= 0) {
    return res.status(400).json({ error: 'Valid batch_id is required' });
  }

  const today = new Date().toISOString().slice(0, 10);
  const joinDate = joining_date && DATE_RE.test(joining_date) ? joining_date : today;

  const [batchCheck] = await pool.execute('SELECT id FROM batches WHERE id = ? LIMIT 1', [bId]);
  if (batchCheck.length === 0) {
    return res.status(400).json({ error: 'Selected batch does not exist' });
  }

  const [result] = await pool.execute(
    `INSERT INTO students (name, phone, parent_name, parent_phone, batch_id, joining_date, is_active)
     VALUES (?, ?, ?, ?, ?, ?, 1)`,
    [
      name.trim(),
      phone ? String(phone).trim() || null : null,
      parent_name.trim(),
      parent_phone.trim(),
      bId,
      joinDate,
    ]
  );

  const [rows] = await pool.execute(
    `SELECT s.id, s.name, s.phone, s.parent_name, s.parent_phone, s.batch_id,
            b.name AS batch_name, b.monthly_fee, s.joining_date, s.is_active, s.created_at
     FROM students s
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE s.id = ? LIMIT 1`,
    [result.insertId]
  );
  return res.status(201).json({ student: rows[0] });
});

exports.updateStudent = asyncHandler(async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid student ID' });
  }

  const { name, phone, parent_name, parent_phone, batch_id, joining_date, is_active } = req.body || {};

  if (!name || typeof name !== 'string' || name.trim().length < 2) {
    return res.status(400).json({ error: 'Student name is required (min 2 characters)' });
  }
  if (!parent_name || typeof parent_name !== 'string' || parent_name.trim().length < 2) {
    return res.status(400).json({ error: 'Parent name is required' });
  }
  if (!parent_phone || typeof parent_phone !== 'string' || parent_phone.trim().length < 6) {
    return res.status(400).json({ error: 'Valid parent phone number is required' });
  }
  const bId = Number(batch_id);
  if (!Number.isInteger(bId) || bId <= 0) {
    return res.status(400).json({ error: 'Valid batch_id is required' });
  }
  if (!joining_date || !DATE_RE.test(joining_date)) {
    return res.status(400).json({ error: 'Valid joining_date (YYYY-MM-DD) is required' });
  }

  const activeFlag = is_active === undefined ? 1 : is_active ? 1 : 0;

  const [result] = await pool.execute(
    `UPDATE students
     SET name = ?, phone = ?, parent_name = ?, parent_phone = ?, batch_id = ?, joining_date = ?, is_active = ?
     WHERE id = ?`,
    [
      name.trim(),
      phone ? String(phone).trim() || null : null,
      parent_name.trim(),
      parent_phone.trim(),
      bId,
      joining_date,
      activeFlag,
      id,
    ]
  );
  if (result.affectedRows === 0) {
    return res.status(404).json({ error: 'Student not found' });
  }

  const [rows] = await pool.execute(
    `SELECT s.id, s.name, s.phone, s.parent_name, s.parent_phone, s.batch_id,
            b.name AS batch_name, b.monthly_fee, s.joining_date, s.is_active, s.created_at
     FROM students s
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE s.id = ? LIMIT 1`,
    [id]
  );
  return res.json({ student: rows[0] });
});

exports.softDeleteStudent = asyncHandler(async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid student ID' });
  }

  const [result] = await pool.execute(
    'UPDATE students SET is_active = 0 WHERE id = ?',
    [id]
  );
  if (result.affectedRows === 0) {
    return res.status(404).json({ error: 'Student not found' });
  }
  return res.json({ ok: true, id, is_active: 0 });
});
