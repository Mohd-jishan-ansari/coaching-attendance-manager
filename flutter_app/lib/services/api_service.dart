import 'package:dio/dio.dart';
import '../core/api_config.dart';
import '../models/models.dart';
import 'storage_service.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final Map<String, dynamic>? data;

  ApiException(this.message, {this.statusCode, this.data});

  @override
  String toString() => message;
}

class ApiService {
  final StorageService _storage;
  late final Dio _dio;
  void Function()? onUnauthorized;

  ApiService(this._storage) {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: ApiConfig.connectTimeout,
        receiveTimeout: ApiConfig.receiveTimeout,
        headers: {'Content-Type': 'application/json'},
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.getToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) {
          if (error.response?.statusCode == 401 &&
              !error.requestOptions.path.contains('/auth/login')) {
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  ApiException _mapError(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    if (data is Map<String, dynamic> && data['error'] != null) {
      return ApiException(data['error'].toString(), statusCode: status, data: data);
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.connectionError) {
      return ApiException(
        'Cannot connect to server (${ApiConfig.baseUrl}). Check backend & network.',
        statusCode: status,
      );
    }
    return ApiException(e.message ?? 'Unexpected network error', statusCode: status);
  }

  // ---------- Mode & Firebase Hooks ----------
  bool get isFirebaseMode => false;
  bool get supportsStudentLogin => false;
  String get instituteCode => '';

  // ---------- Auth ----------
  Future<bool> needsInitialSetup() async => false;

  Future<({String token, AdminModel admin})> setupInitialAdmin({
    required String instituteName,
    required String username,
    required String password,
  }) async {
    throw ApiException('Initial setup is only used in offline mobile mode.');
  }

  Future<({AdminModel admin, String instituteCode, String instituteName})> registerAdmin({
    required String instituteName,
    required String name,
    required String email,
    required String password,
  }) async {
    throw ApiException('Cloud institute registration requires Firebase mode.');
  }

  Future<({AdminModel admin, String instituteCode, String instituteName})> loginAdminCloud({
    required String email,
    required String password,
  }) async {
    throw ApiException('Cloud admin login requires Firebase mode.');
  }

  Future<StudentSessionModel> loginStudent({
    required String instituteCode,
    required String loginId,
    required String password,
  }) async {
    throw ApiException('Student login requires Firebase cloud mode.');
  }

  Future<({AuthRole role, AdminModel? admin, StudentSessionModel? student, String instituteName, String instituteCode})?>
      restoreCloudSession() async => null;

  Future<void> sendAdminPasswordReset(String email) async {
    throw ApiException('Password reset email requires Firebase cloud mode.');
  }

  Future<void> signOut() async {}

  Future<void> syncInstituteName(String name) async {}

  Future<String> exportBackupJson() async {
    throw ApiException('Backup export is available in offline mobile mode.');
  }

  Future<({int batches, int students, int attendance, int fees, int holidays})> restoreBackupJson(
    String jsonStr,
  ) async {
    throw ApiException('Backup restore is available in offline mobile mode.');
  }

  Future<bool> hasLocalSqliteData() async => false;

  Future<({int batches, int students, int attendance, int fees, int holidays})>
      migrateLocalSqliteToCloud() async {
    throw ApiException('Local-to-cloud migration is available in Firebase mode.');
  }

  // ---------- Student Login Management (Admin) ----------
  Future<StudentModel> createOrLinkStudentLogin({
    required int studentId,
    required String loginId,
    required String password,
  }) async {
    throw ApiException('Student app login management requires Firebase mode.');
  }

  Future<StudentModel> removeStudentLogin(int studentId) async {
    throw ApiException('Student app login management requires Firebase mode.');
  }

  // ---------- Attendance Requests (Admin + Student) ----------
  Stream<List<AttendanceRequestModel>> watchPendingRequests() => const Stream.empty();

  Future<List<AttendanceRequestModel>> getAttendanceRequests({String status = 'pending'}) async => [];

  Future<void> approveAttendanceRequest(
    AttendanceRequestModel request, {
    String? statusOverride,
  }) async {
    throw ApiException('Attendance requests require Firebase mode.');
  }

  Future<void> rejectAttendanceRequest(AttendanceRequestModel request) async {
    throw ApiException('Attendance requests require Firebase mode.');
  }

  Future<AttendanceRequestModel> submitStudentAttendanceRequest({
    required String date,
    required String requestedStatus,
    String? note,
  }) async {
    throw ApiException('Student attendance requests require Firebase mode.');
  }

  Future<List<AttendanceRequestModel>> getMyAttendanceRequests() async => [];

  Future<StudentModel?> getMyStudentProfile() async => null;

  Future<StudentAttendanceHistoryModel> getMyAttendanceHistory({
    required int month,
    required int year,
  }) async {
    throw ApiException('Student attendance history requires Firebase mode.');
  }

  Future<List<FeeModel>> getMyFees() async => [];

  Future<List<HolidayModel>> getMyHolidays() async => [];

  Future<String?> getMyTodayConfirmedAttendance(String date) async => null;

  Future<({String token, AdminModel admin})> login(String username, String password) async {
    try {
      final res = await _dio.post('/auth/login', data: {
        'username': username,
        'password': password,
      });
      final map = res.data as Map<String, dynamic>;
      return (
        token: map['token'] as String,
        admin: AdminModel.fromJson(map['admin'] as Map<String, dynamic>),
      );
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<AdminModel> getMe() async {
    try {
      final res = await _dio.get('/auth/me');
      return AdminModel.fromJson((res.data as Map<String, dynamic>)['admin'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _dio.put('/auth/password', data: {
        'current_password': currentPassword,
        'new_password': newPassword,
      });
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> clearAllData() async {
    throw ApiException('Clearing demo data is only supported in offline phone mode.');
  }

  // ---------- Dashboard ----------
  Future<DashboardSummaryModel> getDashboardSummary() async {
    try {
      final res = await _dio.get('/dashboard/summary');
      return DashboardSummaryModel.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  // ---------- Batches ----------
  Future<List<BatchModel>> getBatches() async {
    try {
      final res = await _dio.get('/batches');
      final list = (res.data as Map<String, dynamic>)['batches'] as List<dynamic>;
      return list.map((e) => BatchModel.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<BatchModel> createBatch(Map<String, dynamic> payload) async {
    try {
      final res = await _dio.post('/batches', data: payload);
      return BatchModel.fromJson((res.data as Map<String, dynamic>)['batch'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<BatchModel> updateBatch(int id, Map<String, dynamic> payload) async {
    try {
      final res = await _dio.put('/batches/$id', data: payload);
      return BatchModel.fromJson((res.data as Map<String, dynamic>)['batch'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> deleteBatch(int id) async {
    try {
      await _dio.delete('/batches/$id');
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  // ---------- Students ----------
  Future<List<StudentModel>> getStudents({
    String? search,
    int? batchId,
    bool includeInactive = false,
  }) async {
    try {
      final res = await _dio.get('/students', queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (batchId != null) 'batch_id': batchId,
        'include_inactive': includeInactive.toString(),
      });
      final list = (res.data as Map<String, dynamic>)['students'] as List<dynamic>;
      return list.map((e) => StudentModel.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<StudentModel> createStudent(Map<String, dynamic> payload) async {
    try {
      final res = await _dio.post('/students', data: payload);
      return StudentModel.fromJson(
          (res.data as Map<String, dynamic>)['student'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<StudentModel> updateStudent(int id, Map<String, dynamic> payload) async {
    try {
      final res = await _dio.put('/students/$id', data: payload);
      return StudentModel.fromJson(
          (res.data as Map<String, dynamic>)['student'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> deleteStudent(int id) async {
    try {
      await _dio.delete('/students/$id');
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> restoreStudent(int id, StudentModel student) async {
    await updateStudent(id, {
      'name': student.name,
      'phone': student.phone ?? '',
      'parent_name': student.parentName,
      'parent_phone': student.parentPhone,
      'batch_id': student.batchId,
      'custom_fee': student.customFee,
      'joining_date': student.joiningDate,
      'is_active': true,
    });
  }

  // ---------- Attendance ----------
  Future<({HolidayModel? holiday, List<AttendanceItemModel> students})> getBatchAttendance({
    required int batchId,
    required String date,
  }) async {
    try {
      final res = await _dio.get('/attendance', queryParameters: {
        'batch_id': batchId,
        'date': date,
      });
      final map = res.data as Map<String, dynamic>;
      final holiday = map['holiday'] != null
          ? HolidayModel.fromJson(map['holiday'] as Map<String, dynamic>)
          : null;
      final students = (map['students'] as List<dynamic>)
          .map((e) => AttendanceItemModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return (holiday: holiday, students: students);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<int> saveBulkAttendance({
    required int batchId,
    required String date,
    required List<Map<String, dynamic>> records,
    bool overrideHoliday = false,
  }) async {
    try {
      final res = await _dio.post('/attendance/bulk', data: {
        'batch_id': batchId,
        'date': date,
        'records': records,
        'override_holiday': overrideHoliday,
      });
      return ((res.data as Map<String, dynamic>)['saved_count'] as num).toInt();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<StudentAttendanceHistoryModel> getStudentAttendanceHistory({
    required int studentId,
    required int month,
    required int year,
  }) async {
    try {
      final res = await _dio.get('/attendance/student/$studentId', queryParameters: {
        'month': month,
        'year': year,
      });
      return StudentAttendanceHistoryModel.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  // ---------- Fees ----------
  Future<({FeeTotalsModel totals, List<FeeModel> fees})> getFees({
    required int month,
    required int year,
    String status = 'all',
    int? batchId,
    String? search,
  }) async {
    try {
      final res = await _dio.get('/fees', queryParameters: {
        'month': month,
        'year': year,
        'status': status,
        if (batchId != null) 'batch_id': batchId,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      });
      final map = res.data as Map<String, dynamic>;
      final totals = FeeTotalsModel.fromJson(map['totals'] as Map<String, dynamic>);
      final fees = (map['fees'] as List<dynamic>)
          .map((e) => FeeModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return (totals: totals, fees: fees);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<int> generateFees({required int month, required int year}) async {
    try {
      final res = await _dio.post('/fees/generate', data: {'month': month, 'year': year});
      return ((res.data as Map<String, dynamic>)['created_count'] as num).toInt();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<FeeModel> markFeePaid({
    required int feeId,
    required String paymentMode,
    required String paidDate,
    String? note,
  }) async {
    try {
      final res = await _dio.put('/fees/$feeId/pay', data: {
        'payment_mode': paymentMode,
        'paid_date': paidDate,
        'note': note,
      });
      return FeeModel.fromJson((res.data as Map<String, dynamic>)['fee'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<FeeModel> markFeeUnpaid(int feeId) async {
    try {
      final res = await _dio.put('/fees/$feeId/unpay');
      return FeeModel.fromJson((res.data as Map<String, dynamic>)['fee'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<FeeModel> updateFeeAmount(int feeId, double amount) async {
    throw ApiException('Updating single fee amount is supported in offline mobile mode.');
  }

  Future<List<FeeModel>> getStudentFeeHistory(int studentId) async {
    try {
      final res = await _dio.get('/fees/student/$studentId');
      final list = (res.data as Map<String, dynamic>)['fees'] as List<dynamic>;
      return list.map((e) => FeeModel.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  // ---------- Holidays ----------
  Future<List<HolidayModel>> getHolidays() async {
    try {
      final res = await _dio.get('/holidays');
      final list = (res.data as Map<String, dynamic>)['holidays'] as List<dynamic>;
      return list.map((e) => HolidayModel.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<HolidayModel> createHoliday(Map<String, dynamic> payload) async {
    try {
      final res = await _dio.post('/holidays', data: payload);
      return HolidayModel.fromJson(
          (res.data as Map<String, dynamic>)['holiday'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<HolidayModel> updateHoliday(int id, Map<String, dynamic> payload) async {
    try {
      final res = await _dio.put('/holidays/$id', data: payload);
      return HolidayModel.fromJson(
          (res.data as Map<String, dynamic>)['holiday'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> deleteHoliday(int id) async {
    try {
      await _dio.delete('/holidays/$id');
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  // ---------- Reports ----------
  Future<({
    List<MonthlyAttendanceReportRow> attendanceSummary,
    FeeTotalsModel feeSummary,
    List<FeeModel> feeRecords,
  })> getMonthlyReport({required int month, required int year}) async {
    try {
      final res = await _dio.get('/reports/monthly', queryParameters: {
        'month': month,
        'year': year,
      });
      final map = res.data as Map<String, dynamic>;
      final attList = (map['attendance_summary'] as List<dynamic>)
          .map((e) => MonthlyAttendanceReportRow.fromJson(e as Map<String, dynamic>))
          .toList();
      final feeMap = map['fee_summary'] as Map<String, dynamic>;
      final feeSummary = FeeTotalsModel.fromJson(feeMap);
      final feeRecords = (feeMap['records'] as List<dynamic>)
          .map((e) => FeeModel(
                id: (e['id'] as num).toInt(),
                studentId: 0,
                month: month,
                year: year,
                amount: (e['amount'] as num).toDouble(),
                status: e['status'] as String,
                paidDate: e['paid_date'] as String?,
                paymentMode: e['payment_mode'] as String?,
                studentName: (e['student_name'] as String?) ?? '',
                parentName: '',
                parentPhone: '',
                batchName: (e['batch_name'] as String?) ?? '',
              ))
          .toList();
      return (attendanceSummary: attList, feeSummary: feeSummary, feeRecords: feeRecords);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }
}
