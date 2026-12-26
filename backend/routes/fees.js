const express = require('express');
const feeController = require('../controllers/feeController');
const authMiddleware = require('../middleware/auth');

const router = express.Router();

router.use(authMiddleware);
router.get('/', feeController.listFees);
router.post('/generate', feeController.generateFees);
router.put('/:id/pay', feeController.markFeePaid);
router.put('/:id/unpay', feeController.markFeeUnpaid);
router.get('/student/:id', feeController.getStudentFeeHistory);

module.exports = router;
