const pool = require('../config/db');
const { asyncHandler } = require('../middleware/errorHandler');

exports.listBatches = asyncHandler(async (req, res) => {
  const [rows] = await pool.execute(
    `SELECT b.id, b.name, b.timing, b.monthly_fee, b.created_at,
            COUNT(CASE WHEN s.is_active = 1 THEN 1 END) AS student_count
     FROM batches b
     LEFT JOIN students s ON s.batch_id = b.id
     GROUP BY b.id
     ORDER BY b.name ASC`
  );
  return res.json({ batches: rows });
});

exports.createBatch = asyncHandler(async (req, res) => {
  const { name, timing, monthly_fee } = req.body || {};

  if (!name || typeof name !== 'string' || name.trim().length < 2) {
    return res.status(400).json({ error: 'Batch name is required (min 2 characters)' });
  }
  if (!timing || typeof timing !== 'string' || timing.trim().length < 2) {
    return res.status(400).json({ error: 'Batch timing is required' });
  }
  const feeNum = Number(monthly_fee);
  if (!Number.isFinite(feeNum) || feeNum < 0) {
    return res.status(400).json({ error: 'Monthly fee must be a valid non-negative number' });
  }

  const [result] = await pool.execute(
    'INSERT INTO batches (name, timing, monthly_fee) VALUES (?, ?, ?)',
    [name.trim(), timing.trim(), feeNum]
  );

  const [rows] = await pool.execute(
    'SELECT id, name, timing, monthly_fee, created_at, 0 AS student_count FROM batches WHERE id = ?',
    [result.insertId]
  );
  return res.status(201).json({ batch: rows[0] });
});

exports.updateBatch = asyncHandler(async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid batch ID' });
  }

  const { name, timing, monthly_fee } = req.body || {};
  if (!name || typeof name !== 'string' || name.trim().length < 2) {
    return res.status(400).json({ error: 'Batch name is required (min 2 characters)' });
  }
  if (!timing || typeof timing !== 'string' || timing.trim().length < 2) {
    return res.status(400).json({ error: 'Batch timing is required' });
  }
  const feeNum = Number(monthly_fee);
  if (!Number.isFinite(feeNum) || feeNum < 0) {
    return res.status(400).json({ error: 'Monthly fee must be a valid non-negative number' });
  }

  const [result] = await pool.execute(
    'UPDATE batches SET name = ?, timing = ?, monthly_fee = ? WHERE id = ?',
    [name.trim(), timing.trim(), feeNum, id]
  );
  if (result.affectedRows === 0) {
    return res.status(404).json({ error: 'Batch not found' });
  }

  const [rows] = await pool.execute(
    `SELECT b.id, b.name, b.timing, b.monthly_fee, b.created_at,
            COUNT(CASE WHEN s.is_active = 1 THEN 1 END) AS student_count
     FROM batches b
     LEFT JOIN students s ON s.batch_id = b.id
     WHERE b.id = ?
     GROUP BY b.id`,
    [id]
  );
  return res.json({ batch: rows[0] });
});

exports.deleteBatch = asyncHandler(async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid batch ID' });
  }

  const [[countRow]] = await pool.execute(
    'SELECT COUNT(*) AS cnt FROM students WHERE batch_id = ?',
    [id]
  );
  if (Number(countRow.cnt) > 0) {
    return res.status(409).json({
      error: 'Cannot delete batch that has assigned students. Reassign students first.',
    });
  }

  const [result] = await pool.execute('DELETE FROM batches WHERE id = ?', [id]);
  if (result.affectedRows === 0) {
    return res.status(404).json({ error: 'Batch not found' });
  }
  return res.json({ ok: true });
});
