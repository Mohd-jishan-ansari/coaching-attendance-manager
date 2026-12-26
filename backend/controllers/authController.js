const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const pool = require('../config/db');
const { asyncHandler } = require('../middleware/errorHandler');

exports.login = asyncHandler(async (req, res) => {
  const { username, password } = req.body || {};

  if (!username || typeof username !== 'string' || !password || typeof password !== 'string') {
    return res.status(400).json({ error: 'Username and password are required' });
  }

  const trimmedUsername = username.trim();
  const [rows] = await pool.execute(
    'SELECT id, username, password_hash, created_at FROM admins WHERE username = ? LIMIT 1',
    [trimmedUsername]
  );

  if (rows.length === 0) {
    return res.status(401).json({ error: 'Invalid username or password' });
  }

  const admin = rows[0];
  const valid = await bcrypt.compare(password, admin.password_hash);
  if (!valid) {
    return res.status(401).json({ error: 'Invalid username or password' });
  }

  const token = jwt.sign(
    { id: admin.id, username: admin.username },
    process.env.JWT_SECRET || 'dev_secret_change_me',
    { expiresIn: process.env.JWT_EXPIRES_IN || '30d' }
  );

  return res.json({
    token,
    admin: {
      id: admin.id,
      username: admin.username,
    },
  });
});

exports.me = asyncHandler(async (req, res) => {
  return res.json({ admin: req.admin });
});

exports.changePassword = asyncHandler(async (req, res) => {
  const { current_password, new_password } = req.body || {};

  if (!current_password || typeof current_password !== 'string') {
    return res.status(400).json({ error: 'Current password is required' });
  }
  if (!new_password || typeof new_password !== 'string' || new_password.length < 6) {
    return res.status(400).json({ error: 'New password must be at least 6 characters' });
  }

  const [rows] = await pool.execute(
    'SELECT id, password_hash FROM admins WHERE id = ? LIMIT 1',
    [req.admin.id]
  );
  if (rows.length === 0) {
    return res.status(404).json({ error: 'Admin account not found' });
  }

  const valid = await bcrypt.compare(current_password, rows[0].password_hash);
  if (!valid) {
    return res.status(401).json({ error: 'Current password is incorrect' });
  }

  const newHash = await bcrypt.hash(new_password, 10);
  await pool.execute('UPDATE admins SET password_hash = ? WHERE id = ?', [newHash, req.admin.id]);

  return res.json({ ok: true });
});
