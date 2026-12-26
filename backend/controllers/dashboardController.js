const pool = require('../config/db');
const { asyncHandler } = require('../middleware/errorHandler');

function getTodayIso() {
  const now = new Date();
  const y = now.getFullYear();
  const m = String(now.getMonth() + 1).padStart(2, '0');
  const d = String(now.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

exports.getSummary = asyncHandler(async (req, res) => {
  const today = getTodayIso();
  const now = new Date();
  const currentMonth = now.getMonth() + 1;
  const currentYear = now.getFullYear();

  const [[studentRow]] = await pool.execute(
    'SELECT COUNT(*) AS total_students FROM students WHERE is_active = 1'
  );

  const [[attRow]] = await pool.execute(
    `SELECT
       COALESCE(SUM(CASE WHEN a.status = 'present' THEN 1 ELSE 0 END), 0) AS present_today,
       COALESCE(SUM(CASE WHEN a.status = 'absent' THEN 1 ELSE 0 END), 0) AS absent_today,
       COALESCE(SUM(CASE WHEN a.status = 'late' THEN 1 ELSE 0 END), 0) AS late_today
     FROM attendance a
     INNER JOIN students s ON s.id = a.student_id
     WHERE a.date = ? AND s.is_active = 1`,
    [today]
  );

  // Auto-ensure fee records exist for active students for current month so unpaid count is accurate
  await pool.execute(
    `INSERT IGNORE INTO fees (student_id, month, year, amount, status)
     SELECT s.id, ?, ?, b.monthly_fee, 'unpaid'
     FROM students s
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE s.is_active = 1`,
    [currentMonth, currentYear]
  );

  const [[feeRow]] = await pool.execute(
    `SELECT
       COALESCE(SUM(CASE WHEN f.status = 'unpaid' THEN 1 ELSE 0 END), 0) AS unpaid_fee_count,
       COALESCE(SUM(CASE WHEN f.status = 'paid' THEN 1 ELSE 0 END), 0) AS paid_fee_count,
       COALESCE(SUM(CASE WHEN f.status = 'paid' THEN f.amount ELSE 0 END), 0) AS collected_amount,
       COALESCE(SUM(CASE WHEN f.status = 'unpaid' THEN f.amount ELSE 0 END), 0) AS pending_amount
     FROM fees f
     INNER JOIN students s ON s.id = f.student_id
     WHERE f.month = ? AND f.year = ? AND s.is_active = 1`,
    [currentMonth, currentYear]
  );

  const [holidayRows] = await pool.execute(
    'SELECT id, date, title, description, type FROM holidays WHERE date = ? LIMIT 1',
    [today]
  );

  return res.json({
    today,
    month: currentMonth,
    year: currentYear,
    total_students: Number(studentRow.total_students || 0),
    present_today: Number(attRow.present_today || 0),
    absent_today: Number(attRow.absent_today || 0),
    late_today: Number(attRow.late_today || 0),
    unpaid_fee_count: Number(feeRow.unpaid_fee_count || 0),
    paid_fee_count: Number(feeRow.paid_fee_count || 0),
    collected_amount: Number(feeRow.collected_amount || 0),
    pending_amount: Number(feeRow.pending_amount || 0),
    today_holiday: holidayRows[0] || null,
  });
});
