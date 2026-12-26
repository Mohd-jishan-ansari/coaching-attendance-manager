import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:coaching_manager_app/models/models.dart';
import 'package:coaching_manager_app/providers/attendance_provider.dart';
import 'package:coaching_manager_app/providers/attendance_requests_provider.dart';
import 'package:coaching_manager_app/providers/auth_provider.dart';
import 'package:coaching_manager_app/providers/dashboard_provider.dart';
import 'package:coaching_manager_app/providers/fees_provider.dart';
import 'package:coaching_manager_app/providers/holidays_provider.dart';
import 'package:coaching_manager_app/providers/reports_provider.dart';
import 'package:coaching_manager_app/providers/students_provider.dart';
import 'package:coaching_manager_app/screens/attendance_requests_screen.dart';
import 'package:coaching_manager_app/screens/login_screen.dart';
import 'package:coaching_manager_app/screens/main_shell_screen.dart';
import 'package:coaching_manager_app/screens/reports_screen.dart';
import 'package:coaching_manager_app/screens/splash_screen.dart';
import 'package:coaching_manager_app/screens/student_home_screen.dart';
import 'package:coaching_manager_app/services/api_service.dart';
import 'package:coaching_manager_app/services/storage_service.dart';

class FakeStorageService extends StorageService {
  String? _token;
  String? _username;
  String? _instituteName;
  String? _instituteCode;
  String? _lastStudentLoginId;
  String? _role;

  @override
  Future<void> saveSession({required String token, required String username}) async {
    _token = token;
    _username = username;
  }

  @override
  Future<String?> getToken() async => _token;

  @override
  Future<String?> getUsername() async => _username;

  @override
  Future<void> saveRole(String role) async {
    _role = role;
  }

  @override
  Future<String?> getRole() async => _role;

  @override
  Future<void> saveInstituteName(String name) async {
    _instituteName = name.trim().isEmpty ? null : name.trim();
  }

  @override
  Future<String?> getInstituteName() async => _instituteName;

  @override
  Future<void> saveInstituteCode(String code) async {
    _instituteCode = code.trim().isEmpty ? null : code.trim().toUpperCase();
  }

  @override
  Future<String?> getInstituteCode() async => _instituteCode;

  @override
  Future<void> saveLastStudentLoginId(String loginId) async {
    _lastStudentLoginId = loginId.trim().isEmpty ? null : loginId.trim();
  }

  @override
  Future<String?> getLastStudentLoginId() async => _lastStudentLoginId;

  @override
  Future<void> clearSession() async {
    _token = null;
    _username = null;
    _role = null;
  }
}

class FakeApiService extends ApiService {
  final FakeStorageService _fakeStorage;
  FakeApiService(this._fakeStorage) : super(_fakeStorage);

  String _password = 'admin123';
  bool _needsSetup = false;
  bool _firebaseMode = false;

  final List<AttendanceRequestModel> _requests = [
    const AttendanceRequestModel(
      id: '2_2026-12-21',
      studentId: 2,
      studentName: 'Rohan Deshmukh',
      batchId: 1,
      batchName: 'Class 10 - Morning',
      date: '2026-12-21',
      requestedStatus: 'present',
      status: 'pending',
      note: 'Reached early',
      requestedAt: '2026-12-21T07:30:00Z',
    ),
  ];

  @override
  bool get isFirebaseMode => _firebaseMode;

  @override
  bool get supportsStudentLogin => _firebaseMode;

  @override
  String get instituteCode => _firebaseMode ? 'BRP42X' : '';

  @override
  Future<bool> needsInitialSetup() async => _needsSetup;

  @override
  Future<StudentSessionModel> loginStudent({
    required String instituteCode,
    required String loginId,
    required String password,
  }) async {
    return StudentSessionModel(
      uid: 'stu_uid_2',
      instituteId: 'inst_1',
      instituteCode: instituteCode.toUpperCase(),
      instituteName: 'BrightPath Coaching',
      studentId: 2,
      studentName: 'Rohan Deshmukh',
      batchId: 1,
      batchName: 'Class 10 - Morning',
      loginId: loginId,
    );
  }

  @override
  Stream<List<AttendanceRequestModel>> watchPendingRequests() =>
      Stream.value(_requests.where((r) => r.isPending).toList());

  @override
  Future<List<AttendanceRequestModel>> getAttendanceRequests({String status = 'pending'}) async {
    if (status == 'all') return List.of(_requests);
    return _requests.where((r) => r.status == status).toList();
  }

  @override
  Future<void> approveAttendanceRequest(
    AttendanceRequestModel request, {
    String? statusOverride,
  }) async {
    final idx = _requests.indexWhere((r) => r.id == request.id);
    if (idx >= 0) {
      _requests[idx] = AttendanceRequestModel(
        id: request.id,
        studentId: request.studentId,
        studentName: request.studentName,
        batchId: request.batchId,
        batchName: request.batchName,
        date: request.date,
        requestedStatus: request.requestedStatus,
        status: 'approved',
        confirmedStatus: statusOverride ?? request.requestedStatus,
        note: request.note,
        requestedAt: request.requestedAt,
      );
      _todayAttendance[request.studentId] = statusOverride ?? request.requestedStatus;
    }
  }

  @override
  Future<void> rejectAttendanceRequest(AttendanceRequestModel request) async {
    final idx = _requests.indexWhere((r) => r.id == request.id);
    if (idx >= 0) {
      _requests[idx] = AttendanceRequestModel(
        id: request.id,
        studentId: request.studentId,
        studentName: request.studentName,
        batchId: request.batchId,
        batchName: request.batchName,
        date: request.date,
        requestedStatus: request.requestedStatus,
        status: 'rejected',
        note: request.note,
        requestedAt: request.requestedAt,
      );
    }
  }

  @override
  Future<AttendanceRequestModel> submitStudentAttendanceRequest({
    required String date,
    required String requestedStatus,
    String? note,
  }) async {
    final req = AttendanceRequestModel(
      id: '2_$date',
      studentId: 2,
      studentName: 'Rohan Deshmukh',
      batchId: 1,
      batchName: 'Class 10 - Morning',
      date: date,
      requestedStatus: requestedStatus,
      status: 'pending',
      note: note,
      requestedAt: DateTime.now().toIso8601String(),
    );
    _requests.removeWhere((r) => r.id == req.id);
    _requests.add(req);
    return req;
  }

  @override
  Future<List<AttendanceRequestModel>> getMyAttendanceRequests() async =>
      _requests.where((r) => r.studentId == 2).toList();

  @override
  Future<String?> getMyTodayConfirmedAttendance(String date) async => null;

  @override
  Future<StudentAttendanceHistoryModel> getMyAttendanceHistory({
    required int month,
    required int year,
  }) async {
    return StudentAttendanceHistoryModel(
      month: month,
      year: year,
      totalDays: 1,
      presentDays: 1,
      absentDays: 0,
      lateDays: 0,
      percentage: 100.0,
      records: const [],
    );
  }

  @override
  Future<List<FeeModel>> getMyFees() async => _fees.where((f) => f.studentId == 2).toList();

  @override
  Future<List<HolidayModel>> getMyHolidays() async => List.of(_holidays);

  @override
  Future<({String token, AdminModel admin})> setupInitialAdmin({
    required String instituteName,
    required String username,
    required String password,
  }) async {
    _needsSetup = false;
    _password = password;
    await _fakeStorage.saveInstituteName(instituteName);
    return (token: 'fake_jwt', admin: AdminModel(id: 1, username: username));
  }
  final List<BatchModel> _batches = [
    const BatchModel(id: 1, name: 'Class 10 - Morning', timing: '7:30 AM', monthlyFee: 1500, studentCount: 2),
  ];
  final List<StudentModel> _students = [
    const StudentModel(
      id: 1,
      name: 'Ananya Verma',
      phone: '9811010201',
      parentName: 'Rajesh Verma',
      parentPhone: '9811020201',
      batchId: 1,
      batchName: 'Class 10 - Morning',
      monthlyFee: 1500,
      joiningDate: '2026-10-01',
      isActive: true,
    ),
    const StudentModel(
      id: 2,
      name: 'Rohan Deshmukh',
      phone: '9811010202',
      parentName: 'Suresh Deshmukh',
      parentPhone: '9811020202',
      batchId: 1,
      batchName: 'Class 10 - Morning',
      monthlyFee: 1500,
      joiningDate: '2026-10-05',
      isActive: true,
    ),
  ];
  final Map<int, String> _todayAttendance = {1: 'present'};
  final List<FeeModel> _fees = [
    FeeModel(
      id: 1,
      studentId: 1,
      month: DateTime.now().month,
      year: DateTime.now().year,
      amount: 1500,
      status: 'paid',
      paidDate: '2026-12-02',
      paymentMode: 'UPI',
      studentName: 'Ananya Verma',
      parentName: 'Rajesh Verma',
      parentPhone: '9811020201',
      batchName: 'Class 10 - Morning',
    ),
    FeeModel(
      id: 2,
      studentId: 2,
      month: DateTime.now().month,
      year: DateTime.now().year,
      amount: 1500,
      status: 'unpaid',
      studentName: 'Rohan Deshmukh',
      parentName: 'Suresh Deshmukh',
      parentPhone: '9811020202',
      batchName: 'Class 10 - Morning',
    ),
  ];
  final List<HolidayModel> _holidays = [
    const HolidayModel(id: 1, date: '2026-12-25', title: 'Winter Break', type: 'holiday'),
  ];

  @override
  Future<({String token, AdminModel admin})> login(String username, String password) async {
    if (username == 'admin' && password == _password) {
      return (token: 'fake_jwt', admin: const AdminModel(id: 1, username: 'admin'));
    }
    throw ApiException('Invalid username or password', statusCode: 401);
  }

  @override
  Future<AdminModel> getMe() async => const AdminModel(id: 1, username: 'admin');

  @override
  Future<void> changePassword({required String currentPassword, required String newPassword}) async {
    if (currentPassword != _password) throw ApiException('Current password is incorrect', statusCode: 401);
    _password = newPassword;
  }

  @override
  Future<DashboardSummaryModel> getDashboardSummary() async {
    final present = _todayAttendance.values.where((v) => v == 'present').length;
    final absent = _todayAttendance.values.where((v) => v == 'absent').length;
    final late = _todayAttendance.values.where((v) => v == 'late').length;
    final paid = _fees.where((f) => f.isPaid).length;
    final unpaid = _fees.where((f) => !f.isPaid).length;
    return DashboardSummaryModel(
      today: '2026-12-10',
      month: DateTime.now().month,
      year: DateTime.now().year,
      totalStudents: _students.where((s) => s.isActive).length,
      presentToday: present,
      absentToday: absent,
      lateToday: late,
      unpaidFeeCount: unpaid,
      paidFeeCount: paid,
      collectedAmount: paid * 1500,
      pendingAmount: unpaid * 1500,
    );
  }

  @override
  Future<List<BatchModel>> getBatches() async => List.of(_batches);

  @override
  Future<List<StudentModel>> getStudents({String? search, int? batchId, bool includeInactive = false}) async {
    return _students.where((s) {
      if (!includeInactive && !s.isActive) return false;
      if (batchId != null && s.batchId != batchId) return false;
      if (search != null && search.isNotEmpty && !s.name.toLowerCase().contains(search.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<StudentModel> createStudent(Map<String, dynamic> payload) async {
    final created = StudentModel(
      id: _students.length + 1,
      name: payload['name'] as String,
      phone: payload['phone'] as String?,
      parentName: payload['parent_name'] as String,
      parentPhone: payload['parent_phone'] as String,
      batchId: payload['batch_id'] as int,
      batchName: 'Class 10 - Morning',
      monthlyFee: 1500,
      joiningDate: payload['joining_date'] as String,
      isActive: true,
    );
    _students.add(created);
    return created;
  }

  @override
  Future<({HolidayModel? holiday, List<AttendanceItemModel> students})> getBatchAttendance({
    required int batchId,
    required String date,
  }) async {
    return (
      holiday: null,
      students: _students
          .where((s) => s.batchId == batchId && s.isActive)
          .map((s) => AttendanceItemModel(
                studentId: s.id,
                name: s.name,
                parentName: s.parentName,
                parentPhone: s.parentPhone,
                status: _todayAttendance[s.id],
              ))
          .toList(),
    );
  }

  @override
  Future<int> saveBulkAttendance({
    required int batchId,
    required String date,
    required List<Map<String, dynamic>> records,
    bool overrideHoliday = false,
  }) async {
    for (final r in records) {
      _todayAttendance[r['student_id'] as int] = r['status'] as String;
    }
    return records.length;
  }

  @override
  Future<({FeeTotalsModel totals, List<FeeModel> fees})> getFees({
    required int month,
    required int year,
    String status = 'all',
    int? batchId,
    String? search,
  }) async {
    final filtered = _fees.where((f) {
      if (status != 'all' && f.status != status) return false;
      if (search != null && search.isNotEmpty && !f.studentName.toLowerCase().contains(search.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();
    final paid = _fees.where((f) => f.isPaid).length;
    final unpaid = _fees.where((f) => !f.isPaid).length;
    return (
      totals: FeeTotalsModel(
        totalAmount: _fees.length * 1500,
        collectedAmount: paid * 1500,
        pendingAmount: unpaid * 1500,
        paidCount: paid,
        unpaidCount: unpaid,
      ),
      fees: filtered,
    );
  }

  @override
  Future<FeeModel> markFeePaid({
    required int feeId,
    required String paymentMode,
    required String paidDate,
    String? note,
  }) async {
    final idx = _fees.indexWhere((f) => f.id == feeId);
    final old = _fees[idx];
    final updated = FeeModel(
      id: old.id,
      studentId: old.studentId,
      month: old.month,
      year: old.year,
      amount: old.amount,
      status: 'paid',
      paidDate: paidDate,
      paymentMode: paymentMode,
      note: note,
      studentName: old.studentName,
      parentName: old.parentName,
      parentPhone: old.parentPhone,
      batchName: old.batchName,
    );
    _fees[idx] = updated;
    return updated;
  }

  @override
  Future<List<HolidayModel>> getHolidays() async => List.of(_holidays);

  @override
  Future<({
    List<MonthlyAttendanceReportRow> attendanceSummary,
    FeeTotalsModel feeSummary,
    List<FeeModel> feeRecords,
  })> getMonthlyReport({required int month, required int year}) async {
    return (
      attendanceSummary: [
        const MonthlyAttendanceReportRow(
          studentId: 1,
          studentName: 'Ananya Verma',
          batchName: 'Class 10 - Morning',
          totalDays: 1,
          presentDays: 1,
          absentDays: 0,
          lateDays: 0,
          percentage: 100.0,
        ),
      ],
      feeSummary: const FeeTotalsModel(
        totalAmount: 3000,
        collectedAmount: 1500,
        pendingAmount: 1500,
        paidCount: 1,
        unpaidCount: 1,
      ),
      feeRecords: List.of(_fees),
    );
  }
}

Widget buildTestShell(FakeApiService api, FakeStorageService storage) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthProvider(api, storage)),
      ChangeNotifierProvider(create: (_) => DashboardProvider(api)),
      ChangeNotifierProvider(create: (_) => StudentsProvider(api)),
      ChangeNotifierProvider(create: (_) => AttendanceProvider(api)),
      ChangeNotifierProvider(create: (_) => AttendanceRequestsProvider(api)),
      ChangeNotifierProvider(create: (_) => FeesProvider(api)),
      ChangeNotifierProvider(create: (_) => HolidaysProvider(api)),
      ChangeNotifierProvider(create: (_) => ReportsProvider(api)),
    ],
    child: const MaterialApp(home: MainShellScreen()),
  );
}

void main() {
  testWidgets('SplashScreen displays logo and calls onFinished', (WidgetTester tester) async {
    bool finished = false;
    await tester.pumpWidget(MaterialApp(home: SplashScreen(onFinished: () => finished = true)));

    expect(find.text('Coaching Attendance Manager'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
  });

  testWidgets('First-time setup configures institute name and admin password', (WidgetTester tester) async {
    final storage = FakeStorageService();
    final api = FakeApiService(storage).._needsSetup = true;
    final auth = AuthProvider(api, storage);
    await auth.checkAuth();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Set Up Your Institute'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'BrightPath Academy');
    await tester.enterText(find.byType(TextFormField).at(2), 'secret123');
    await tester.enterText(find.byType(TextFormField).at(3), 'secret123');
    await tester.ensureVisible(find.text('Save & Start'));
    await tester.tap(find.text('Save & Start'));
    await tester.pumpAndSettle();

    expect(auth.isAuthenticated, isTrue);
    expect(auth.instituteName, 'BrightPath Academy');
  });

  testWidgets('LoginScreen signs in with valid credentials', (WidgetTester tester) async {
    final storage = FakeStorageService();
    final api = FakeApiService(storage);
    final auth = AuthProvider(api, storage);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );

    await tester.enterText(find.byType(TextFormField).at(1), 'admin123');
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(auth.isAuthenticated, isTrue);
  });

  testWidgets('MainShell navigates across all 5 tabs and Reports', (WidgetTester tester) async {
    final storage = FakeStorageService();
    final api = FakeApiService(storage);

    await tester.pumpWidget(buildTestShell(api, storage));
    await tester.pumpAndSettle();

    // Dashboard tab + Institution Name banner
    expect(find.text('Add Your Coaching / Institution Name'), findsOneWidget);
    await tester.tap(find.text('Add Your Coaching / Institution Name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'Apex Science Academy');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Apex Science Academy'), findsOneWidget);
    // Let the floating snackbar finish dismissing before interacting with bottom buttons
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.text('Total Students'), findsOneWidget);
    expect(find.text('2'), findsWidgets);

    // Attendance tab
    await tester.tap(find.text('Attendance').last);
    await tester.pumpAndSettle();
    expect(find.text('Ananya Verma'), findsWidgets);
    await tester.tap(find.text('Mark All Present'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Attendance'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved attendance'), findsOneWidget);

    // Fees tab (has paid WhatsApp receipt icon)
    await tester.tap(find.text('Fees').last);
    await tester.pumpAndSettle();
    expect(find.text('Rohan Deshmukh'), findsWidgets);
    expect(find.byTooltip('Send WhatsApp Receipt'), findsOneWidget);

    // Students tab (has Archived chip)
    await tester.tap(find.text('Students').last);
    await tester.pumpAndSettle();
    expect(find.text('Add Student'), findsOneWidget);
    expect(find.text('Archived'), findsOneWidget);

    // Holidays tab
    await tester.tap(find.text('Holidays').last);
    await tester.pumpAndSettle();
    expect(find.text('Winter Break'), findsOneWidget);

    // Reports screen
    await tester.tap(find.byTooltip('Monthly Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly Reports'), findsOneWidget);
    expect(find.text('Monthly Fee Summary'), findsOneWidget);
  });

  testWidgets('ReportsScreen renders summary cleanly', (WidgetTester tester) async {
    final storage = FakeStorageService();
    final api = FakeApiService(storage);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ReportsProvider(api),
        child: const MaterialApp(home: ReportsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Monthly Fee Summary'), findsOneWidget);
    expect(find.text('100.0%'), findsOneWidget);
  });

  testWidgets('Dual login switches to Student tab and signs into StudentHomeScreen',
      (WidgetTester tester) async {
    final storage = FakeStorageService();
    final api = FakeApiService(storage).._firebaseMode = true;
    api._requests.clear();
    final auth = AuthProvider(api, storage);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Admin / Teacher'), findsOneWidget);
    expect(find.text('Student'), findsOneWidget);

    await tester.tap(find.text('Student'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'BRP42X');
    await tester.enterText(find.byType(TextFormField).at(1), 'rohan10');
    await tester.enterText(find.byType(TextFormField).at(2), '123456');
    await tester.ensureVisible(find.text('Sign In as Student'));
    await tester.tap(find.text('Sign In as Student'));
    await tester.pumpAndSettle();

    expect(auth.isStudent, isTrue);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: MaterialApp(home: StudentHomeScreen(api: api)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Request Today\'s Attendance'), findsOneWidget);
    await tester.tap(find.text('Request Present'));
    await tester.pumpAndSettle();
    expect(find.text('Request Pending Admin Approval'), findsOneWidget);
  });

  testWidgets('Admin can review and approve pending student attendance request',
      (WidgetTester tester) async {
    final storage = FakeStorageService();
    final api = FakeApiService(storage).._firebaseMode = true;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => DashboardProvider(api)),
          ChangeNotifierProvider(create: (_) => AttendanceRequestsProvider(api)),
        ],
        child: const MaterialApp(home: AttendanceRequestsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rohan Deshmukh'), findsOneWidget);
    expect(find.textContaining('Approve (PRESENT)'), findsOneWidget);

    await tester.tap(find.textContaining('Approve (PRESENT)'));
    await tester.pumpAndSettle();

    expect(find.text('No pending requests'), findsOneWidget);
    expect(api._todayAttendance[2], 'present');
  });
}
