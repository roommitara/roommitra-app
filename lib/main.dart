import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'ai_guide/ai_guide_ui.dart';
import 'ai_guide/screen_tracker.dart';
import 'app_shell.dart';
import 'data.dart';
import 'login_screen.dart';
import 'onboarding_screen.dart';
import 'otp_service.dart';
import 'push_service.dart' show rootNavigatorKey;
import 'strings.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLang.load();
  await appState.loadPrefs();

  String? startupError;
  try {
    await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  } catch (e, st) {
    startupError = '$e\n\n$st';
  }

  if (startupError != null) {
    runApp(ErrorApp(message: startupError));
    return;
  }

  runApp(const RoomMitraApp());
}

class ErrorApp extends StatelessWidget {
  final String message;
  const ErrorApp({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'स्टार्टअप एरर - इसका स्क्रीनशॉट भेजें',
                    style: TextStyle(
                      color: Colors.red,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    message,
                    style: const TextStyle(color: Colors.black, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RoomMitraApp extends StatefulWidget {
  const RoomMitraApp({super.key});

  @override
  State<RoomMitraApp> createState() => _RoomMitraAppState();
}

class _RoomMitraAppState extends State<RoomMitraApp> {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RoomMitra',
      navigatorKey: rootNavigatorKey,
      navigatorObservers: [AiScreenTracker.instance],
      // हर स्क्रीन के ऊपर तैरता "Mitra AI" बटन (लॉगिन के बाद ही दिखता है)
      builder: (context, child) => Stack(
        fit: StackFit.expand,
        children: [
          if (child != null) child,
          const AiGuideOverlay(),
        ],
      ),
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    _showSplash();
  }

  /// सिर्फ हरी स्प्लैश स्क्रीन (कोई वीडियो नहीं): थोड़ी देर दिखाकर आगे बढ़ो
  Future<void> _showSplash() async {
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    _goNext();
  }

  void _goNext() {
    if (_gone || !mounted) return;
    _gone = true;

    // पहले से लॉगिन है तो सीधे ऐप खोलो
    bool loggedIn = false;
    try {
      loggedIn = Supabase.instance.client.auth.currentSession != null;
    } catch (_) {
      loggedIn = false;
    }
    if (loggedIn) {
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => const AppShell(),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
          transitionDuration: const Duration(milliseconds: 500),
        ),
      );
      return;
    }

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (ctx, __, ___) => OnboardingScreen(
          onFinish: () {
            Navigator.of(ctx).pushReplacement(
              PageRouteBuilder(
                pageBuilder: (_, __, ___) => LoginScreen(),
                transitionsBuilder: (_, animation, __, child) =>
                    FadeTransition(opacity: animation, child: child),
                transitionDuration: const Duration(milliseconds: 400),
              ),
            );
          },
        ),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SizedBox.expand(
        child: Image.asset('assets/splash.png', fit: BoxFit.cover),
      ),
    );
  }
}
