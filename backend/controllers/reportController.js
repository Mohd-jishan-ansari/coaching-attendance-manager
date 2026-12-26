const pool = require('../config/db');
const { asyncHandler } = require('../middleware/errorHandler');

exports.getMonthlyReport = asyncHandler(async (req, res) => {
  const now = new Date();
  const month = req.query.month ? Number(req.query.month) : now.getMonth() + 1;
  const year = req.query.year ? Number(req.query.year) : now.getFullYear();

  if (!Number.isInteger(month) || month < 1 || month > 12) {
    return res.status(400).json({ error: 'Invalid month (1-12)' });
  }
  if (!Number.isInteger(year) || year < 2000 || year > 2100) {
    return res.status(400).json({ error: 'Invalid year' });
  }

  // Ensure fee records exist for all active students in this month
  await pool.execute(
    `INSERT IGNORE INTO fees (student_id, month, year, amount, status)
     SELECT s.id, ?, ?, b.monthly_fee, 'unpaid'
     FROM students s
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE s.is_active = 1`,
    [month, year]
  );

  const [attendanceRows] = await pool.execute(
    `SELECT s.id AS student_id, s.name AS student_name, b.name AS batch_name,
            COUNT(a.id) AS total_days,
            COALESCE(SUM(CASE WHEN a.status = 'present' THEN 1 ELSE 0 END), 0) AS present_days,
            COALESCE(SUM(CASE WHEN a.status = 'absent' THEN 1 ELSE 0 END), 0) AS absent_days,
            COALESCE(SUM(CASE WHEN a.status = 'late' THEN 1 ELSE 0 END), 0) AS late_days
     FROM students s
     INNER JOIN batches b ON b.id = s.batch_id
     LEFT JOIN attendance a
       ON a.student_id = s.id AND MONTH(a.date) = ? AND YEAR(a.date) = ?
     WHERE s.is_active = 1
     GROUP BY s.id, s.name, b.name
     ORDER BY b.name ASC, s.name ASC`,
    [month, year]
  );

  const attendanceSummary = attendanceRows.map((row) => {
    const total = Number(row.total_days || 0);
    const present = Number(row.present_days || 0);
    const absent = Number(row.absent_days || 0);
    const late = Number(row.late_days || 0);
    return {
      student_id: row.student_id,
      student_name: row.student_name,
      batch_name: row.batch_name,
      total_days: total,
      present_days: present,
      absent_days: absent,
      late_days: late,
      percentage: total > 0 ? Number(((present / total) * 100).toFixed(1)) : 0,
    };
  });

  const [feeRows] = await pool.execute(
    `SELECT f.id, s.name AS student_name, b.name AS batch_name,
            f.amount, f.status, f.paid_date, f.payment_mode
     FROM fees f
     INNER JOIN students s ON s.id = f.student_id
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE f.month = ? AND f.year = ? AND s.is_active = 1
     ORDER BY f.status ASC, s.name ASC`,
    [month, year]
  );

  let collectedAmount = 0;
  let pendingAmount = 0;
  let paidCount = 0;
  let unpaidCount = 0;
  for (const f of feeRows) {
    const amt = Number(f.amount || 0);
    if (f.status === 'paid') {
      collectedAmount += amt;
      paidCount += 1;
    } else {
      pendingAmount += amt;
      unpaidCount += 1;
    }
  }

  return res.json({
    month,
    year,
    attendance_summary: attendanceSummary,
    fee_summary: {
      paid_count: paidCount,
      unpaid_count: unpaidCount,
      collected_amount: collectedAmount,
      pending_amount: pendingAmount,
      total_amount: collectedAmount + pendingAmount,
      records: feeRows,
    },
  });
});
