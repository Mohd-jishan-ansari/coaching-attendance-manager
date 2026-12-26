import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';

class FeesProvider extends ChangeNotifier {
  final ApiService _api;

  int _month = DateTime.now().month;
  int _year = DateTime.now().year;
  String _statusFilter = 'all';
  int? _batchId;
  String _search = '';

  List<FeeModel> _fees = [];
  FeeTotalsModel _totals = const FeeTotalsModel(
    totalAmount: 0,
    collectedAmount: 0,
    pendingAmount: 0,
    paidCount: 0,
    unpaidCount: 0,
  );
  bool _isLoading = false;
  String? _error;

  FeesProvider(this._api);

  int get month => _month;
  int get year => _year;
  String get statusFilter => _statusFilter;
  int? get batchId => _batchId;
  String get search => _search;
  List<FeeModel> get fees => _fees;
  FeeTotalsModel get totals => _totals;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> loadFees() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.getFees(
        month: _month,
        year: _year,
        status: _statusFilter,
        batchId: _batchId,
        search: _search,
      );
      _totals = res.totals;
      _fees = res.fees;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setPeriod(int month, int year) {
    _month = month;
    _year = year;
    loadFees();
  }

  void setStatusFilter(String status) {
    _statusFilter = status;
    loadFees();
  }

  void setBatchFilter(int? batchId) {
    _batchId = batchId;
    loadFees();
  }

  void setSearch(String search) {
    _search = search;
    loadFees();
  }

  Future<int> generateMonthFees() async {
    final created = await _api.generateFees(month: _month, year: _year);
    await loadFees();
    return created;
  }

  Future<void> markPaid({
    required int feeId,
    required String paymentMode,
    required String paidDate,
    String? note,
  }) async {
    await _api.markFeePaid(
      feeId: feeId,
      paymentMode: paymentMode,
      paidDate: paidDate,
      note: note,
    );
    await loadFees();
  }

  Future<void> markUnpaid(int feeId) async {
    await _api.markFeeUnpaid(feeId);
    await loadFees();
  }

  Future<void> updateFeeAmount(int feeId, double amount) async {
    await _api.updateFeeAmount(feeId, amount);
    await loadFees();
  }

  Future<List<FeeModel>> fetchStudentFeeHistory(int studentId) {
    return _api.getStudentFeeHistory(studentId);
  }
}
