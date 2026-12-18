import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'app_shell.dart';
import 'theme.dart';
import 'strings.dart';
import 'terms_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _scroll = ScrollController();

  bool _googleBusy = false;
  bool _navigated = false;

  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();

    // Google लॉगिन से लौटने पर (या किसी भी तरह साइन-इन होने पर) होम खोलना
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedIn && data.session != null) {
        _goHome();
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _msg(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _back() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      SystemNavigator.pop();
    }
  }

  void _goHome() {
    if (!mounted || _navigated) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const AppShell(),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(
            opacity: animation,
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 500),
      ),
    );
  }

  Future<void> _googleLogin() async {
    if (_googleBusy) return;
    setState(() => _googleBusy = true);
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'roommitra://login-callback/',
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
    } on AuthException catch (e) {
      if (mounted) {
        _msg(t('Google लॉगिन नहीं हो सका: ${e.message}',
            'Google login failed: ${e.message}'));
      }
    } catch (_) {
      if (mounted) {
        _msg(t('Google लॉगिन नहीं खुल सका। इंटरनेट जाँचकर फिर कोशिश करें।',
            'Could not open Google login. Check your internet and try again.'));
      }
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  Widget _langToggle() {
    return InkWell(
      onTap: AppLang.toggle,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primary, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.language,
              size: 18,
              color: AppColors.primary,
            ),
            const SizedBox(width: 6),
            Text(
              AppLang.isHindi ? 'English' : 'हिंदी',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _logoRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: _back,
            icon: Icon(
              Icons.arrow_back,
              color: AppColors.text,
            ),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.asset(
              'assets/logo.png',
              width: 46,
              height: 46,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Room',
                        style: TextStyle(color: AppColors.primaryDark),
                      ),
                      TextSpan(
                        text: 'Mitra',
                        style: TextStyle(color: Color(0xFF35A9D6)),
                      ),
                    ],
                  ),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  t('कमरा ढूँढना हुआ आसान।', 'Finding a room made easy.'),
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.text,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _langToggle(),
        ],
      ),
    );
  }

  Widget _hero(double width) {
    return SizedBox(
      height: 215,
      child: Stack(
        children: [
          Positioned(
            right: 0,
            top: 6,
            width: width * 0.55,
            child: Image.asset(
              'assets/login_art.png',
              fit: BoxFit.contain,
            ),
          ),
          Positioned(
            left: 20,
            top: 22,
            width: width * 0.5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('आपका स्वागत है', 'Welcome'),
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 46,
                  height: 3,
                  decoration: BoxDecoration(
                    color: const Color(0xFF35A9D6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  t(
                    'RoomMitra में लॉगिन करके अपने लिए सही कमरा खोजें।',
                    'Log in to RoomMitra and find the right room for you.',
                  ),
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.35,
                    color: AppColors.text,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _feature(IconData icon, String first, String second) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, size: 28, color: AppColors.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '$first\n$second',
              style: TextStyle(
                fontSize: 11,
                height: 1.25,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _featureDivider() {
    return Container(
      width: 1,
      height: 30,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: AppColors.border,
    );
  }

  Widget _features() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Row(
        children: [
          _feature(
            Icons.verified_user,
            t('सुरक्षित', 'Secure'),
            t('लॉगिन', 'login'),
          ),
          _featureDivider(),
          _feature(
            Icons.home,
            t('सही और', 'Genuine and'),
            t('विश्वसनीय लिस्टिंग', 'trusted listings'),
          ),
          _featureDivider(),
          _feature(
            Icons.bolt,
            t('तेज़ और', 'Quick and'),
            t('आसान प्रक्रिया', 'easy process'),
          ),
        ],
      ),
    );
  }

  Widget _googleButton() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: OutlinedButton(
          onPressed: _googleBusy ? null : _googleLogin,
          style: OutlinedButton.styleFrom(
            backgroundColor: AppColors.surface,
            side: BorderSide(
              color: AppColors.primary,
              width: 1.2,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: _googleBusy
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.primary,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'G',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF4285F4),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      t('Google से जारी रखें', 'Continue with Google'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _link(String hi, String en, int tab) {
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => TermsScreen(initialTab: tab)),
      ),
      child: Text(
        t(hi, en),
        style: TextStyle(
          fontSize: 12.5,
          color: AppColors.primary,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }

  Widget _terms() {
    final style = TextStyle(
      fontSize: 12.5,
      color: AppColors.muted,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            t(
              'लॉगिन करते समय आप हमारी ',
              'By logging in, you agree to our ',
            ),
            style: style,
          ),
          _link('नियम और शर्तें', 'Terms & Conditions', 0),
          Text(t(' और ', ' and '), style: style),
          _link('गोपनीयता नीति', 'Privacy Policy', 1),
          Text(t(' से सहमत होते हैं।', '.'), style: style),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;

    return ValueListenableBuilder<String>(
      valueListenable: AppLang.notifier,
      builder: (context, lang, _) {
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (AppTheme.isDark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
            statusBarColor: Colors.transparent,
          ),
          child: Scaffold(
            backgroundColor: AppColors.bg,
            body: SafeArea(
              child: SingleChildScrollView(
                controller: _scroll,
                child: Column(
                  children: [
                    _logoRow(),
                    _hero(width),
                    _features(),
                    _googleButton(),
                    _terms(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
