require('dotenv').config();
const fs = require('fs');
const path = require('path');
const express = require('express');
const cors = require('cors');

const authRoutes = require('./routes/auth');
const dashboardRoutes = require('./routes/dashboard');
const batchRoutes = require('./routes/batches');
const studentRoutes = require('./routes/students');
const attendanceRoutes = require('./routes/attendance');
const feeRoutes = require('./routes/fees');
const holidayRoutes = require('./routes/holidays');
const reportRoutes = require('./routes/reports');
const { errorHandler } = require('./middleware/errorHandler');

const app = express();

app.use(cors());
app.use(express.json());

app.get('/health', (_req, res) => {
  res.json({ ok: true, service: 'coaching-manager-api' });
});

app.use('/auth', authRoutes);
app.use('/dashboard', dashboardRoutes);
app.use('/batches', batchRoutes);
app.use('/students', studentRoutes);
app.use('/attendance', attendanceRoutes);
app.use('/fees', feeRoutes);
app.use('/holidays', holidayRoutes);
app.use('/reports', reportRoutes);

// Serve built Flutter Web app when available so a single port/link works on phones
const flutterWebDir = path.join(__dirname, '..', 'flutter_app', 'build', 'web');
if (fs.existsSync(flutterWebDir)) {
  app.use(express.static(flutterWebDir));
  app.get('/', (_req, res) => {
    res.sendFile(path.join(flutterWebDir, 'index.html'));
  });
}

app.use((_req, res) => {
  res.status(404).json({ error: 'Endpoint not found' });
});

app.use(errorHandler);

const PORT = Number(process.env.PORT || 5000);
const HOST = process.env.HOST || '0.0.0.0';

if (require.main === module) {
  app.listen(PORT, HOST, () => {
    console.log(`Coaching Manager API running on http://localhost:${PORT}`);
  });
}

module.exports = app;
