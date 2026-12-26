import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';

class StudentsProvider extends ChangeNotifier {
  final ApiService _api;

  List<StudentModel> _students = [];
  List<BatchModel> _batches = [];
  bool _isLoading = false;
  String? _error;
  String _searchQuery = '';
  int? _selectedBatchId;
  bool _includeInactive = false;

  StudentsProvider(this._api);

  List<StudentModel> get students => _students;
  List<BatchModel> get batches => _batches;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String get searchQuery => _searchQuery;
  int? get selectedBatchId => _selectedBatchId;
  bool get includeInactive => _includeInactive;

  Future<void> loadBatches() async {
    try {
      _batches = await _api.getBatches();
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> loadStudents() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _api.getBatches(),
        _api.getStudents(
          search: _searchQuery,
          batchId: _selectedBatchId,
          includeInactive: _includeInactive,
        ),
      ]);
      _batches = results[0] as List<BatchModel>;
      _students = results[1] as List<StudentModel>;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setSearch(String query) {
    _searchQuery = query;
    loadStudents();
  }

  void setBatchFilter(int? batchId) {
    _selectedBatchId = batchId;
    loadStudents();
  }

  void setIncludeInactive(bool value) {
    _includeInactive = value;
    loadStudents();
  }

  Future<void> saveStudent({int? id, required Map<String, dynamic> payload}) async {
    if (id == null) {
      await _api.createStudent(payload);
    } else {
      await _api.updateStudent(id, payload);
    }
    await loadStudents();
  }

  Future<void> deleteStudent(int id) async {
    await _api.deleteStudent(id);
    await loadStudents();
  }

  Future<void> restoreStudent(StudentModel student) async {
    await _api.restoreStudent(student.id, student);
    await loadStudents();
  }

  Future<void> saveBatch({int? id, required Map<String, dynamic> payload}) async {
    if (id == null) {
      await _api.createBatch(payload);
    } else {
      await _api.updateBatch(id, payload);
    }
    await loadBatches();
  }

  Future<void> deleteBatch(int id) async {
    await _api.deleteBatch(id);
    await loadBatches();
  }

  Future<StudentModel> createOrLinkStudentLogin({
    required int studentId,
    required String loginId,
    required String password,
  }) async {
    final updated = await _api.createOrLinkStudentLogin(
      studentId: studentId,
      loginId: loginId,
      password: password,
    );
    await loadStudents();
    return updated;
  }

  Future<StudentModel> removeStudentLogin(int studentId) async {
    final updated = await _api.removeStudentLogin(studentId);
    await loadStudents();
    return updated;
  }
}
