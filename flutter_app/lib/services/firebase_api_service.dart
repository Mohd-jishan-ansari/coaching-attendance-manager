import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';
import 'api_service.dart';
import 'local_database.dart';
import 'storage_service.dart';

class FirebaseApiService extends ApiService {
  final StorageService _storage;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  String? _ownerUid;
  String _instituteCode = '';
  String _instituteName = '';
  StudentSessionModel? _studentSession;

  FirebaseApiService(this._storage) : super(_storage);

  @override
  bool get isFirebaseMode => true;

  @override
  bool get supportsStudentLogin => true;

  @override
  String get instituteCode => _instituteCode;

  DocumentReference<Map<String, dynamic>> _instDoc(String uid) =>
      _db.collection('institutes').doc(uid);

  String _requireOwnerUid() {
    final uid = _ownerUid ?? _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw ApiException('Please sign in again.', statusCode: 401);
    }
    return uid;
  }

  StudentSessionModel _requireStudentSession() {
    final s = _studentSession;
    if (s == null) {
      throw ApiException('Student session expired. Please sign in again.', statusCode: 401);
    }
    return s;
  }

  int _encodeFeeId(int studentId, int year, int month) =>
      studentId * 1000000 + year * 100 + month;

  String _feeDocId(int studentId, int year, int month) =>
      '${studentId}_${year}_$month';

  String _feeDocIdFromInt(int feeId) {
    final ym = feeId % 1000000;
    final studentId = feeId ~/ 1000000;
    final year = ym ~/ 100;
    final month = ym % 100;
    return _feeDocId(studentId, year, month);
  }

  int _encodeAttendanceId(int studentId, String dateIso) {
    final compact = int.tryParse(dateIso.replaceAll('-', '')) ?? 0;
    return compact * 10000 + (studentId % 10000);
  }

  String _todayIso() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  String _generateInstituteCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random.secure();
    return List.generate(6, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  String _buildStudentAuthEmail(String instituteCode, String loginId) {
    final cleanLogin = loginId.trim().toLowerCase();
    if (cleanLogin.contains('@')) return cleanLogin;
    final codePart = instituteCode.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final idPart = cleanLogin.replaceAll(RegExp(r'[^a-z0-9._-]'), '');
    if (idPart.isEmpty) {
      throw ApiException('Enter a valid Student ID, phone number, or email.');
    }
    return '$codePart.$idPart@student.coachingapp.app';
  }

  String _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Please enter a valid email / login ID.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Invalid login credentials. Please check and try again.';
      case 'email-already-in-use':
        return 'This email or Student Login ID is already registered.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a minute and try again.';
      case 'network-request-failed':
        return 'No internet connection. Please check your network.';
      case 'user-disabled':
        return 'This account has been disabled.';
      default:
        return e.message ?? 'Authentication failed (${e.code}).';
    }
  }

  ApiException _mapFirestoreError(Object e) {
    if (e is ApiException) return e;
    if (e is FirebaseException) {
      if (e.code == 'permission-denied') {
        return ApiException('Access denied by server security rules.', statusCode: 403);
      }
      if (e.code == 'unavailable') {
        return ApiException('Internet unavailable. Please try again when online.');
      }
      return ApiException(e.message ?? 'Cloud database error (${e.code}).');
    }
    return ApiException(e.toString());
  }

  Future<int> _nextId(String ownerUid, String counterField) async {
    return _db.runTransaction<int>((txn) async {
      final ref = _instDoc(ownerUid);
      final snap = await txn.get(ref);
      final data = snap.data() ?? {};
      final counters = Map<String, dynamic>.from((data['counters'] as Map?) ?? {});
      final current = ((counters[counterField] as num?) ?? 0).toInt();
      final next = current + 1;
      counters[counterField] = next;
      txn.set(ref, {'counters': counters, 'updated_at': FieldValue.serverTimestamp()}, SetOptions(merge: true));
      return next;
    });
  }

  // ---------- Auth & Session ----------

  @override
  Future<bool> needsInitialSetup() async => false;

  @override
  Future<({AdminModel admin, String instituteCode, String instituteName})> registerAdmin({
    required String instituteName,
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final cleanInst = instituteName.trim();
      final cleanName = name.trim();
      final cleanEmail = email.trim().toLowerCase();

      final cred = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
      final uid = cred.user!.uid;

      // Pick a unique 6-char Institute Code (retry up to 5 times on rare collision)
      String code = '';
      for (var attempt = 0; attempt < 5; attempt++) {
        final candidate = _generateInstituteCode();
        final codeRef = _db.collection('institute_codes').doc(candidate);
        final exists = (await codeRef.get()).exists;
        if (!exists) {
          code = candidate;
          final batch = _db.batch();
          batch.set(_instDoc(uid), {
            'owner_uid': uid,
            'name': cleanInst,
            'code': code,
            'admin_username': cleanName,
            'owner_email': cleanEmail,
            'counters': {'batches': 0, 'students': 0, 'holidays': 0},
            'created_at': FieldValue.serverTimestamp(),
            'updated_at': FieldValue.serverTimestamp(),
          });
          batch.set(codeRef, {
            'institute_id': uid,
            'name': cleanInst,
            'created_at': FieldValue.serverTimestamp(),
          });
          await batch.commit();
          break;
        }
      }
      if (code.isEmpty) {
        throw ApiException('Could not generate a unique institute code. Please try again.');
      }

      _ownerUid = uid;
      _studentSession = null;
      _instituteCode = code;
      _instituteName = cleanInst;
      await _storage.saveInstituteName(cleanInst);
      await _storage.saveInstituteCode(code);
      await _storage.saveRole('admin');
      await _storage.saveSession(token: uid, username: cleanName);

      return (
        admin: AdminModel(id: 1, username: cleanName, email: cleanEmail, uid: uid),
        instituteCode: code,
        instituteName: cleanInst,
      );
    } on FirebaseAuthException catch (e) {
      throw ApiException(_mapAuthError(e), statusCode: 401);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<({AdminModel admin, String instituteCode, String instituteName})> loginAdminCloud({
    required String email,
    required String password,
  }) async {
    try {
      final cleanEmail = email.trim().toLowerCase();
      final cred = await _auth.signInWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
      final uid = cred.user!.uid;

      final studentCheck = await _db.collection('student_accounts').doc(uid).get();
      if (studentCheck.exists) {
        await _auth.signOut();
        throw ApiException(
          'This account is registered as a Student. Please switch to the Student login tab.',
          statusCode: 403,
        );
      }

      final instSnap = await _instDoc(uid).get();
      if (!instSnap.exists) {
        // Recover missing institute profile cleanly instead of locking the admin out.
        final code = _generateInstituteCode();
        final adminName = cleanEmail.split('@').first;
        final batch = _db.batch();
        batch.set(_instDoc(uid), {
          'owner_uid': uid,
          'name': '',
          'code': code,
          'admin_username': adminName,
          'owner_email': cleanEmail,
          'counters': {'batches': 0, 'students': 0, 'holidays': 0},
          'created_at': FieldValue.serverTimestamp(),
          'updated_at': FieldValue.serverTimestamp(),
        });
        batch.set(_db.collection('institute_codes').doc(code), {
          'institute_id': uid,
          'name': '',
          'created_at': FieldValue.serverTimestamp(),
        });
        await batch.commit();
        _ownerUid = uid;
        _studentSession = null;
        _instituteCode = code;
        _instituteName = '';
        await _storage.saveInstituteCode(code);
        await _storage.saveRole('admin');
        await _storage.saveSession(token: uid, username: adminName);
        return (
          admin: AdminModel(id: 1, username: adminName, email: cleanEmail, uid: uid),
          instituteCode: code,
          instituteName: '',
        );
      }

      final data = instSnap.data()!;
      final instName = (data['name'] as String?) ?? '';
      final code = (data['code'] as String?) ?? '';
      final adminName = (data['admin_username'] as String?) ?? cleanEmail.split('@').first;

      _ownerUid = uid;
      _studentSession = null;
      _instituteCode = code;
      _instituteName = instName;
      await _storage.saveInstituteName(instName);
      await _storage.saveInstituteCode(code);
      await _storage.saveRole('admin');
      await _storage.saveSession(token: uid, username: adminName);

      return (
        admin: AdminModel(id: 1, username: adminName, email: cleanEmail, uid: uid),
        instituteCode: code,
        instituteName: instName,
      );
    } on FirebaseAuthException catch (e) {
      throw ApiException(_mapAuthError(e), statusCode: 401);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<({String token, AdminModel admin})> login(String username, String password) async {
    final res = await loginAdminCloud(email: username, password: password);
    return (token: res.admin.uid ?? '', admin: res.admin);
  }

  @override
  Future<StudentSessionModel> loginStudent({
    required String instituteCode,
    required String loginId,
    required String password,
  }) async {
    try {
      final cleanCode = instituteCode.trim().toUpperCase();
      if (cleanCode.length < 4) {
        throw ApiException('Enter the Institute Code provided by your teacher.');
      }
      final email = _buildStudentAuthEmail(cleanCode, loginId);
      final cred = await _auth.signInWithEmailAndPassword(email: email, password: password);
      final uid = cred.user!.uid;

      final linkSnap = await _db.collection('student_accounts').doc(uid).get();
      if (!linkSnap.exists) {
        await _auth.signOut();
        throw ApiException(
          'Student profile is not linked yet. Please ask your teacher to enable your login.',
          statusCode: 403,
        );
      }

      final link = linkSnap.data()!;
      final instId = link['institute_id'] as String;
      final studentId = (link['student_id'] as num).toInt();

      final instSnap = await _instDoc(instId).get();
      final instData = instSnap.data() ?? {};
      final instName = (instData['name'] as String?) ?? 'Coaching Institute';
      final savedCode = (instData['code'] as String?) ?? cleanCode;

      final stuSnap = await _instDoc(instId).collection('students').doc('$studentId').get();
      if (!stuSnap.exists) {
        await _auth.signOut();
        throw ApiException('Your student record was removed. Contact your teacher.', statusCode: 403);
      }
      final stuData = stuSnap.data()!;
      if (stuData['is_active'] == false || stuData['is_active'] == 0) {
        await _auth.signOut();
        throw ApiException('Your student account is archived. Contact your teacher.', statusCode: 403);
      }
      final batchId = (stuData['batch_id'] as num).toInt();
      final batchSnap = await _instDoc(instId).collection('batches').doc('$batchId').get();
      final batchName = (batchSnap.data()?['name'] as String?) ?? '';

      final session = StudentSessionModel(
        uid: uid,
        instituteId: instId,
        instituteCode: savedCode,
        instituteName: instName,
        studentId: studentId,
        studentName: (stuData['name'] as String?) ?? (link['student_name'] as String? ?? 'Student'),
        batchId: batchId,
        batchName: batchName,
        loginId: (link['login_id'] as String?) ?? loginId.trim(),
      );

      _ownerUid = null;
      _studentSession = session;
      _instituteCode = savedCode;
      _instituteName = instName;
      await _storage.saveInstituteCode(savedCode);
      await _storage.saveInstituteName(instName);
      await _storage.saveLastStudentLoginId(loginId.trim());
      await _storage.saveRole('student');
      await _storage.saveSession(token: uid, username: session.studentName);

      return session;
    } on FirebaseAuthException catch (e) {
      throw ApiException(_mapAuthError(e), statusCode: 401);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<({AuthRole role, AdminModel? admin, StudentSessionModel? student, String instituteName, String instituteCode})?>
      restoreCloudSession() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    try {
      final studentSnap = await _db.collection('student_accounts').doc(user.uid).get();
      if (studentSnap.exists) {
        final link = studentSnap.data()!;
        final instId = link['institute_id'] as String;
        final studentId = (link['student_id'] as num).toInt();

        final instSnap = await _instDoc(instId).get();
        final instData = instSnap.data() ?? {};
        final instName = (instData['name'] as String?) ?? 'Coaching Institute';
        final code = (instData['code'] as String?) ?? '';

        final stuSnap = await _instDoc(instId).collection('students').doc('$studentId').get();
        if (!stuSnap.exists) return null;
        final stuData = stuSnap.data()!;
        final batchId = (stuData['batch_id'] as num).toInt();
        final batchSnap = await _instDoc(instId).collection('batches').doc('$batchId').get();
        final batchName = (batchSnap.data()?['name'] as String?) ?? '';

        final session = StudentSessionModel(
          uid: user.uid,
          instituteId: instId,
          instituteCode: code,
          instituteName: instName,
          studentId: studentId,
          studentName: (stuData['name'] as String?) ?? 'Student',
          batchId: batchId,
          batchName: batchName,
          loginId: (link['login_id'] as String?) ?? '',
        );
        _ownerUid = null;
        _studentSession = session;
        _instituteCode = code;
        _instituteName = instName;
        return (
          role: AuthRole.student,
          admin: null,
          student: session,
          instituteName: instName,
          instituteCode: code,
        );
      }

      final instSnap = await _instDoc(user.uid).get();
      if (!instSnap.exists) return null;
      final data = instSnap.data()!;
      final instName = (data['name'] as String?) ?? '';
      final code = (data['code'] as String?) ?? '';
      final adminName = (data['admin_username'] as String?) ?? (user.email?.split('@').first ?? 'Admin');

      _ownerUid = user.uid;
      _studentSession = null;
      _instituteCode = code;
      _instituteName = instName;

      return (
        role: AuthRole.admin,
        admin: AdminModel(id: 1, username: adminName, email: user.email, uid: user.uid),
        student: null,
        instituteName: instName,
        instituteCode: code,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AdminModel> getMe() async {
    final user = _auth.currentUser;
    if (user == null) throw ApiException('Not signed in', statusCode: 401);
    final instSnap = await _instDoc(user.uid).get();
    final name = (instSnap.data()?['admin_username'] as String?) ?? (user.email?.split('@').first ?? 'Admin');
    return AdminModel(id: 1, username: name, email: user.email, uid: user.uid);
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw ApiException('Please sign in again.', statusCode: 401);
    }
    try {
      final cred = EmailAuthProvider.credential(email: user.email!, password: currentPassword);
      await user.reauthenticateWithCredential(cred);
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw ApiException(_mapAuthError(e));
    }
  }

  @override
  Future<void> sendAdminPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on FirebaseAuthException catch (e) {
      throw ApiException(_mapAuthError(e));
    }
  }

  @override
  Future<void> signOut() async {
    _ownerUid = null;
    _studentSession = null;
    await _auth.signOut();
  }

  @override
  Future<void> syncInstituteName(String name) async {
    final uid = _ownerUid ?? _auth.currentUser?.uid;
    if (uid == null || _studentSession != null) return;
    final clean = name.trim();
    _instituteName = clean;
    final batch = _db.batch();
    batch.set(_instDoc(uid), {'name': clean, 'updated_at': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    if (_instituteCode.isNotEmpty) {
      batch.set(_db.collection('institute_codes').doc(_instituteCode), {'name': clean}, SetOptions(merge: true));
    }
    await batch.commit();
  }

  // ---------- Student Login Management (Secondary Firebase App — doesn't sign out Admin!) ----------

  @override
  Future<StudentModel> createOrLinkStudentLogin({
    required int studentId,
    required String loginId,
    required String password,
  }) async {
    final ownerUid = _requireOwnerUid();
    if (_instituteCode.isEmpty) {
      final inst = await _instDoc(ownerUid).get();
      _instituteCode = (inst.data()?['code'] as String?) ?? '';
    }
    final cleanLogin = loginId.trim();
    if (cleanLogin.length < 3) {
      throw ApiException('Student Login ID must be at least 3 characters.');
    }
    if (password.length < 6) {
      throw ApiException('Student Password / PIN must be at least 6 characters.');
    }

    final stuRef = _instDoc(ownerUid).collection('students').doc('$studentId');
    final stuSnap = await stuRef.get();
    if (!stuSnap.exists) throw ApiException('Student not found.');
    final stuData = stuSnap.data()!;

    final authEmail = _buildStudentAuthEmail(_instituteCode, cleanLogin);

    FirebaseApp? helperApp;
    try {
      const helperName = 'student_auth_creator';
      try {
        helperApp = Firebase.app(helperName);
      } catch (_) {
        helperApp = await Firebase.initializeApp(
          name: helperName,
          options: Firebase.app().options,
        );
      }
      final helperAuth = FirebaseAuth.instanceFor(app: helperApp);
      final cred = await helperAuth.createUserWithEmailAndPassword(
        email: authEmail,
        password: password,
      );
      final studentUid = cred.user!.uid;
      await helperAuth.signOut();

      final batch = _db.batch();
      batch.set(_db.collection('student_accounts').doc(studentUid), {
        'institute_id': ownerUid,
        'student_id': studentId,
        'student_name': stuData['name'] ?? '',
        'login_id': cleanLogin,
        'role': 'student',
        'created_at': FieldValue.serverTimestamp(),
      });
      batch.set(
        stuRef,
        {
          'student_login_id': cleanLogin,
          'student_auth_uid': studentUid,
          'updated_at': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      await batch.commit();

      final batches = await getBatches();
      final batchObj = batches.where((b) => b.id == (stuData['batch_id'] as num).toInt()).firstOrNull;
      return StudentModel.fromJson({
        ...stuData,
        'batch_name': batchObj?.name ?? '',
        'monthly_fee': batchObj?.monthlyFee ?? 0,
        'student_login_id': cleanLogin,
        'student_auth_uid': studentUid,
      });
    } on FirebaseAuthException catch (e) {
      throw ApiException(_mapAuthError(e));
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<StudentModel> removeStudentLogin(int studentId) async {
    final ownerUid = _requireOwnerUid();
    final stuRef = _instDoc(ownerUid).collection('students').doc('$studentId');
    final stuSnap = await stuRef.get();
    if (!stuSnap.exists) throw ApiException('Student not found.');
    final stuData = stuSnap.data()!;
    final oldUid = stuData['student_auth_uid'] as String?;

    final batch = _db.batch();
    if (oldUid != null && oldUid.isNotEmpty) {
      batch.delete(_db.collection('student_accounts').doc(oldUid));
    }
    batch.set(
      stuRef,
      {'student_login_id': null, 'student_auth_uid': null, 'updated_at': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
    await batch.commit();

    final batches = await getBatches();
    final batchObj = batches.where((b) => b.id == (stuData['batch_id'] as num).toInt()).firstOrNull;
    return StudentModel.fromJson({
      ...stuData,
      'batch_name': batchObj?.name ?? '',
      'monthly_fee': batchObj?.monthlyFee ?? 0,
      'student_login_id': null,
      'student_auth_uid': null,
    });
  }

  // ---------- Helpers ----------

  AttendanceRequestModel _docToRequest(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    String fmtTs(dynamic value) {
      if (value is Timestamp) return value.toDate().toIso8601String();
      if (value is String) return value;
      return '';
    }

    return AttendanceRequestModel(
      id: doc.id,
      studentId: (d['student_id'] as num).toInt(),
      studentName: (d['student_name'] as String?) ?? '',
      batchId: (d['batch_id'] as num).toInt(),
      batchName: (d['batch_name'] as String?) ?? '',
      date: (d['date'] as String?) ?? '',
      requestedStatus: (d['requested_status'] as String?) ?? 'present',
      status: (d['status'] as String?) ?? 'pending',
      confirmedStatus: d['confirmed_status'] as String?,
      note: d['note'] as String?,
      requestedAt: fmtTs(d['requested_at']),
      reviewedAt: d['reviewed_at'] != null ? fmtTs(d['reviewed_at']) : null,
    );
  }

  // ---------- Dashboard ----------

  @override
  Future<DashboardSummaryModel> getDashboardSummary() async {
    try {
      final uid = _requireOwnerUid();
      final now = DateTime.now();
      final today = _todayIso();
      final inst = _instDoc(uid);

      final results = await Future.wait([
        inst.collection('students').where('is_active', isEqualTo: true).get(),
        inst.collection('attendance').where('date', isEqualTo: today).get(),
        inst.collection('fees').where('month', isEqualTo: now.month).where('year', isEqualTo: now.year).get(),
        inst.collection('holidays').where('date', isEqualTo: today).limit(1).get(),
        inst.collection('attendance_requests').where('status', isEqualTo: 'pending').get(),
      ]);

      final activeStudents = results[0].docs;
      final attDocs = results[1].docs;
      final feeDocs = results[2].docs;
      final holDocs = results[3].docs;
      final reqDocs = results[4].docs;

      int present = 0, absent = 0, late = 0;
      for (final d in attDocs) {
        final st = d.data()['status'];
        if (st == 'present') {
          present++;
        } else if (st == 'absent') {
          absent++;
        } else if (st == 'late') {
          late++;
        }
      }

      int paidCount = 0, unpaidCount = 0;
      double collected = 0, pending = 0;
      for (final d in feeDocs) {
        final amt = ((d.data()['amount'] as num?) ?? 0).toDouble();
        if (d.data()['status'] == 'paid') {
          paidCount++;
          collected += amt;
        } else {
          unpaidCount++;
          pending += amt;
        }
      }

      return DashboardSummaryModel(
        today: today,
        month: now.month,
        year: now.year,
        totalStudents: activeStudents.length,
        presentToday: present,
        absentToday: absent,
        lateToday: late,
        unpaidFeeCount: unpaidCount,
        paidFeeCount: paidCount,
        collectedAmount: collected,
        pendingAmount: pending,
        pendingRequestsCount: reqDocs.length,
        todayHoliday: holDocs.isNotEmpty ? HolidayModel.fromJson(holDocs.first.data()) : null,
      );
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  // ---------- Batches ----------

  @override
  Future<List<BatchModel>> getBatches() async {
    try {
      final uid = _requireOwnerUid();
      final inst = _instDoc(uid);
      final results = await Future.wait([
        inst.collection('batches').get(),
        inst.collection('students').where('is_active', isEqualTo: true).get(),
      ]);
      final counts = <int, int>{};
      for (final s in results[1].docs) {
        final bId = (s.data()['batch_id'] as num).toInt();
        counts[bId] = (counts[bId] ?? 0) + 1;
      }
      final list = results[0].docs.map((d) {
        final data = d.data();
        final id = (data['id'] as num).toInt();
        return BatchModel.fromJson({...data, 'student_count': counts[id] ?? 0});
      }).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<BatchModel> createBatch(Map<String, dynamic> payload) async {
    try {
      final uid = _requireOwnerUid();
      final id = await _nextId(uid, 'batches');
      final docData = {
        'id': id,
        'name': (payload['name'] as String).trim(),
        'timing': (payload['timing'] as String).trim(),
        'monthly_fee': (payload['monthly_fee'] as num).toDouble(),
        'created_at': FieldValue.serverTimestamp(),
      };
      await _instDoc(uid).collection('batches').doc('$id').set(docData);
      return BatchModel.fromJson({...docData, 'student_count': 0});
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<BatchModel> updateBatch(int id, Map<String, dynamic> payload) async {
    try {
      final uid = _requireOwnerUid();
      final docData = {
        'id': id,
        'name': (payload['name'] as String).trim(),
        'timing': (payload['timing'] as String).trim(),
        'monthly_fee': (payload['monthly_fee'] as num).toDouble(),
        'updated_at': FieldValue.serverTimestamp(),
      };
      await _instDoc(uid).collection('batches').doc('$id').set(docData, SetOptions(merge: true));
      final stuSnap = await _instDoc(uid)
          .collection('students')
          .where('batch_id', isEqualTo: id)
          .where('is_active', isEqualTo: true)
          .get();
      return BatchModel.fromJson({...docData, 'student_count': stuSnap.docs.length});
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<void> deleteBatch(int id) async {
    try {
      final uid = _requireOwnerUid();
      final stuSnap = await _instDoc(uid).collection('students').where('batch_id', isEqualTo: id).limit(1).get();
      if (stuSnap.docs.isNotEmpty) {
        throw ApiException('Cannot delete a batch that still has students assigned to it.');
      }
      await _instDoc(uid).collection('batches').doc('$id').delete();
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  // ---------- Students ----------

  @override
  Future<List<StudentModel>> getStudents({
    String? search,
    int? batchId,
    bool includeInactive = false,
  }) async {
    try {
      final uid = _requireOwnerUid();
      final inst = _instDoc(uid);
      final results = await Future.wait([
        inst.collection('batches').get(),
        inst.collection('students').get(),
      ]);
      final batchMap = <int, Map<String, dynamic>>{};
      for (final b in results[0].docs) {
        final d = b.data();
        batchMap[(d['id'] as num).toInt()] = d;
      }

      final q = search?.trim().toLowerCase() ?? '';
      final list = <StudentModel>[];
      for (final s in results[1].docs) {
        final d = s.data();
        final active = d['is_active'] == true || d['is_active'] == 1;
        if (!includeInactive && !active) continue;
        final bId = (d['batch_id'] as num).toInt();
        if (batchId != null && bId != batchId) continue;

        final name = (d['name'] as String?) ?? '';
        final parent = (d['parent_name'] as String?) ?? '';
        final phone = (d['phone'] as String?) ?? '';
        final parentPhone = (d['parent_phone'] as String?) ?? '';
        if (q.isNotEmpty &&
            !name.toLowerCase().contains(q) &&
            !parent.toLowerCase().contains(q) &&
            !phone.toLowerCase().contains(q) &&
            !parentPhone.toLowerCase().contains(q)) {
          continue;
        }

        final batch = batchMap[bId];
        list.add(StudentModel.fromJson({
          ...d,
          'batch_name': (batch?['name'] as String?) ?? '',
          'monthly_fee': (batch?['monthly_fee'] as num?)?.toDouble() ?? 0,
        }));
      }
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<StudentModel> createStudent(Map<String, dynamic> payload) async {
    try {
      final uid = _requireOwnerUid();
      final id = await _nextId(uid, 'students');
      final batchId = (payload['batch_id'] as num).toInt();
      final batchSnap = await _instDoc(uid).collection('batches').doc('$batchId').get();
      if (!batchSnap.exists) throw ApiException('Selected batch not found.');
      final batchData = batchSnap.data()!;
      final batchFee = (batchData['monthly_fee'] as num).toDouble();
      final customFee = payload['custom_fee'] != null ? (payload['custom_fee'] as num).toDouble() : null;

      final phoneRaw = (payload['phone'] as String?)?.trim() ?? '';
      final docData = {
        'id': id,
        'name': (payload['name'] as String).trim(),
        'phone': phoneRaw.isEmpty ? null : phoneRaw,
        'parent_name': (payload['parent_name'] as String).trim(),
        'parent_phone': (payload['parent_phone'] as String).trim(),
        'batch_id': batchId,
        'custom_fee': customFee,
        'joining_date': payload['joining_date'] as String,
        'is_active': true,
        'created_at': FieldValue.serverTimestamp(),
      };

      final now = DateTime.now();
      final wb = _db.batch();
      wb.set(_instDoc(uid).collection('students').doc('$id'), docData);
      // Automatically create current month's unpaid fee record for the newly added student.
      wb.set(
        _instDoc(uid).collection('fees').doc(_feeDocId(id, now.year, now.month)),
        {
          'id': _encodeFeeId(id, now.year, now.month),
          'student_id': id,
          'month': now.month,
          'year': now.year,
          'amount': customFee ?? batchFee,
          'status': 'unpaid',
          'paid_date': null,
          'payment_mode': null,
          'note': null,
        },
        SetOptions(merge: true),
      );
      await wb.commit();

      return StudentModel.fromJson({
        ...docData,
        'batch_name': batchData['name'],
        'monthly_fee': batchFee,
      });
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<StudentModel> updateStudent(int id, Map<String, dynamic> payload) async {
    try {
      final uid = _requireOwnerUid();
      final batchId = (payload['batch_id'] as num).toInt();
      final batchSnap = await _instDoc(uid).collection('batches').doc('$batchId').get();
      final batchData = batchSnap.data() ?? {};
      final phoneRaw = (payload['phone'] as String?)?.trim() ?? '';
      final customFee = payload['custom_fee'] != null ? (payload['custom_fee'] as num).toDouble() : null;

      final updateData = {
        'id': id,
        'name': (payload['name'] as String).trim(),
        'phone': phoneRaw.isEmpty ? null : phoneRaw,
        'parent_name': (payload['parent_name'] as String).trim(),
        'parent_phone': (payload['parent_phone'] as String).trim(),
        'batch_id': batchId,
        'custom_fee': customFee,
        'joining_date': payload['joining_date'] as String,
        'is_active': payload['is_active'] == true || payload['is_active'] == 1,
        'updated_at': FieldValue.serverTimestamp(),
      };
      await _instDoc(uid).collection('students').doc('$id').set(updateData, SetOptions(merge: true));
      final updatedSnap = await _instDoc(uid).collection('students').doc('$id').get();

      return StudentModel.fromJson({
        ...updatedSnap.data()!,
        'batch_name': batchData['name'] ?? '',
        'monthly_fee': (batchData['monthly_fee'] as num?)?.toDouble() ?? 0,
      });
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<void> deleteStudent(int id) async {
    try {
      final uid = _requireOwnerUid();
      await _instDoc(uid)
          .collection('students')
          .doc('$id')
          .set({'is_active': false, 'updated_at': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  // ---------- Attendance (Admin) ----------

  @override
  Future<({HolidayModel? holiday, List<AttendanceItemModel> students})> getBatchAttendance({
    required int batchId,
    required String date,
  }) async {
    try {
      final uid = _requireOwnerUid();
      final inst = _instDoc(uid);
      final results = await Future.wait([
        inst.collection('holidays').where('date', isEqualTo: date).limit(1).get(),
        inst.collection('students').where('batch_id', isEqualTo: batchId).where('is_active', isEqualTo: true).get(),
        inst.collection('attendance').where('date', isEqualTo: date).get(),
      ]);

      final holiday = results[0].docs.isNotEmpty
          ? HolidayModel.fromJson(results[0].docs.first.data())
          : null;
      final statusMap = <int, String>{};
      for (final d in results[2].docs) {
        statusMap[(d.data()['student_id'] as num).toInt()] = d.data()['status'] as String;
      }

      final items = results[1].docs.map((d) {
        final s = d.data();
        final sId = (s['id'] as num).toInt();
        return AttendanceItemModel(
          studentId: sId,
          name: (s['name'] as String?) ?? '',
          phone: s['phone'] as String?,
          parentName: (s['parent_name'] as String?) ?? '',
          parentPhone: (s['parent_phone'] as String?) ?? '',
          status: statusMap[sId],
        );
      }).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      return (holiday: holiday, students: items);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<int> saveBulkAttendance({
    required int batchId,
    required String date,
    required List<Map<String, dynamic>> records,
    bool overrideHoliday = false,
  }) async {
    try {
      final uid = _requireOwnerUid();
      final inst = _instDoc(uid);

      if (!overrideHoliday) {
        final holSnap = await inst.collection('holidays').where('date', isEqualTo: date).limit(1).get();
        if (holSnap.docs.isNotEmpty) {
          final title = holSnap.docs.first.data()['title'] ?? 'Holiday';
          throw ApiException(
            'Cannot save attendance on $date because it is marked as "$title".',
            statusCode: 409,
            data: {'is_holiday': true},
          );
        }
      }

      final wb = _db.batch();
      for (final r in records) {
        final sId = (r['student_id'] as num).toInt();
        final status = r['status'] as String;
        final docId = '${sId}_$date';
        wb.set(inst.collection('attendance').doc(docId), {
          'id': _encodeAttendanceId(sId, date),
          'student_id': sId,
          'date': date,
          'status': status,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
      await wb.commit();
      return records.length;
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<StudentAttendanceHistoryModel> getStudentAttendanceHistory({
    required int studentId,
    required int month,
    required int year,
  }) async {
    try {
      final uid = _requireOwnerUid();
      return await _buildAttendanceHistory(uid, studentId, month, year);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  Future<StudentAttendanceHistoryModel> _buildAttendanceHistory(
    String instId,
    int studentId,
    int month,
    int year,
  ) async {
    final prefix = '$year-${month.toString().padLeft(2, '0')}-';
    final snap = await _instDoc(instId)
        .collection('attendance')
        .where('student_id', isEqualTo: studentId)
        .get();

    final recs = <StudentAttendanceRecord>[];
    int present = 0, absent = 0, late = 0;
    for (final d in snap.docs) {
      final data = d.data();
      final date = (data['date'] as String?) ?? '';
      if (!date.startsWith(prefix)) continue;
      final status = (data['status'] as String?) ?? 'absent';
      if (status == 'present') {
        present++;
      } else if (status == 'absent') {
        absent++;
      } else {
        late++;
      }
      recs.add(StudentAttendanceRecord(
        id: ((data['id'] as num?) ?? _encodeAttendanceId(studentId, date)).toInt(),
        date: date,
        status: status,
      ));
    }
    recs.sort((a, b) => a.date.compareTo(b.date));
    final total = recs.length;
    final pct = total > 0 ? double.parse((((present + late) / total) * 100).toStringAsFixed(1)) : 0.0;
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
  Future<int> generateFees({required int month, required int year}) async {
    try {
      final uid = _requireOwnerUid();
      final inst = _instDoc(uid);
      final results = await Future.wait([
        inst.collection('batches').get(),
        inst.collection('students').where('is_active', isEqualTo: true).get(),
        inst.collection('fees').where('month', isEqualTo: month).where('year', isEqualTo: year).get(),
      ]);

      final batchFeeMap = <int, double>{};
      for (final b in results[0].docs) {
        final d = b.data();
        batchFeeMap[(d['id'] as num).toInt()] = (d['monthly_fee'] as num).toDouble();
      }
      final existingStudents = <int>{};
      for (final f in results[2].docs) {
        existingStudents.add((f.data()['student_id'] as num).toInt());
      }

      int created = 0;
      WriteBatch wb = _db.batch();
      int ops = 0;
      for (final s in results[1].docs) {
        final d = s.data();
        final sId = (d['id'] as num).toInt();
        if (existingStudents.contains(sId)) continue;
        final bId = (d['batch_id'] as num).toInt();
        final customFee = d['custom_fee'] != null ? (d['custom_fee'] as num).toDouble() : null;
        final amt = customFee ?? batchFeeMap[bId] ?? 0;

        wb.set(inst.collection('fees').doc(_feeDocId(sId, year, month)), {
          'id': _encodeFeeId(sId, year, month),
          'student_id': sId,
          'month': month,
          'year': year,
          'amount': amt,
          'status': 'unpaid',
          'paid_date': null,
          'payment_mode': null,
          'note': null,
        });
        created++;
        ops++;
        if (ops >= 400) {
          await wb.commit();
          wb = _db.batch();
          ops = 0;
        }
      }
      if (ops > 0) await wb.commit();
      return created;
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<({FeeTotalsModel totals, List<FeeModel> fees})> getFees({
    required int month,
    required int year,
    String status = 'all',
    int? batchId,
    String? search,
  }) async {
    try {
      await generateFees(month: month, year: year);
      final uid = _requireOwnerUid();
      final inst = _instDoc(uid);
      final results = await Future.wait([
        inst.collection('batches').get(),
        inst.collection('students').get(),
        inst.collection('fees').where('month', isEqualTo: month).where('year', isEqualTo: year).get(),
      ]);

      final batchMap = <int, String>{};
      for (final b in results[0].docs) {
        final d = b.data();
        batchMap[(d['id'] as num).toInt()] = (d['name'] as String?) ?? '';
      }
      final stuMap = <int, Map<String, dynamic>>{};
      for (final s in results[1].docs) {
        final d = s.data();
        stuMap[(d['id'] as num).toInt()] = d;
      }

      double totalAmt = 0, collected = 0, pending = 0;
      int paidCount = 0, unpaidCount = 0;
      final allFees = <FeeModel>[];
      final q = search?.trim().toLowerCase() ?? '';

      for (final f in results[2].docs) {
        final fd = f.data();
        final sId = (fd['student_id'] as num).toInt();
        final stu = stuMap[sId];
        if (stu == null) continue;
        final bId = (stu['batch_id'] as num).toInt();
        final amount = ((fd['amount'] as num?) ?? 0).toDouble();
        final feeStatus = (fd['status'] as String?) ?? 'unpaid';

        totalAmt += amount;
        if (feeStatus == 'paid') {
          paidCount++;
          collected += amount;
        } else {
          unpaidCount++;
          pending += amount;
        }

        if (status != 'all' && feeStatus != status) continue;
        if (batchId != null && bId != batchId) continue;

        final sName = (stu['name'] as String?) ?? '';
        final pName = (stu['parent_name'] as String?) ?? '';
        if (q.isNotEmpty && !sName.toLowerCase().contains(q) && !pName.toLowerCase().contains(q)) {
          continue;
        }

        allFees.add(FeeModel(
          id: ((fd['id'] as num?) ?? _encodeFeeId(sId, year, month)).toInt(),
          studentId: sId,
          month: month,
          year: year,
          amount: amount,
          status: feeStatus,
          paidDate: fd['paid_date'] as String?,
          paymentMode: fd['payment_mode'] as String?,
          note: fd['note'] as String?,
          studentName: sName,
          parentName: pName,
          parentPhone: (stu['parent_phone'] as String?) ?? '',
          batchName: batchMap[bId] ?? '',
        ));
      }
      allFees.sort((a, b) => a.studentName.toLowerCase().compareTo(b.studentName.toLowerCase()));

      return (
        totals: FeeTotalsModel(
          totalAmount: totalAmt,
          collectedAmount: collected,
          pendingAmount: pending,
          paidCount: paidCount,
          unpaidCount: unpaidCount,
        ),
        fees: allFees,
      );
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  Future<FeeModel> _readFeeModel(String uid, String docId) async {
    final snap = await _instDoc(uid).collection('fees').doc(docId).get();
    if (!snap.exists) throw ApiException('Fee record not found.');
    final fd = snap.data()!;
    final sId = (fd['student_id'] as num).toInt();
    final stuSnap = await _instDoc(uid).collection('students').doc('$sId').get();
    final stu = stuSnap.data() ?? {};
    final bId = (stu['batch_id'] as num?)?.toInt();
    String batchName = '';
    if (bId != null) {
      final bSnap = await _instDoc(uid).collection('batches').doc('$bId').get();
      batchName = (bSnap.data()?['name'] as String?) ?? '';
    }
    return FeeModel(
      id: ((fd['id'] as num?) ?? _encodeFeeId(sId, (fd['year'] as num).toInt(), (fd['month'] as num).toInt())).toInt(),
      studentId: sId,
      month: (fd['month'] as num).toInt(),
      year: (fd['year'] as num).toInt(),
      amount: ((fd['amount'] as num?) ?? 0).toDouble(),
      status: (fd['status'] as String?) ?? 'unpaid',
      paidDate: fd['paid_date'] as String?,
      paymentMode: fd['payment_mode'] as String?,
      note: fd['note'] as String?,
      studentName: (stu['name'] as String?) ?? '',
      parentName: (stu['parent_name'] as String?) ?? '',
      parentPhone: (stu['parent_phone'] as String?) ?? '',
      batchName: batchName,
    );
  }

  @override
  Future<FeeModel> markFeePaid({
    required int feeId,
    required String paymentMode,
    required String paidDate,
    String? note,
  }) async {
    try {
      final uid = _requireOwnerUid();
      final docId = _feeDocIdFromInt(feeId);
      await _instDoc(uid).collection('fees').doc(docId).set({
        'status': 'paid',
        'payment_mode': paymentMode,
        'paid_date': paidDate,
        'note': note,
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return await _readFeeModel(uid, docId);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<FeeModel> markFeeUnpaid(int feeId) async {
    try {
      final uid = _requireOwnerUid();
      final docId = _feeDocIdFromInt(feeId);
      await _instDoc(uid).collection('fees').doc(docId).set({
        'status': 'unpaid',
        'payment_mode': null,
        'paid_date': null,
        'note': null,
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return await _readFeeModel(uid, docId);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<FeeModel> updateFeeAmount(int feeId, double amount) async {
    try {
      final uid = _requireOwnerUid();
      final docId = _feeDocIdFromInt(feeId);
      await _instDoc(uid).collection('fees').doc(docId).set({
        'amount': amount,
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return await _readFeeModel(uid, docId);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<List<FeeModel>> getStudentFeeHistory(int studentId) async {
    try {
      final uid = _requireOwnerUid();
      return await _fetchStudentFeesForInstitute(uid, studentId);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  Future<List<FeeModel>> _fetchStudentFeesForInstitute(String instId, int studentId) async {
    final inst = _instDoc(instId);
    final stuSnap = await inst.collection('students').doc('$studentId').get();
    final stu = stuSnap.data() ?? {};
    final bId = (stu['batch_id'] as num?)?.toInt();
    String batchName = '';
    if (bId != null) {
      final bSnap = await inst.collection('batches').doc('$bId').get();
      batchName = (bSnap.data()?['name'] as String?) ?? '';
    }
    final snap = await inst.collection('fees').where('student_id', isEqualTo: studentId).get();
    final list = snap.docs.map((d) {
      final fd = d.data();
      final m = (fd['month'] as num).toInt();
      final y = (fd['year'] as num).toInt();
      return FeeModel(
        id: ((fd['id'] as num?) ?? _encodeFeeId(studentId, y, m)).toInt(),
        studentId: studentId,
        month: m,
        year: y,
        amount: ((fd['amount'] as num?) ?? 0).toDouble(),
        status: (fd['status'] as String?) ?? 'unpaid',
        paidDate: fd['paid_date'] as String?,
        paymentMode: fd['payment_mode'] as String?,
        note: fd['note'] as String?,
        studentName: (stu['name'] as String?) ?? '',
        parentName: (stu['parent_name'] as String?) ?? '',
        parentPhone: (stu['parent_phone'] as String?) ?? '',
        batchName: batchName,
      );
    }).toList()
      ..sort((a, b) => (b.year * 100 + b.month).compareTo(a.year * 100 + a.month));
    return list;
  }

  // ---------- Holidays ----------

  @override
  Future<List<HolidayModel>> getHolidays() async {
    try {
      final uid = _requireOwnerUid();
      return await _fetchHolidays(uid);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  Future<List<HolidayModel>> _fetchHolidays(String instId) async {
    final snap = await _instDoc(instId).collection('holidays').get();
    return snap.docs.map((d) => HolidayModel.fromJson(d.data())).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  @override
  Future<HolidayModel> createHoliday(Map<String, dynamic> payload) async {
    try {
      final uid = _requireOwnerUid();
      final date = payload['date'] as String;
      final existing = await _instDoc(uid).collection('holidays').where('date', isEqualTo: date).limit(1).get();
      if (existing.docs.isNotEmpty) {
        throw ApiException('A holiday already exists on $date.');
      }
      final id = await _nextId(uid, 'holidays');
      final docData = {
        'id': id,
        'date': date,
        'title': (payload['title'] as String).trim(),
        'description': payload['description'],
        'type': (payload['type'] as String?) ?? 'holiday',
      };
      await _instDoc(uid).collection('holidays').doc('$id').set(docData);
      return HolidayModel.fromJson(docData);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<HolidayModel> updateHoliday(int id, Map<String, dynamic> payload) async {
    try {
      final uid = _requireOwnerUid();
      final docData = {
        'id': id,
        'date': payload['date'] as String,
        'title': (payload['title'] as String).trim(),
        'description': payload['description'],
        'type': (payload['type'] as String?) ?? 'holiday',
      };
      await _instDoc(uid).collection('holidays').doc('$id').set(docData, SetOptions(merge: true));
      return HolidayModel.fromJson(docData);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<void> deleteHoliday(int id) async {
    try {
      final uid = _requireOwnerUid();
      await _instDoc(uid).collection('holidays').doc('$id').delete();
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  // ---------- Reports ----------

  @override
  Future<({
    List<MonthlyAttendanceReportRow> attendanceSummary,
    FeeTotalsModel feeSummary,
    List<FeeModel> feeRecords,
  })> getMonthlyReport({required int month, required int year}) async {
    try {
      final uid = _requireOwnerUid();
      final feesData = await getFees(month: month, year: year);
      final inst = _instDoc(uid);
      final results = await Future.wait([
        inst.collection('batches').get(),
        inst.collection('students').where('is_active', isEqualTo: true).get(),
        inst.collection('attendance').get(),
      ]);

      final batchMap = <int, String>{};
      for (final b in results[0].docs) {
        final d = b.data();
        batchMap[(d['id'] as num).toInt()] = (d['name'] as String?) ?? '';
      }

      final prefix = '$year-${month.toString().padLeft(2, '0')}-';
      final attStats = <int, List<int>>{}; // [present, absent, late]
      for (final a in results[2].docs) {
        final d = a.data();
        final date = (d['date'] as String?) ?? '';
        if (!date.startsWith(prefix)) continue;
        final sId = (d['student_id'] as num).toInt();
        final st = d['status'];
        attStats.putIfAbsent(sId, () => [0, 0, 0]);
        if (st == 'present') {
          attStats[sId]![0]++;
        } else if (st == 'absent') {
          attStats[sId]![1]++;
        } else if (st == 'late') {
          attStats[sId]![2]++;
        }
      }

      final rows = results[1].docs.map((s) {
        final sd = s.data();
        final sId = (sd['id'] as num).toInt();
        final st = attStats[sId] ?? [0, 0, 0];
        final total = st[0] + st[1] + st[2];
        final pct = total > 0 ? double.parse((((st[0] + st[2]) / total) * 100).toStringAsFixed(1)) : 0.0;
        return MonthlyAttendanceReportRow(
          studentId: sId,
          studentName: (sd['name'] as String?) ?? '',
          batchName: batchMap[(sd['batch_id'] as num).toInt()] ?? '',
          totalDays: total,
          presentDays: st[0],
          absentDays: st[1],
          lateDays: st[2],
          percentage: pct,
        );
      }).toList()
        ..sort((a, b) => a.studentName.toLowerCase().compareTo(b.studentName.toLowerCase()));

      return (
        attendanceSummary: rows,
        feeSummary: feesData.totals,
        feeRecords: feesData.fees,
      );
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  // ---------- Attendance Requests (Real-Time Stream + Approval Workflow) ----------

  @override
  Stream<List<AttendanceRequestModel>> watchPendingRequests() {
    final uid = _ownerUid ?? _auth.currentUser?.uid;
    if (uid == null || _studentSession != null) {
      return const Stream.empty();
    }
    return _instDoc(uid)
        .collection('attendance_requests')
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(_docToRequest).toList()
        ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
      return list;
    });
  }

  @override
  Future<List<AttendanceRequestModel>> getAttendanceRequests({String status = 'pending'}) async {
    try {
      final uid = _requireOwnerUid();
      final query = status == 'all'
          ? _instDoc(uid).collection('attendance_requests')
          : _instDoc(uid).collection('attendance_requests').where('status', isEqualTo: status);
      final snap = await query.get();
      final list = snap.docs.map(_docToRequest).toList()
        ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
      return list;
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<void> approveAttendanceRequest(
    AttendanceRequestModel request, {
    String? statusOverride,
  }) async {
    try {
      final uid = _requireOwnerUid();
      final inst = _instDoc(uid);
      final finalStatus = statusOverride ?? request.requestedStatus;
      final wb = _db.batch();
      // Only when Admin approves does it get stored in confirmed `attendance` collection!
      wb.set(inst.collection('attendance').doc('${request.studentId}_${request.date}'), {
        'id': _encodeAttendanceId(request.studentId, request.date),
        'student_id': request.studentId,
        'date': request.date,
        'status': finalStatus,
        'updated_at': FieldValue.serverTimestamp(),
      });
      wb.set(
        inst.collection('attendance_requests').doc(request.id),
        {
          'status': 'approved',
          'confirmed_status': finalStatus,
          'reviewed_at': FieldValue.serverTimestamp(),
          'reviewed_by': uid,
        },
        SetOptions(merge: true),
      );
      await wb.commit();
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<void> rejectAttendanceRequest(AttendanceRequestModel request) async {
    try {
      final uid = _requireOwnerUid();
      await _instDoc(uid).collection('attendance_requests').doc(request.id).set(
        {
          'status': 'rejected',
          'confirmed_status': null,
          'reviewed_at': FieldValue.serverTimestamp(),
          'reviewed_by': uid,
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  // ---------- Student Portal ----------

  @override
  Future<AttendanceRequestModel> submitStudentAttendanceRequest({
    required String date,
    required String requestedStatus,
    String? note,
  }) async {
    try {
      final s = _requireStudentSession();
      final inst = _instDoc(s.instituteId);

      // Block requests on declared holiday dates.
      final holSnap = await inst.collection('holidays').where('date', isEqualTo: date).limit(1).get();
      if (holSnap.docs.isNotEmpty) {
        final title = holSnap.docs.first.data()['title'] ?? 'Holiday';
        throw ApiException('Today is marked as "$title". Attendance requests are disabled.');
      }

      // If admin already confirmed attendance for this date, do not overwrite.
      final confirmedSnap = await inst.collection('attendance').doc('${s.studentId}_$date').get();
      if (confirmedSnap.exists) {
        final st = confirmedSnap.data()?['status'] ?? 'marked';
        throw ApiException('Attendance for $date is already confirmed by Admin as ${st.toString().toUpperCase()}.');
      }

      final docId = '${s.studentId}_$date';
      final cleanNote = note?.trim();
      await inst.collection('attendance_requests').doc(docId).set({
        'student_id': s.studentId,
        'student_name': s.studentName,
        'batch_id': s.batchId,
        'batch_name': s.batchName,
        'date': date,
        'requested_status': requestedStatus == 'late' ? 'late' : 'present',
        'status': 'pending',
        'confirmed_status': null,
        'note': (cleanNote != null && cleanNote.isNotEmpty) ? cleanNote : null,
        'requested_at': FieldValue.serverTimestamp(),
        'reviewed_at': null,
        'reviewed_by': null,
      });

      final snap = await inst.collection('attendance_requests').doc(docId).get();
      return _docToRequest(snap);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<List<AttendanceRequestModel>> getMyAttendanceRequests() async {
    try {
      final s = _requireStudentSession();
      final snap = await _instDoc(s.instituteId)
          .collection('attendance_requests')
          .where('student_id', isEqualTo: s.studentId)
          .get();
      return snap.docs.map(_docToRequest).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<StudentModel?> getMyStudentProfile() async {
    try {
      final s = _requireStudentSession();
      final inst = _instDoc(s.instituteId);
      final stuSnap = await inst.collection('students').doc('${s.studentId}').get();
      if (!stuSnap.exists) return null;
      final sd = stuSnap.data()!;
      final bId = (sd['batch_id'] as num).toInt();
      final batchSnap = await inst.collection('batches').doc('$bId').get();
      final bd = batchSnap.data() ?? {};
      return StudentModel.fromJson({
        ...sd,
        'batch_name': (bd['name'] as String?) ?? '',
        'monthly_fee': (bd['monthly_fee'] as num?)?.toDouble() ?? 0,
      });
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<String?> getMyTodayConfirmedAttendance(String date) async {
    try {
      final s = _requireStudentSession();
      final snap = await _instDoc(s.instituteId).collection('attendance').doc('${s.studentId}_$date').get();
      if (!snap.exists) return null;
      return snap.data()?['status'] as String?;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<StudentAttendanceHistoryModel> getMyAttendanceHistory({
    required int month,
    required int year,
  }) async {
    try {
      final s = _requireStudentSession();
      return await _buildAttendanceHistory(s.instituteId, s.studentId, month, year);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<List<FeeModel>> getMyFees() async {
    try {
      final s = _requireStudentSession();
      return await _fetchStudentFeesForInstitute(s.instituteId, s.studentId);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  @override
  Future<List<HolidayModel>> getMyHolidays() async {
    try {
      final s = _requireStudentSession();
      return await _fetchHolidays(s.instituteId);
    } catch (e) {
      throw _mapFirestoreError(e);
    }
  }

  // ---------- JSON Backup Export / Restore (Cloud) ----------

  @override
  Future<String> exportBackupJson() async {
    final uid = _requireOwnerUid();
    final inst = _instDoc(uid);
    final results = await Future.wait([
      inst.get(),
      inst.collection('batches').get(),
      inst.collection('students').get(),
      inst.collection('attendance').get(),
      inst.collection('fees').get(),
      inst.collection('holidays').get(),
    ]);
    final instData = (results[0] as DocumentSnapshot<Map<String, dynamic>>).data() ?? {};
    List<Map<String, dynamic>> cleanDocs(QuerySnapshot<Map<String, dynamic>> qs) {
      return qs.docs.map((d) {
        final copy = Map<String, dynamic>.from(d.data());
        copy.removeWhere((_, v) => v is Timestamp);
        return copy;
      }).toList();
    }

    return const JsonEncoder.withIndent('  ').convert({
      'app': 'Coaching Attendance Manager',
      'version': 2,
      'exported_at': DateTime.now().toIso8601String(),
      'institute_name': (instData['name'] as String?) ?? _instituteName,
      'batches': cleanDocs(results[1] as QuerySnapshot<Map<String, dynamic>>),
      'students': cleanDocs(results[2] as QuerySnapshot<Map<String, dynamic>>),
      'attendance': cleanDocs(results[3] as QuerySnapshot<Map<String, dynamic>>),
      'fees': cleanDocs(results[4] as QuerySnapshot<Map<String, dynamic>>),
      'holidays': cleanDocs(results[5] as QuerySnapshot<Map<String, dynamic>>),
    });
  }

  @override
  Future<({int batches, int students, int attendance, int fees, int holidays})> restoreBackupJson(
    String jsonStr,
  ) async {
    final uid = _requireOwnerUid();
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic>) {
      throw ApiException('Invalid backup JSON format.');
    }

    final batches = List<Map<String, dynamic>>.from(
        ((decoded['batches'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final students = List<Map<String, dynamic>>.from(
        ((decoded['students'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final attendance = List<Map<String, dynamic>>.from(
        ((decoded['attendance'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final fees = List<Map<String, dynamic>>.from(
        ((decoded['fees'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final holidays = List<Map<String, dynamic>>.from(
        ((decoded['holidays'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));

    return _uploadMapsToFirestore(
      uid: uid,
      instName: (decoded['institute_name'] as String?)?.trim() ?? '',
      batches: batches,
      students: students,
      attendance: attendance,
      fees: fees,
      holidays: holidays,
    );
  }

  // ---------- Safe One-Tap Migration from Old Local SQLite Phone DB ----------

  @override
  Future<bool> hasLocalSqliteData() async {
    if (kIsWeb) return false;
    try {
      final dbPath = await getDatabasesPath();
      final fullPath = p.join(dbPath, 'coaching_manager.db');
      if (!await File(fullPath).exists()) return false;
      final db = await LocalDatabase.instance.database;
      final b = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM batches')) ?? 0;
      final s = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM students')) ?? 0;
      final h = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM holidays')) ?? 0;
      return (b + s + h) > 0;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<({int batches, int students, int attendance, int fees, int holidays})>
      migrateLocalSqliteToCloud() async {
    final uid = _requireOwnerUid();
    if (kIsWeb) {
      throw ApiException('Local phone migration is only available on Android/iOS.');
    }
    final db = await LocalDatabase.instance.database;
    final settings = await db.query('app_settings', where: 'key = ?', whereArgs: ['institute_name']);
    final instName = settings.isNotEmpty ? ((settings.first['value'] as String?) ?? '') : '';

    final batches = (await db.query('batches')).map((e) => Map<String, dynamic>.from(e)).toList();
    final students = (await db.query('students')).map((e) => Map<String, dynamic>.from(e)).toList();
    final attendance = (await db.query('attendance')).map((e) => Map<String, dynamic>.from(e)).toList();
    final fees = (await db.query('fees')).map((e) => Map<String, dynamic>.from(e)).toList();
    final holidays = (await db.query('holidays')).map((e) => Map<String, dynamic>.from(e)).toList();

    return _uploadMapsToFirestore(
      uid: uid,
      instName: instName,
      batches: batches,
      students: students,
      attendance: attendance,
      fees: fees,
      holidays: holidays,
    );
  }

  Future<({int batches, int students, int attendance, int fees, int holidays})> _uploadMapsToFirestore({
    required String uid,
    required String instName,
    required List<Map<String, dynamic>> batches,
    required List<Map<String, dynamic>> students,
    required List<Map<String, dynamic>> attendance,
    required List<Map<String, dynamic>> fees,
    required List<Map<String, dynamic>> holidays,
  }) async {
    final inst = _instDoc(uid);
    WriteBatch wb = _db.batch();
    int ops = 0;

    Future<void> flushIfFull() async {
      if (ops >= 400) {
        await wb.commit();
        wb = _db.batch();
        ops = 0;
      }
    }

    int maxBatch = 0, maxStudent = 0, maxHoliday = 0;

    for (final b in batches) {
      final id = (b['id'] as num).toInt();
      if (id > maxBatch) maxBatch = id;
      wb.set(inst.collection('batches').doc('$id'), {
        'id': id,
        'name': b['name'],
        'timing': b['timing'],
        'monthly_fee': (b['monthly_fee'] as num).toDouble(),
      }, SetOptions(merge: true));
      ops++;
      await flushIfFull();
    }

    for (final s in students) {
      final id = (s['id'] as num).toInt();
      if (id > maxStudent) maxStudent = id;
      wb.set(inst.collection('students').doc('$id'), {
        'id': id,
        'name': s['name'],
        'phone': s['phone'],
        'parent_name': s['parent_name'],
        'parent_phone': s['parent_phone'],
        'batch_id': (s['batch_id'] as num).toInt(),
        'custom_fee': s['custom_fee'] != null ? (s['custom_fee'] as num).toDouble() : null,
        'joining_date': s['joining_date'],
        'is_active': s['is_active'] == 1 || s['is_active'] == true,
      }, SetOptions(merge: true));
      ops++;
      await flushIfFull();
    }

    for (final a in attendance) {
      final sId = (a['student_id'] as num).toInt();
      final date = a['date'] as String;
      wb.set(inst.collection('attendance').doc('${sId}_$date'), {
        'id': _encodeAttendanceId(sId, date),
        'student_id': sId,
        'date': date,
        'status': a['status'],
      }, SetOptions(merge: true));
      ops++;
      await flushIfFull();
    }

    for (final f in fees) {
      final sId = (f['student_id'] as num).toInt();
      final m = (f['month'] as num).toInt();
      final y = (f['year'] as num).toInt();
      wb.set(inst.collection('fees').doc(_feeDocId(sId, y, m)), {
        'id': _encodeFeeId(sId, y, m),
        'student_id': sId,
        'month': m,
        'year': y,
        'amount': (f['amount'] as num).toDouble(),
        'status': f['status'],
        'paid_date': f['paid_date'],
        'payment_mode': f['payment_mode'],
        'note': f['note'],
      }, SetOptions(merge: true));
      ops++;
      await flushIfFull();
    }

    for (final h in holidays) {
      final id = (h['id'] as num).toInt();
      if (id > maxHoliday) maxHoliday = id;
      wb.set(inst.collection('holidays').doc('$id'), {
        'id': id,
        'date': h['date'],
        'title': h['title'],
        'description': h['description'],
        'type': h['type'] ?? 'holiday',
      }, SetOptions(merge: true));
      ops++;
      await flushIfFull();
    }

    if (ops > 0) await wb.commit();

    // Advance counters safely so future adds never overwrite migrated records.
    await _db.runTransaction((txn) async {
      final snap = await txn.get(inst);
      final data = snap.data() ?? {};
      final counters = Map<String, dynamic>.from((data['counters'] as Map?) ?? {});
      final curB = ((counters['batches'] as num?) ?? 0).toInt();
      final curS = ((counters['students'] as num?) ?? 0).toInt();
      final curH = ((counters['holidays'] as num?) ?? 0).toInt();
      final update = <String, dynamic>{
        'counters': {
          'batches': max(curB, maxBatch),
          'students': max(curS, maxStudent),
          'holidays': max(curH, maxHoliday),
        },
        'updated_at': FieldValue.serverTimestamp(),
      };
      if (instName.isNotEmpty && ((data['name'] as String?) ?? '').isEmpty) {
        update['name'] = instName;
        _instituteName = instName;
      }
      txn.set(inst, update, SetOptions(merge: true));
    });

    if (_instituteName.isNotEmpty) {
      await _storage.saveInstituteName(_instituteName);
    }

    return (
      batches: batches.length,
      students: students.length,
      attendance: attendance.length,
      fees: fees.length,
      holidays: holidays.length,
    );
  }
}
