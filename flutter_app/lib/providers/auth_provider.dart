import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService _api;
  final StorageService _storage;

  AdminModel? _admin;
  StudentSessionModel? _studentSession;
  AuthRole? _role;
  bool _isCheckingSession = true;
  bool _isLoading = false;
  bool _needsSetup = false;
  bool _hasLocalSqliteData = false;
  String? _error;
  ThemeMode _themeMode = ThemeMode.light;
  String _instituteName = '';
  String _instituteCode = '';

  AuthProvider(this._api, this._storage) {
    _api.onUnauthorized = () {
      logout();
    };
  }

  AdminModel? get admin => _admin;
  StudentSessionModel? get studentSession => _studentSession;
  AuthRole? get role => _role;
  bool get isAdmin => _role == AuthRole.admin && _admin != null;
  bool get isStudent => _role == AuthRole.student && _studentSession != null;
  bool get isAuthenticated => isAdmin || isStudent;
  bool get isFirebaseMode => _api.isFirebaseMode;
  bool get supportsStudentLogin => _api.supportsStudentLogin;
  bool get isCheckingSession => _isCheckingSession;
  bool get isLoading => _isLoading;
  bool get needsSetup => _needsSetup;
  bool get hasLocalSqliteData => _hasLocalSqliteData;
  String? get error => _error;
  ThemeMode get themeMode => _themeMode;
  String get instituteName => _instituteName;
  String get instituteCode => _instituteCode.isNotEmpty ? _instituteCode : _api.instituteCode;

  void clearError() {
    _error = null;
    notifyListeners();
  }

  void toggleThemeMode() {
    _themeMode = _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
  }

  Future<void> setInstituteName(String name) async {
    final trimmed = name.trim();
    await _storage.saveInstituteName(trimmed);
    await _api.syncInstituteName(trimmed);
    _instituteName = trimmed;
    notifyListeners();
  }

  Future<void> checkAuth() async {
    _isCheckingSession = true;
    _error = null;
    notifyListeners();

    try {
      _instituteName = (await _storage.getInstituteName()) ?? '';
      _instituteCode = (await _storage.getInstituteCode()) ?? '';

      if (_api.isFirebaseMode) {
        _hasLocalSqliteData = await _api.hasLocalSqliteData();
        final restored = await _api.restoreCloudSession();
        if (restored != null) {
          _role = restored.role;
          _admin = restored.admin;
          _studentSession = restored.student;
          _instituteName = restored.instituteName;
          _instituteCode = restored.instituteCode;
        } else {
          _role = null;
          _admin = null;
          _studentSession = null;
        }
        _needsSetup = false;
        return;
      }

      _needsSetup = await _api.needsInitialSetup();
      if (_needsSetup) {
        await _storage.clearSession();
        _admin = null;
        _role = null;
        return;
      }

      final token = await _storage.getToken();
      if (token == null || token.isEmpty) {
        _admin = null;
        _role = null;
      } else {
        try {
          _admin = await _api.getMe();
          _role = AuthRole.admin;
        } on ApiException catch (e) {
          if (e.statusCode == 401) {
            await _storage.clearSession();
            _admin = null;
            _role = null;
          } else {
            final savedUsername = await _storage.getUsername();
            if (savedUsername != null) {
              _admin = AdminModel(id: 1, username: savedUsername);
              _role = AuthRole.admin;
            }
          }
        }
      }
    } finally {
      _isCheckingSession = false;
      notifyListeners();
    }
  }

  Future<bool> setupInitialAdmin({
    required String instituteName,
    required String username,
    required String password,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.setupInitialAdmin(
        instituteName: instituteName,
        username: username,
        password: password,
      );
      await _storage.saveSession(token: res.token, username: res.admin.username);
      _instituteName = instituteName.trim();
      _needsSetup = false;
      _admin = res.admin;
      _studentSession = null;
      _role = AuthRole.admin;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> registerAdminCloud({
    required String instituteName,
    required String name,
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.registerAdmin(
        instituteName: instituteName,
        name: name,
        email: email,
        password: password,
      );
      _admin = res.admin;
      _studentSession = null;
      _role = AuthRole.admin;
      _instituteName = res.instituteName;
      _instituteCode = res.instituteCode;
      _hasLocalSqliteData = await _api.hasLocalSqliteData();
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> loginAdminCloud({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.loginAdminCloud(email: email, password: password);
      _admin = res.admin;
      _studentSession = null;
      _role = AuthRole.admin;
      _instituteName = res.instituteName;
      _instituteCode = res.instituteCode;
      _hasLocalSqliteData = await _api.hasLocalSqliteData();
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> login(String username, String password) async {
    if (_api.isFirebaseMode) {
      return loginAdminCloud(email: username, password: password);
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _api.login(username.trim(), password);
      await _storage.saveSession(token: res.token, username: res.admin.username);
      _needsSetup = false;
      _admin = res.admin;
      _studentSession = null;
      _role = AuthRole.admin;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> loginStudent({
    required String instituteCode,
    required String loginId,
    required String password,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final session = await _api.loginStudent(
        instituteCode: instituteCode,
        loginId: loginId,
        password: password,
      );
      _studentSession = session;
      _admin = null;
      _role = AuthRole.student;
      _instituteName = session.instituteName;
      _instituteCode = session.instituteCode;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<String?> getSavedInstituteCode() => _storage.getInstituteCode();
  Future<String?> getSavedStudentLoginId() => _storage.getLastStudentLoginId();

  Future<void> sendPasswordReset(String email) => _api.sendAdminPasswordReset(email);

  Future<void> logout() async {
    try {
      await _api.signOut();
    } catch (_) {}
    await _storage.clearSession();
    _admin = null;
    _studentSession = null;
    _role = null;
    _error = null;
    notifyListeners();
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _api.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  Future<String> exportBackupJson() => _api.exportBackupJson();

  Future<({int batches, int students, int attendance, int fees, int holidays})> restoreBackupJson(
    String jsonStr,
  ) async {
    final stats = await _api.restoreBackupJson(jsonStr);
    _instituteName = (await _storage.getInstituteName()) ?? _instituteName;
    notifyListeners();
    return stats;
  }

  Future<({int batches, int students, int attendance, int fees, int holidays})>
      migrateLocalSqliteToCloud() async {
    final stats = await _api.migrateLocalSqliteToCloud();
    _instituteName = (await _storage.getInstituteName()) ?? _instituteName;
    notifyListeners();
    return stats;
  }
}
