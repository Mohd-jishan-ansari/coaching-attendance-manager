import 'package:firebase_core/firebase_core.dart';

class FirebaseBootstrapResult {
  final bool ready;
  final String? error;

  const FirebaseBootstrapResult({required this.ready, this.error});
}

class FirebaseBootstrap {
  static Future<FirebaseBootstrapResult> initialize() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        return const FirebaseBootstrapResult(ready: true);
      }
      await Firebase.initializeApp();
      return const FirebaseBootstrapResult(ready: true);
    } catch (e) {
      return FirebaseBootstrapResult(
        ready: false,
        error: e.toString(),
      );
    }
  }
}
