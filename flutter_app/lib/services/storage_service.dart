import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StorageService {
  static const _tokenKey = 'coaching_admin_jwt';
  static const _usernameKey = 'coaching_admin_username';
  static const _instituteNameKey = 'coaching_institute_name';
  static const _instituteCodeKey = 'coaching_institute_code';
  static const _lastStudentLoginIdKey = 'coaching_last_student_login_id';
  static const _roleKey = 'coaching_auth_role';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Future<void> saveSession({required String token, required String username}) async {
    await _storage.write(key: _tokenKey, value: token);
    await _storage.write(key: _usernameKey, value: username);
  }

  Future<String?> getToken() => _storage.read(key: _tokenKey);

  Future<String?> getUsername() => _storage.read(key: _usernameKey);

  Future<void> saveRole(String role) => _storage.write(key: _roleKey, value: role);

  Future<String?> getRole() => _storage.read(key: _roleKey);

  Future<void> saveInstituteName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      await _storage.delete(key: _instituteNameKey);
    } else {
      await _storage.write(key: _instituteNameKey, value: trimmed);
    }
  }

  Future<String?> getInstituteName() => _storage.read(key: _instituteNameKey);

  Future<void> saveInstituteCode(String code) async {
    final trimmed = code.trim().toUpperCase();
    if (trimmed.isEmpty) {
      await _storage.delete(key: _instituteCodeKey);
    } else {
      await _storage.write(key: _instituteCodeKey, value: trimmed);
    }
  }

  Future<String?> getInstituteCode() => _storage.read(key: _instituteCodeKey);

  Future<void> saveLastStudentLoginId(String loginId) async {
    final trimmed = loginId.trim();
    if (trimmed.isEmpty) {
      await _storage.delete(key: _lastStudentLoginIdKey);
    } else {
      await _storage.write(key: _lastStudentLoginIdKey, value: trimmed);
    }
  }

  Future<String?> getLastStudentLoginId() => _storage.read(key: _lastStudentLoginIdKey);

  Future<void> clearSession() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _usernameKey);
    await _storage.delete(key: _roleKey);
  }
}
