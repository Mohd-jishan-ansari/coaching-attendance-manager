import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../services/api_service.dart';

class AttendanceProvider extends ChangeNotifier {
  final ApiService _api;

  DateTime _selectedDate = DateTime.now();
  int? _selectedBatchId;
  List<AttendanceItemModel> _items = [];
  HolidayModel? _holiday;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  AttendanceProvider(this._api);

  DateTime get selectedDate => _selectedDate;
  String get selectedDateIso => DateFormat('yyyy-MM-dd').format(_selectedDate);
  int? get selectedBatchId => _selectedBatchId;
  List<AttendanceItemModel> get items => _items;
  HolidayModel? get holiday => _holiday;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;

  void setDate(DateTime date) {
    _selectedDate = date;
    loadBatchAttendance();
  }

  void setBatch(int batchId) {
    _selectedBatchId = batchId;
    loadBatchAttendance();
  }

  Future<void> loadBatchAttendance() async {
    if (_selectedBatchId == null) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.getBatchAttendance(
        batchId: _selectedBatchId!,
        date: selectedDateIso,
      );
      _holiday = res.holiday;
      _items = res.students;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void updateStudentStatus(int studentId, String status) {
    for (final item in _items) {
      if (item.studentId == studentId) {
        item.status = status;
        break;
      }
    }
    notifyListeners();
  }

  void markAllPresent() {
    for (final item in _items) {
      item.status = 'present';
    }
    notifyListeners();
  }

  Future<int> saveBulk({bool overrideHoliday = false}) async {
    if (_selectedBatchId == null || _items.isEmpty) return 0;

    final records = _items
        .where((i) => i.status != null)
        .map((i) => {'student_id': i.studentId, 'status': i.status!})
        .toList();

    if (records.isEmpty) {
      throw ApiException('Please mark attendance for at least one student');
    }

    _isSaving = true;
    notifyListeners();
    try {
      return await _api.saveBulkAttendance(
        batchId: _selectedBatchId!,
        date: selectedDateIso,
        records: records,
        overrideHoliday: overrideHoliday,
      );
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<StudentAttendanceHistoryModel> fetchStudentHistory({
    required int studentId,
    required int month,
    required int year,
  }) {
    return _api.getStudentAttendanceHistory(
      studentId: studentId,
      month: month,
      year: year,
    );
  }
}
