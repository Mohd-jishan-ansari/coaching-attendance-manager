import 'package:flutter/foundation.dart' show kIsWeb;

/// Single configuration file for the Backend REST API base URL.
///
/// - Android Emulator: uses http://10.0.2.2:5000 (10.0.2.2 maps to host localhost)
/// - Web (Chrome/Edge) / iOS Simulator / Desktop: uses http://localhost:5000
/// - Real Physical Phone (on same Wi-Fi): replace the non-web URL below with
///   your computer's LAN IP, e.g. http://192.168.1.105:5000
class ApiConfig {
  ApiConfig._();

  static const String _envBaseUrl = String.fromEnvironment('API_URL');

  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl;
    }
    if (kIsWeb) {
      // During `flutter run` dev server (e.g. port 8080), point to backend on port 5000.
      // When served directly by Express (port 5000) or via a tunnel, use same origin.
      if (Uri.base.port == 8080) {
        return '${Uri.base.scheme}://${Uri.base.host}:5000';
      }
      return Uri.base.origin;
    }
    return 'http://10.0.2.2:5000';
  }
  static const Duration connectTimeout = Duration(seconds: 12);
  static const Duration receiveTimeout = Duration(seconds: 15);
}
