const express = require('express');
const attendanceController = require('../controllers/attendanceController');
const authMiddleware = require('../middleware/auth');

const router = express.Router();

router.use(authMiddleware);
router.get('/', attendanceController.getBatchAttendance);
router.post('/bulk', attendanceController.saveBulkAttendance);
router.get('/student/:id', attendanceController.getStudentAttendanceHistory);

module.exports = router;
