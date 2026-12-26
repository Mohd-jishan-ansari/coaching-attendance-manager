const pool = require('../config/db');
const { asyncHandler } = require('../middleware/errorHandler');

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const VALID_TYPES = new Set(['holiday', 'exam', 'event']);

exports.listHolidays = asyncHandler(async (req, res) => {
  const [rows] = await pool.execute(
    'SELECT id, date, title, description, type FROM holidays ORDER BY date ASC'
  );
  return res.json({ holidays: rows });
});

exports.createHoliday = asyncHandler(async (req, res) => {
  const { date, title, description, type } = req.body || {};

  if (!date || !DATE_RE.test(String(date))) {
    return res.status(400).json({ error: 'Valid holiday date (YYYY-MM-DD) is required' });
  }
  if (!title || typeof title !== 'string' || title.trim().length < 2) {
    return res.status(400).json({ error: 'Holiday title is required (min 2 characters)' });
  }
  const resolvedType = type && VALID_TYPES.has(type) ? type : 'holiday';

  const [result] = await pool.execute(
    'INSERT INTO holidays (date, title, description, type) VALUES (?, ?, ?, ?)',
    [date, title.trim(), description ? String(description).trim() || null : null, resolvedType]
  );

  const [rows] = await pool.execute(
    'SELECT id, date, title, description, type FROM holidays WHERE id = ? LIMIT 1',
    [result.insertId]
  );
  return res.status(201).json({ holiday: rows[0] });
});

exports.updateHoliday = asyncHandler(async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid holiday ID' });
  }

  const { date, title, description, type } = req.body || {};
  if (!date || !DATE_RE.test(String(date))) {
    return res.status(400).json({ error: 'Valid holiday date (YYYY-MM-DD) is required' });
  }
  if (!title || typeof title !== 'string' || title.trim().length < 2) {
    return res.status(400).json({ error: 'Holiday title is required (min 2 characters)' });
  }
  const resolvedType = type && VALID_TYPES.has(type) ? type : 'holiday';

  const [result] = await pool.execute(
    'UPDATE holidays SET date = ?, title = ?, description = ?, type = ? WHERE id = ?',
    [date, title.trim(), description ? String(description).trim() || null : null, resolvedType, id]
  );

  if (result.affectedRows === 0) {
    return res.status(404).json({ error: 'Holiday not found' });
  }

  const [rows] = await pool.execute(
    'SELECT id, date, title, description, type FROM holidays WHERE id = ? LIMIT 1',
    [id]
  );
  return res.json({ holiday: rows[0] });
});

exports.deleteHoliday = asyncHandler(async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid holiday ID' });
  }

  const [result] = await pool.execute('DELETE FROM holidays WHERE id = ?', [id]);
  if (result.affectedRows === 0) {
    return res.status(404).json({ error: 'Holiday not found' });
  }
  return res.json({ ok: true });
});
