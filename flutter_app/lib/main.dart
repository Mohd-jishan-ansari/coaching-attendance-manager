import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/app_theme.dart';
import 'providers/attendance_provider.dart';
import 'providers/attendance_requests_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/dashboard_provider.dart';
import 'providers/fees_provider.dart';
import 'providers/holidays_provider.dart';
import 'providers/reports_provider.dart';
import 'providers/students_provider.dart';
import 'screens/firebase_setup_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/student_home_screen.dart';
import 'services/ad_service.dart';
import 'services/api_service.dart';
import 'services/firebase_api_service.dart';
import 'services/firebase_bootstrap.dart';
import 'services/local_api_service.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final firebaseResult = await FirebaseBootstrap.initialize();
  await AdService.initialize();
  final storageService = StorageService();

  runApp(
    CoachingBootstrapApp(
      firebaseResult: firebaseResult,
      storageService: storageService,
    ),
  );
}

class CoachingBootstrapApp extends StatefulWidget {
  final FirebaseBootstrapResult firebaseResult;
  final StorageService storageService;

  const CoachingBootstrapApp({
    super.key,
    required this.firebaseResult,
    required this.storageService,
  });

  @override
  State<CoachingBootstrapApp> createState() => _CoachingBootstrapAppState();
}

class _CoachingBootstrapAppState extends State<CoachingBootstrapApp> {
  bool _useOfflineFallback = false;
  late ApiService _apiService;

  @override
  void initState() {
    super.initState();
    _apiService = _createApiService(useOffline: false);
  }

  ApiService _createApiService({required bool useOffline}) {
    if (!useOffline && widget.firebaseResult.ready) {
      return FirebaseApiService(widget.storageService);
    }
    return kIsWeb
        ? ApiService(widget.storageService)
        : LocalApiService(widget.storageService);
  }

  void _continueOffline() {
    setState(() {
      _useOfflineFallback = true;
      _apiService = _createApiService(useOffline: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final needsFirebaseSetup = !widget.firebaseResult.ready && !_useOfflineFallback;

    if (needsFirebaseSetup) {
      return MaterialApp(
        title: 'Coaching Attendance Manager',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: FirebaseSetupScreen(
          error: widget.firebaseResult.error,
          onContinueOffline: _continueOffline,
        ),
      );
    }

    return MultiProvider(
      key: ValueKey(_useOfflineFallback ? 'offline' : 'cloud'),
      providers: [
        ChangeNotifierProvider(
          create: (_) => AuthProvider(_apiService, widget.storageService)..checkAuth(),
        ),
        ChangeNotifierProvider(create: (_) => DashboardProvider(_apiService)),
        ChangeNotifierProvider(create: (_) => StudentsProvider(_apiService)),
        ChangeNotifierProvider(create: (_) => AttendanceProvider(_apiService)),
        ChangeNotifierProvider(create: (_) => AttendanceRequestsProvider(_apiService)),
        ChangeNotifierProvider(create: (_) => FeesProvider(_apiService)),
        ChangeNotifierProvider(create: (_) => HolidaysProvider(_apiService)),
        ChangeNotifierProvider(create: (_) => ReportsProvider(_apiService)),
      ],
      child: CoachingManagerApp(apiService: _apiService),
    );
  }
}

class CoachingManagerApp extends StatefulWidget {
  final ApiService apiService;

  const CoachingManagerApp({super.key, required this.apiService});

  @override
  State<CoachingManagerApp> createState() => _CoachingManagerAppState();
}

class _CoachingManagerAppState extends State<CoachingManagerApp> {
  bool _showSplash = true;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    Widget homeScreen;
    if (_showSplash) {
      homeScreen = SplashScreen(
        onFinished: () {
          if (mounted) {
            setState(() => _showSplash = false);
          }
        },
      );
    } else if (auth.isCheckingSession && !auth.isAuthenticated) {
      homeScreen = const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    } else if (auth.isStudent) {
      homeScreen = StudentHomeScreen(api: widget.apiService);
    } else if (auth.isAuthenticated) {
      homeScreen = const MainShellScreen();
    } else {
      homeScreen = const LoginScreen();
    }

    return MaterialApp(
      title: 'Coaching Attendance Manager',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: auth.themeMode,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: homeScreen,
      ),
    );
  }
}
