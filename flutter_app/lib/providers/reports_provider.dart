import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';

class ReportsProvider extends ChangeNotifier {
  final ApiService _api;

  int _month = DateTime.now().month;
  int _year = DateTime.now().year;
  List<MonthlyAttendanceReportRow> _attendanceSummary = [];
  FeeTotalsModel _feeSummary = const FeeTotalsModel(
    totalAmount: 0,
    collectedAmount: 0,
    pendingAmount: 0,
    paidCount: 0,
    unpaidCount: 0,
  );
  List<FeeModel> _feeRecords = [];
  bool _isLoading = false;
  String? _error;

  ReportsProvider(this._api);

  int get month => _month;
  int get year => _year;
  List<MonthlyAttendanceReportRow> get attendanceSummary => _attendanceSummary;
  FeeTotalsModel get feeSummary => _feeSummary;
  List<FeeModel> get feeRecords => _feeRecords;
  bool get isLoading => _isLoading;
  String? get error => _error;

  void setPeriod(int month, int year) {
    _month = month;
    _year = year;
    loadReport();
  }

  Future<void> loadReport() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.getMonthlyReport(month: _month, year: _year);
      _attendanceSummary = res.attendanceSummary;
      _feeSummary = res.feeSummary;
      _feeRecords = res.feeRecords;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
