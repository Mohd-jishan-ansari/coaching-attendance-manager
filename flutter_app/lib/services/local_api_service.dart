import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import '../models/models.dart';
import 'api_service.dart';
import 'local_database.dart';
import 'storage_service.dart';

class LocalApiService extends ApiService {
  final StorageService _localStorage;

  LocalApiService(this._localStorage) : super(_localStorage);

  Future<Database> get _db => LocalDatabase.instance.database;

  String _todayIso() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  Future<int> _generateMissingFees(Database db, int month, int year) async {
    final activeStudents = await db.rawQuery('''
      SELECT s.id AS student_id, COALESCE(s.custom_fee, b.monthly_fee) AS fee_amount
      FROM students s
      INNER JOIN batches b ON b.id = s.batch_id
      WHERE s.is_active = 1
    ''');

    int created = 0;
    for (final s in activeStudents) {
      final res = await db.insert(
        'fees',
        {
          'student_id': s['student_id'],
          'month': month,
          'year': year,
          'amount': s['fee_amount'],
          'status': 'unpaid',
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      if (res > 0) created++;
    }
    return created;
  }

  // ---------- Initial Setup & Auth ----------
  @override
  Future<bool> needsInitialSetup() async {
    final db = await _db;
    final res = await db.rawQuery('SELECT COUNT(*) AS cnt FROM admins');
    return (res.first['cnt'] as num).toInt() == 0;
  }

  @override
  Future<({String token, AdminModel admin})> setupInitialAdmin({
    required String instituteName,
    required String username,
    required String password,
  }) async {
    final trimmedUser = username.trim();
    final trimmedInstitute = instituteName.trim();
    if (trimmedUser.length < 3) {
      throw ApiException('Username must be at least 3 characters', statusCode: 400);
    }
    if (password.length < 6) {
      throw ApiException('Password must be at least 6 characters', statusCode: 400);
    }

    final db = await _db;
    final existing = await db.rawQuery('SELECT COUNT(*) AS cnt FROM admins');
    if ((existing.first['cnt'] as num).toInt() > 0) {
      throw ApiException('Admin is already configured. Please sign in.', statusCode: 409);
    }

    final id = await db.insert('admins', {
      'username': trimmedUser,
      'password_hash': LocalDatabase.hashPassword(password),
    });

    await db.insert(
      'app_settings',
      {'key': 'institute_name', 'value': trimmedInstitute},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _localStorage.saveInstituteName(trimmedInstitute);

    final token = 'local_${id}_${DateTime.now().millisecondsSinceEpoch}';
    return (
      token: token,
      admin: AdminModel(id: id, username: trimmedUser),
    );
  }

  @override
  Future<void> syncInstituteName(String name) async {
    final db = await _db;
    await db.insert(
      'app_settings',
      {'key': 'institute_name', 'value': name.trim()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<({String token, AdminModel admin})> login(String username, String password) async {
    final db = await _db;
    final rows = await db.query(
      'admins',
      where: 'username = ?',
      whereArgs: [username.trim()],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw ApiException('Invalid username or password', statusCode: 401);
    }
    final admin = rows.first;
    final expectedHash = LocalDatabase.hashPassword(password);
    if (admin['password_hash'] != expectedHash) {
      throw ApiException('Invalid username or password', statusCode: 401);
    }

    final token = 'local_${admin['id']}_${DateTime.now().millisecondsSinceEpoch}';
    return (
      token: token,
      admin: AdminModel(
        id: (admin['id'] as num).toInt(),
        username: admin['username'] as String,
      ),
    );
  }

  @override
  Future<AdminModel> getMe() async {
    final username = await _localStorage.getUsername();
    if (username == null || username.isEmpty) {
      throw ApiException('Not signed in', statusCode: 401);
    }
    final db = await _db;
    final rows = await db.query(
      'admins',
      where: 'username = ?',
      whereArgs: [username],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw ApiException('Session expired', statusCode: 401);
    }
    return AdminModel(
      id: (rows.first['id'] as num).toInt(),
      username: rows.first['username'] as String,
    );
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (newPassword.length < 6) {
      throw ApiException('New password must be at least 6 characters', statusCode: 400);
    }
    final username = await _localStorage.getUsername();
    if (username == null || username.isEmpty) {
      throw ApiException('Not signed in', statusCode: 401);
    }
    final db = await _db;
    final rows = await db.query(
      'admins',
      where: 'username = ?',
      whereArgs: [username],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw ApiException('Admin account not found', statusCode: 404);
    }
    if (rows.first['password_hash'] != LocalDatabase.hashPassword(currentPassword)) {
      throw ApiException('Current password is incorrect', statusCode: 401);
    }
    await db.update(
      'admins',
      {'password_hash': LocalDatabase.hashPassword(newPassword)},
      where: 'id = ?',
      whereArgs: [rows.first['id']],
    );
  }

  // ---------- Backup & Restore ----------
  @override
  Future<String> exportBackupJson() async {
    final db = await _db;
    final settingsRows = await db.query('app_settings', where: 'key = ?', whereArgs: ['institute_name']);
    final storedName = settingsRows.isNotEmpty
        ? (settingsRows.first['value'] as String? ?? '')
        : ((await _localStorage.getInstituteName()) ?? '');

    final batches = await db.query('batches', orderBy: 'id ASC');
    final students = await db.query('students', orderBy: 'id ASC');
    final attendance = await db.query('attendance', orderBy: 'id ASC');
    final fees = await db.query('fees', orderBy: 'id ASC');
    final holidays = await db.query('holidays', orderBy: 'id ASC');

    final payload = {
      'app': 'coaching_attendance_manager',
      'version': 2,
      'exported_at': DateTime.now().toIso8601String(),
      'institute_name': storedName,
      'batches': batches,
      'students': students,
      'attendance': attendance,
      'fees': fees,
      'holidays': holidays,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  @override
  Future<({int batches, int students, int attendance, int fees, int holidays})> restoreBackupJson(
    String jsonStr,
  ) async {
    dynamic decoded;
    try {
      decoded = jsonDecode(jsonStr);
    } catch (_) {
      throw ApiException('Invalid backup JSON format');
    }

    if (decoded is! Map<String, dynamic> ||
        decoded['app'] != 'coaching_attendance_manager' ||
        decoded['batches'] is! List ||
        decoded['students'] is! List) {
      throw ApiException('This does not appear to be a valid Coaching Attendance Manager backup.');
    }

    final batches = (decoded['batches'] as List).cast<Map<String, dynamic>>();
    final students = (decoded['students'] as List).cast<Map<String, dynamic>>();
    final attendance = ((decoded['attendance'] as List?) ?? []).cast<Map<String, dynamic>>();
    final fees = ((decoded['fees'] as List?) ?? []).cast<Map<String, dynamic>>();
    final holidays = ((decoded['holidays'] as List?) ?? []).cast<Map<String, dynamic>>();
    final instituteName = (decoded['institute_name'] as String?) ?? '';

    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('fees');
      await txn.delete('attendance');
      await txn.delete('holidays');
      await txn.delete('students');
      await txn.delete('batches');

      for (final b in batches) {
        await txn.insert('batches', {
          'id': b['id'],
          'name': b['name'],
          'timing': b['timing'],
          'monthly_fee': b['monthly_fee'],
          if (b['created_at'] != null) 'created_at': b['created_at'],
        });
      }
      for (final s in students) {
        await txn.insert('students', {
          'id': s['id'],
          'name': s['name'],
          'phone': s['phone'],
          'parent_name': s['parent_name'],
          'parent_phone': s['parent_phone'],
          'batch_id': s['batch_id'],
          'custom_fee': s['custom_fee'],
          'joining_date': s['joining_date'],
          'is_active': s['is_active'] ?? 1,
          if (s['created_at'] != null) 'created_at': s['created_at'],
        });
      }
      for (final a in attendance) {
        await txn.insert('attendance', {
          'id': a['id'],
          'student_id': a['student_id'],
          'date': a['date'],
          'status': a['status'],
        });
      }
      for (final f in fees) {
        await txn.insert('fees', {
          'id': f['id'],
          'student_id': f['student_id'],
          'month': f['month'],
          'year': f['year'],
          'amount': f['amount'],
          'status': f['status'],
          'paid_date': f['paid_date'],
          'payment_mode': f['payment_mode'],
          'note': f['note'],
        });
      }
      for (final h in holidays) {
        await txn.insert('holidays', {
          'id': h['id'],
          'date': h['date'],
          'title': h['title'],
          'description': h['description'],
          'type': h['type'] ?? 'holiday',
        });
      }

      await txn.insert(
        'app_settings',
        {'key': 'institute_name', 'value': instituteName},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    await _localStorage.saveInstituteName(instituteName);

    return (
      batches: batches.length,
      students: students.length,
      attendance: attendance.length,
      fees: fees.length,
      holidays: holidays.length,
    );
  }

  // ---------- Dashboard ----------
  @override
  Future<DashboardSummaryModel> getDashboardSummary() async {
    final db = await _db;
    final now = DateTime.now();
    final today = _todayIso();
    final month = now.month;
    final year = now.year;

    final studentRes = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM students WHERE is_active = 1',
    );
    final totalStudents = (studentRes.first['cnt'] as num).toInt();

    final attRes = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN a.status = 'present' THEN 1 ELSE 0 END), 0) AS present_today,
        COALESCE(SUM(CASE WHEN a.status = 'absent' THEN 1 ELSE 0 END), 0) AS absent_today,
        COALESCE(SUM(CASE WHEN a.status = 'late' THEN 1 ELSE 0 END), 0) AS late_today
      FROM attendance a
      INNER JOIN students s ON s.id = a.student_id
      WHERE a.date = ? AND s.is_active = 1
    ''', [today]);

    await _generateMissingFees(db, month, year);

    final feeRes = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN f.status = 'unpaid' THEN 1 ELSE 0 END), 0) AS unpaid_fee_count,
        COALESCE(SUM(CASE WHEN f.status = 'paid' THEN 1 ELSE 0 END), 0) AS paid_fee_count,
        COALESCE(SUM(CASE WHEN f.status = 'paid' THEN f.amount ELSE 0 END), 0) AS collected_amount,
        COALESCE(SUM(CASE WHEN f.status = 'unpaid' THEN f.amount ELSE 0 END), 0) AS pending_amount
      FROM fees f
      INNER JOIN students s ON s.id = f.student_id
      WHERE f.month = ? AND f.year = ? AND s.is_active = 1
    ''', [month, year]);

    final holidayRows = await db.query(
      'holidays',
      where: 'date = ?',
      whereArgs: [today],
      limit: 1,
    );

    final aRow = attRes.first;
    final fRow = feeRes.first;

    return DashboardSummaryModel(
      today: today,
      month: month,
      year: year,
      totalStudents: totalStudents,
      presentToday: (aRow['present_today'] as num).toInt(),
      absentToday: (aRow['absent_today'] as num).toInt(),
      lateToday: (aRow['late_today'] as num).toInt(),
      unpaidFeeCount: (fRow['unpaid_fee_count'] as num).toInt(),
      paidFeeCount: (fRow['paid_fee_count'] as num).toInt(),
      collectedAmount: (fRow['collected_amount'] as num).toDouble(),
      pendingAmount: (fRow['pending_amount'] as num).toDouble(),
      todayHoliday: holidayRows.isNotEmpty ? HolidayModel.fromJson(holidayRows.first) : null,
    );
  }

  // ---------- Batches ----------
  @override
  Future<List<BatchModel>> getBatches() async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT b.id, b.name, b.timing, b.monthly_fee, b.created_at,
             COUNT(CASE WHEN s.is_active = 1 THEN 1 END) AS student_count
      FROM batches b
      LEFT JOIN students s ON s.batch_id = b.id
      GROUP BY b.id
      ORDER BY b.name ASC
    ''');
    return rows.map((e) => BatchModel.fromJson(e)).toList();
  }

  @override
  Future<BatchModel> createBatch(Map<String, dynamic> payload) async {
    final db = await _db;
    final id = await db.insert('batches', {
      'name': payload['name'],
      'timing': payload['timing'],
      'monthly_fee': payload['monthly_fee'],
    });
    final rows = await db.query('batches', where: 'id = ?', whereArgs: [id], limit: 1);
    return BatchModel.fromJson({...rows.first, 'student_count': 0});
  }

  @override
  Future<BatchModel> updateBatch(int id, Map<String, dynamic> payload) async {
    final db = await _db;
    final count = await db.update(
      'batches',
      {
        'name': payload['name'],
        'timing': payload['timing'],
        'monthly_fee': payload['monthly_fee'],
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw ApiException('Batch not found', statusCode: 404);
    final rows = await db.rawQuery('''
      SELECT b.id, b.name, b.timing, b.monthly_fee, b.created_at,
             COUNT(CASE WHEN s.is_active = 1 THEN 1 END) AS student_count
      FROM batches b
      LEFT JOIN students s ON s.batch_id = b.id
      WHERE b.id = ?
      GROUP BY b.id
    ''', [id]);
    return BatchModel.fromJson(rows.first);
  }

  @override
  Future<void> deleteBatch(int id) async {
    final db = await _db;
    final cntRes = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM students WHERE batch_id = ?',
      [id],
    );
    if ((cntRes.first['cnt'] as num).toInt() > 0) {
      throw ApiException(
        'Cannot delete batch that has assigned students (active or archived).',
        statusCode: 409,
      );
    }
    final deleted = await db.delete('batches', where: 'id = ?', whereArgs: [id]);
    if (deleted == 0) throw ApiException('Batch not found', statusCode: 404);
  }

  // ---------- Students ----------
  @override
  Future<List<StudentModel>> getStudents({
    String? search,
    int? batchId,
    bool includeInactive = false,
  }) async {
    final db = await _db;
    final conditions = <String>[];
    final args = <Object?>[];

    if (!includeInactive) {
      conditions.add('s.is_active = 1');
    }
    if (batchId != null) {
      conditions.add('s.batch_id = ?');
      args.add(batchId);
    }
    if (search != null && search.trim().isNotEmpty) {
      final term = '%${search.trim()}%';
      conditions.add('(s.name LIKE ? OR s.parent_name LIKE ? OR s.parent_phone LIKE ?)');
      args.addAll([term, term, term]);
    }

    final whereClause = conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT s.id, s.name, s.phone, s.parent_name, s.parent_phone, s.batch_id,
             b.name AS batch_name, b.monthly_fee, s.custom_fee, s.joining_date, s.is_active, s.created_at
      FROM students s
      INNER JOIN batches b ON b.id = s.batch_id
      $whereClause
      ORDER BY s.is_active DESC, s.name ASC
    ''', args);

    return rows.map((e) => StudentModel.fromJson(e)).toList();
  }

  @override
  Future<StudentModel> createStudent(Map<String, dynamic> payload) async {
    final db = await _db;
    final id = await db.insert('students', {
      'name': payload['name'],
      'phone': (payload['phone'] as String?)?.trim().isEmpty ?? true ? null : payload['phone'],
      'parent_name': payload['parent_name'],
      'parent_phone': payload['parent_phone'],
      'batch_id': payload['batch_id'],
      'custom_fee': payload['custom_fee'],
      'joining_date': payload['joining_date'] ?? _todayIso(),
      'is_active': 1,
    });
    final rows = await db.rawQuery('''
      SELECT s.id, s.name, s.phone, s.parent_name, s.parent_phone, s.batch_id,
             b.name AS batch_name, b.monthly_fee, s.custom_fee, s.joining_date, s.is_active, s.created_at
      FROM students s
      INNER JOIN batches b ON b.id = s.batch_id
      WHERE s.id = ? LIMIT 1
    ''', [id]);
    return StudentModel.fromJson(rows.first);
  }

  @override
  Future<StudentModel> updateStudent(int id, Map<String, dynamic> payload) async {
    final db = await _db;
    final activeFlag = payload['is_active'] == false ? 0 : 1;
    final count = await db.update(
      'students',
      {
        'name': payload['name'],
        'phone': (payload['phone'] as String?)?.trim().isEmpty ?? true ? null : payload['phone'],
        'parent_name': payload['parent_name'],
        'parent_phone': payload['parent_phone'],
        'batch_id': payload['batch_id'],
        'custom_fee': payload['custom_fee'],
        'joining_date': payload['joining_date'] ?? _todayIso(),
        'is_active': activeFlag,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw ApiException('Student not found', statusCode: 404);

    // Sync unpaid fee for current month if custom_fee or batch changed
    final now = DateTime.now();
    final rows = await db.rawQuery('''
      SELECT s.id, s.name, s.phone, s.parent_name, s.parent_phone, s.batch_id,
             b.name AS batch_name, b.monthly_fee, s.custom_fee, s.joining_date, s.is_active, s.created_at
      FROM students s
      INNER JOIN batches b ON b.id = s.batch_id
      WHERE s.id = ? LIMIT 1
    ''', [id]);
    final stu = StudentModel.fromJson(rows.first);

    await db.update(
      'fees',
      {'amount': stu.effectiveFee},
      where: "student_id = ? AND month = ? AND year = ? AND status = 'unpaid'",
      whereArgs: [id, now.month, now.year],
    );

    return stu;
  }

  @override
  Future<void> deleteStudent(int id) async {
    final db = await _db;
    final count = await db.update(
      'students',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw ApiException('Student not found', statusCode: 404);
  }

  @override
  Future<void> restoreStudent(int id, StudentModel student) async {
    final db = await _db;
    final count = await db.update(
      'students',
      {'is_active': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw ApiException('Student not found', statusCode: 404);
  }

  // ---------- Attendance ----------
  @override
  Future<({HolidayModel? holiday, List<AttendanceItemModel> students})> getBatchAttendance({
    required int batchId,
    required String date,
  }) async {
    final db = await _db;
    final holidayRows = await db.query(
      'holidays',
      where: 'date = ?',
      whereArgs: [date],
      limit: 1,
    );
    final rows = await db.rawQuery('''
      SELECT s.id AS student_id, s.name, s.phone, s.parent_name, s.parent_phone, a.status
      FROM students s
      LEFT JOIN attendance a ON a.student_id = s.id AND a.date = ?
      WHERE s.batch_id = ? AND s.is_active = 1
      ORDER BY s.name ASC
    ''', [date, batchId]);

    return (
      holiday: holidayRows.isNotEmpty ? HolidayModel.fromJson(holidayRows.first) : null,
      students: rows.map((e) => AttendanceItemModel.fromJson(e)).toList(),
    );
  }

  @override
  Future<int> saveBulkAttendance({
    required int batchId,
    required String date,
    required List<Map<String, dynamic>> records,
    bool overrideHoliday = false,
  }) async {
    final db = await _db;
    final holidayRows = await db.query(
      'holidays',
      where: 'date = ?',
      whereArgs: [date],
      limit: 1,
    );
    if (holidayRows.isNotEmpty && !overrideHoliday) {
      final h = HolidayModel.fromJson(holidayRows.first);
      throw ApiException(
        'Selected date is marked as a holiday: ${h.title}',
        statusCode: 409,
        data: {'is_holiday': true, 'holiday': holidayRows.first},
      );
    }

    await db.transaction((txn) async {
      for (final item in records) {
        final updated = await txn.update(
          'attendance',
          {'status': item['status']},
          where: 'student_id = ? AND date = ?',
          whereArgs: [item['student_id'], date],
        );
        if (updated == 0) {
          await txn.insert('attendance', {
            'student_id': item['student_id'],
            'date': date,
            'status': item['status'],
          });
        }
      }
    });
    return records.length;
  }

  @override
  Future<StudentAttendanceHistoryModel> getStudentAttendanceHistory({
    required int studentId,
    required int month,
    required int year,
  }) async {
    final db = await _db;
    final monthStr = month.toString().padLeft(2, '0');
    final prefix = '$year-$monthStr-%';

    final rows = await db.query(
      'attendance',
      where: 'student_id = ? AND date LIKE ?',
      whereArgs: [studentId, prefix],
      orderBy: 'date ASC',
    );

    final recs = rows.map((e) => StudentAttendanceRecord.fromJson(e)).toList();
    final total = recs.length;
    final present = recs.where((r) => r.status == 'present').length;
    final absent = recs.where((r) => r.status == 'absent').length;
    final late = recs.where((r) => r.status == 'late').length;
    final pct = total > 0 ? double.parse(((present / total) * 100).toStringAsFixed(1)) : 0.0;

    return StudentAttendanceHistoryModel(
      month: month,
      year: year,
      totalDays: total,
      presentDays: present,
      absentDays: absent,
      lateDays: late,
      percentage: pct,
      records: recs,
    );
  }

  // ---------- Fees ----------
  @override
  Future<({FeeTotalsModel totals, List<FeeModel> fees})> getFees({
    required int month,
    required int year,
    String status = 'all',
    int? batchId,
    String? search,
  }) async {
    final db = await _db;
    await _generateMissingFees(db, month, year);

    final conditions = <String>['f.month = ?', 'f.year = ?', 's.is_active = 1'];
    final args = <Object?>[month, year];

    if (batchId != null) {
      conditions.add('s.batch_id = ?');
      args.add(batchId);
    }
    if (search != null && search.trim().isNotEmpty) {
      final term = '%${search.trim()}%';
      conditions.add('(s.name LIKE ? OR s.parent_name LIKE ?)');
      args.addAll([term, term]);
    }

    final rows = await db.rawQuery('''
      SELECT f.id, f.student_id, f.month, f.year, f.amount, f.status,
             f.paid_date, f.payment_mode, f.note,
             s.name AS student_name, s.phone AS student_phone,
             s.parent_name, s.parent_phone, s.batch_id, b.name AS batch_name
      FROM fees f
      INNER JOIN students s ON s.id = f.student_id
      INNER JOIN batches b ON b.id = s.batch_id
      WHERE ${conditions.join(' AND ')}
      ORDER BY f.status ASC, s.name ASC
    ''', args);

    final allFees = rows.map((e) => FeeModel.fromJson(e)).toList();

    double collected = 0;
    double pending = 0;
    int paidCount = 0;
    int unpaidCount = 0;
    for (final f in allFees) {
      if (f.isPaid) {
        collected += f.amount;
        paidCount++;
      } else {
        pending += f.amount;
        unpaidCount++;
      }
    }

    final filtered = status == 'all'
        ? allFees
        : allFees.where((f) => f.status == status).toList();

    return (
      totals: FeeTotalsModel(
        totalAmount: collected + pending,
        collectedAmount: collected,
        pendingAmount: pending,
        paidCount: paidCount,
        unpaidCount: unpaidCount,
      ),
      fees: filtered,
    );
  }

  @override
  Future<int> generateFees({required int month, required int year}) async {
    final db = await _db;
    return _generateMissingFees(db, month, year);
  }

  @override
  Future<FeeModel> markFeePaid({
    required int feeId,
    required String paymentMode,
    required String paidDate,
    String? note,
  }) async {
    final db = await _db;
    final count = await db.update(
      'fees',
      {
        'status': 'paid',
        'payment_mode': paymentMode,
        'paid_date': paidDate,
        'note': note,
      },
      where: 'id = ?',
      whereArgs: [feeId],
    );
    if (count == 0) throw ApiException('Fee record not found', statusCode: 404);
    final rows = await db.rawQuery('''
      SELECT f.id, f.student_id, f.month, f.year, f.amount, f.status,
             f.paid_date, f.payment_mode, f.note,
             s.name AS student_name, s.parent_name, s.parent_phone, b.name AS batch_name
      FROM fees f
      INNER JOIN students s ON s.id = f.student_id
      INNER JOIN batches b ON b.id = s.batch_id
      WHERE f.id = ? LIMIT 1
    ''', [feeId]);
    return FeeModel.fromJson(rows.first);
  }

  @override
  Future<FeeModel> markFeeUnpaid(int feeId) async {
    final db = await _db;
    final count = await db.update(
      'fees',
      {
        'status': 'unpaid',
        'payment_mode': null,
        'paid_date': null,
        'note': null,
      },
      where: 'id = ?',
      whereArgs: [feeId],
    );
    if (count == 0) throw ApiException('Fee record not found', statusCode: 404);
    final rows = await db.rawQuery('''
      SELECT f.id, f.student_id, f.month, f.year, f.amount, f.status,
             f.paid_date, f.payment_mode, f.note,
             s.name AS student_name, s.parent_name, s.parent_phone, b.name AS batch_name
      FROM fees f
      INNER JOIN students s ON s.id = f.student_id
      INNER JOIN batches b ON b.id = s.batch_id
      WHERE f.id = ? LIMIT 1
    ''', [feeId]);
    return FeeModel.fromJson(rows.first);
  }

  @override
  Future<FeeModel> updateFeeAmount(int feeId, double amount) async {
    if (amount < 0) throw ApiException('Amount cannot be negative', statusCode: 400);
    final db = await _db;
    final count = await db.update(
      'fees',
      {'amount': amount},
      where: 'id = ?',
      whereArgs: [feeId],
    );
    if (count == 0) throw ApiException('Fee record not found', statusCode: 404);
    final rows = await db.rawQuery('''
      SELECT f.id, f.student_id, f.month, f.year, f.amount, f.status,
             f.paid_date, f.payment_mode, f.note,
             s.name AS student_name, s.parent_name, s.parent_phone, b.name AS batch_name
      FROM fees f
      INNER JOIN students s ON s.id = f.student_id
      INNER JOIN batches b ON b.id = s.batch_id
      WHERE f.id = ? LIMIT 1
    ''', [feeId]);
    return FeeModel.fromJson(rows.first);
  }

  @override
  Future<List<FeeModel>> getStudentFeeHistory(int studentId) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT f.id, f.student_id, f.month, f.year, f.amount, f.status,
             f.paid_date, f.payment_mode, f.note,
             s.name AS student_name, s.parent_name, s.parent_phone, b.name AS batch_name
      FROM fees f
      INNER JOIN students s ON s.id = f.student_id
      INNER JOIN batches b ON b.id = s.batch_id
      WHERE f.student_id = ?
      ORDER BY f.year DESC, f.month DESC
    ''', [studentId]);
    return rows.map((e) => FeeModel.fromJson(e)).toList();
  }

  // ---------- Holidays ----------
  @override
  Future<List<HolidayModel>> getHolidays() async {
    final db = await _db;
    final rows = await db.query('holidays', orderBy: 'date ASC');
    return rows.map((e) => HolidayModel.fromJson(e)).toList();
  }

  @override
  Future<HolidayModel> createHoliday(Map<String, dynamic> payload) async {
    final db = await _db;
    final existing = await db.query(
      'holidays',
      where: 'date = ?',
      whereArgs: [payload['date']],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      throw ApiException('A holiday already exists on ${payload['date']}', statusCode: 409);
    }
    final id = await db.insert('holidays', {
      'date': payload['date'],
      'title': payload['title'],
      'description': payload['description'],
      'type': payload['type'] ?? 'holiday',
    });
    final rows = await db.query('holidays', where: 'id = ?', whereArgs: [id], limit: 1);
    return HolidayModel.fromJson(rows.first);
  }

  @override
  Future<HolidayModel> updateHoliday(int id, Map<String, dynamic> payload) async {
    final db = await _db;
    final conflict = await db.query(
      'holidays',
      where: 'date = ? AND id != ?',
      whereArgs: [payload['date'], id],
      limit: 1,
    );
    if (conflict.isNotEmpty) {
      throw ApiException('Another holiday already exists on ${payload['date']}', statusCode: 409);
    }
    final count = await db.update(
      'holidays',
      {
        'date': payload['date'],
        'title': payload['title'],
        'description': payload['description'],
        'type': payload['type'] ?? 'holiday',
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw ApiException('Holiday not found', statusCode: 404);
    final rows = await db.query('holidays', where: 'id = ?', whereArgs: [id], limit: 1);
    return HolidayModel.fromJson(rows.first);
  }

  @override
  Future<void> deleteHoliday(int id) async {
    final db = await _db;
    final deleted = await db.delete('holidays', where: 'id = ?', whereArgs: [id]);
    if (deleted == 0) throw ApiException('Holiday not found', statusCode: 404);
  }

  // ---------- Reports ----------
  @override
  Future<({
    List<MonthlyAttendanceReportRow> attendanceSummary,
    FeeTotalsModel feeSummary,
    List<FeeModel> feeRecords,
  })> getMonthlyReport({required int month, required int year}) async {
    final db = await _db;
    final monthStr = month.toString().padLeft(2, '0');
    final prefix = '$year-$monthStr-%';

    final attRows = await db.rawQuery('''
      SELECT s.id AS student_id, s.name AS student_name, b.name AS batch_name,
             COUNT(a.id) AS total_days,
             COALESCE(SUM(CASE WHEN a.status = 'present' THEN 1 ELSE 0 END), 0) AS present_days,
             COALESCE(SUM(CASE WHEN a.status = 'absent' THEN 1 ELSE 0 END), 0) AS absent_days,
             COALESCE(SUM(CASE WHEN a.status = 'late' THEN 1 ELSE 0 END), 0) AS late_days
      FROM students s
      INNER JOIN batches b ON b.id = s.batch_id
      LEFT JOIN attendance a ON a.student_id = s.id AND a.date LIKE ?
      WHERE s.is_active = 1
      GROUP BY s.id, s.name, b.name
      ORDER BY b.name ASC, s.name ASC
    ''', [prefix]);

    final attendanceSummary = attRows.map((row) {
      final total = (row['total_days'] as num).toInt();
      final present = (row['present_days'] as num).toInt();
      final absent = (row['absent_days'] as num).toInt();
      final late = (row['late_days'] as num).toInt();
      final pct = total > 0 ? double.parse(((present / total) * 100).toStringAsFixed(1)) : 0.0;
      return MonthlyAttendanceReportRow(
        studentId: (row['student_id'] as num).toInt(),
        studentName: row['student_name'] as String,
        batchName: row['batch_name'] as String,
        totalDays: total,
        presentDays: present,
        absentDays: absent,
        lateDays: late,
        percentage: pct,
      );
    }).toList();

    final feesRes = await getFees(month: month, year: year);
    return (
      attendanceSummary: attendanceSummary,
      feeSummary: feesRes.totals,
      feeRecords: feesRes.fees,
    );
  }
}
