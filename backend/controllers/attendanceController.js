const pool = require('../config/db');
const { asyncHandler } = require('../middleware/errorHandler');

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const VALID_STATUSES = new Set(['present', 'absent', 'late']);

exports.getBatchAttendance = asyncHandler(async (req, res) => {
  const { batch_id, date } = req.query;

  const bId = Number(batch_id);
  if (!Number.isInteger(bId) || bId <= 0) {
    return res.status(400).json({ error: 'Valid batch_id query parameter is required' });
  }
  if (!date || !DATE_RE.test(String(date))) {
    return res.status(400).json({ error: 'Valid date query parameter (YYYY-MM-DD) is required' });
  }
  const targetDate = String(date);

  const [holidayRows] = await pool.execute(
    'SELECT id, date, title, description, type FROM holidays WHERE date = ? LIMIT 1',
    [targetDate]
  );

  const [rows] = await pool.execute(
    `SELECT s.id AS student_id, s.name, s.phone, s.parent_name, s.parent_phone,
            a.status
     FROM students s
     LEFT JOIN attendance a ON a.student_id = s.id AND a.date = ?
     WHERE s.batch_id = ? AND s.is_active = 1
     ORDER BY s.name ASC`,
    [targetDate, bId]
  );

  return res.json({
    date: targetDate,
    batch_id: bId,
    holiday: holidayRows[0] || null,
    students: rows,
  });
});

exports.saveBulkAttendance = asyncHandler(async (req, res) => {
  const { date, records, override_holiday } = req.body || {};

  if (!date || !DATE_RE.test(String(date))) {
    return res.status(400).json({ error: 'Valid date (YYYY-MM-DD) is required' });
  }
  if (!Array.isArray(records) || records.length === 0) {
    return res.status(400).json({ error: 'Attendance records array cannot be empty' });
  }

  for (const item of records) {
    const sId = Number(item && item.student_id);
    if (!Number.isInteger(sId) || sId <= 0 || !item.status || !VALID_STATUSES.has(item.status)) {
      return res.status(400).json({
        error: 'Each record must include a valid student_id and status (present, absent, late)',
      });
    }
  }

  const [holidayRows] = await pool.execute(
    'SELECT id, date, title, description, type FROM holidays WHERE date = ? LIMIT 1',
    [date]
  );
  if (holidayRows.length > 0 && !override_holiday) {
    return res.status(409).json({
      error: `Selected date is marked as a holiday: ${holidayRows[0].title}`,
      is_holiday: true,
      holiday: holidayRows[0],
    });
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    for (const item of records) {
      await conn.execute(
        `INSERT INTO attendance (student_id, date, status)
         VALUES (?, ?, ?)
         ON DUPLICATE KEY UPDATE status = VALUES(status)`,
        [Number(item.student_id), date, item.status]
      );
    }
    await conn.commit();
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }

  return res.json({
    ok: true,
    date,
    saved_count: records.length,
  });
});

exports.getStudentAttendanceHistory = asyncHandler(async (req, res) => {
  const studentId = Number(req.params.id);
  if (!Number.isInteger(studentId) || studentId <= 0) {
    return res.status(400).json({ error: 'Invalid student ID' });
  }

  const now = new Date();
  const month = req.query.month ? Number(req.query.month) : now.getMonth() + 1;
  const year = req.query.year ? Number(req.query.year) : now.getFullYear();

  if (!Number.isInteger(month) || month < 1 || month > 12) {
    return res.status(400).json({ error: 'Invalid month (1-12)' });
  }
  if (!Number.isInteger(year) || year < 2000 || year > 2100) {
    return res.status(400).json({ error: 'Invalid year' });
  }

  const [studentRows] = await pool.execute(
    `SELECT s.id, s.name, s.phone, s.parent_name, s.parent_phone, s.batch_id, b.name AS batch_name
     FROM students s
     INNER JOIN batches b ON b.id = s.batch_id
     WHERE s.id = ? LIMIT 1`,
    [studentId]
  );
  if (studentRows.length === 0) {
    return res.status(404).json({ error: 'Student not found' });
  }

  const [records] = await pool.execute(
    `SELECT id, date, status
     FROM attendance
     WHERE student_id = ? AND MONTH(date) = ? AND YEAR(date) = ?
     ORDER BY date ASC`,
    [studentId, month, year]
  );

  const totalDays = records.length;
  const presentDays = records.filter((r) => r.status === 'present').length;
  const absentDays = records.filter((r) => r.status === 'absent').length;
  const lateDays = records.filter((r) => r.status === 'late').length;
  const percentage = totalDays > 0 ? Number(((presentDays / totalDays) * 100).toFixed(1)) : 0;

  return res.json({
    student: studentRows[0],
    month,
    year,
    summary: {
      total_days: totalDays,
      present_days: presentDays,
      absent_days: absentDays,
      late_days: lateDays,
      percentage,
    },
    records,
  });
});
