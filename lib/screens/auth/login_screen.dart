import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:shared_preferences/shared_preferences.dart';
import '../../providers/auth_provider.dart';
import '../../utils/validators.dart';
import '../../constants.dart';
import '../../app.dart';
import 'signup_screen.dart';
import 'forgot_password_screen.dart';
import 'phone_signin_screen.dart';

class LoginScreen extends StatefulWidget {
  static const String onboardingSeenKey = 'login_onboarding_seen_v1';
  static bool sessionOnboardingSeen = false;

  static Future<void> markOnboardingSeen() async {
    sessionOnboardingSeen = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(onboardingSeenKey, true);
    } catch (_) {}
  }

  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  // Soft pastel claymorphism palette matching reference screens
  static const Color _bgTop = Color(0xFFF3F5FD);
  static const Color _bgBottom = Color(0xFFE9EDFA);
  static const Color _claySurface = Color(0xFFF8FAFF);
  static const Color _clayInner = Color(0xFFF0F3FB);
  static const Color _accent = Color(0xFF6C63FF);
  static const Color _accentDark = Color(0xFF5A4FF3);
  static const Color _accentLight = Color(0xFF8378FF);
  static const Color _accentSoft = Color(0xFFECE9FF);
  static const Color _textPrimary = Color(0xFF1A1F36);
  static const Color _textSecondary = Color(0xFF5E667A);
  static const Color _shadowDark = Color(0xFFD0D8EC);

  late final PageController _pageController;
  int _currentPage = LoginScreen.sessionOnboardingSeen ? 3 : 0;
  late final AnimationController _pulseController;

  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _loading = false;
  String? _loginError;

  static const List<_OnboardingSlideData> _slides = [
    _OnboardingSlideData(
      badge: 'SMART LIVING',
      isNew: false,
      icon: Icons.meeting_room_rounded,
      title: 'Rooms, Splits & Wallet',
      subtitle:
          'Everything you need to manage shared rooms and personal finances without the stress.',
      features: [
        _SlideFeature(
          icon: Icons.qr_code_rounded,
          title: 'Rooms & Smart Invites',
          description:
              'Create rooms, invite via QR or smart links, and export PDF/Excel summaries.',
        ),
        _SlideFeature(
          icon: Icons.receipt_long_rounded,
          title: 'Equal, Exact & % Splits',
          description:
              'Attach receipts, view analytics, audit logs, and settle balances in one tap.',
        ),
        _SlideFeature(
          icon: Icons.account_balance_wallet_rounded,
          title: 'Personal Wallet & Udhaar',
          description:
              'Track private expenses, fixed bills, udhar, and sync your room share automatically.',
        ),
      ],
    ),
    _OnboardingSlideData(
      badge: 'STAY IN SYNC',
      isNew: false,
      icon: Icons.check_circle_outline_rounded,
      title: 'Chores, Calendar & Chat',
      subtitle:
          'Keep daily responsibilities fair and communicate with your roommates in real time.',
      features: [
        _SlideFeature(
          icon: Icons.autorenew_rounded,
          title: 'Auto-Rotating Tasks',
          description:
              'Schedule daily, weekly, biweekly, or custom chores with automatic turn rotation.',
        ),
        _SlideFeature(
          icon: Icons.calendar_month_rounded,
          title: 'My Tasks & Calendar',
          description:
              'See what is assigned to you, swap turns anytime, and never miss a deadline.',
        ),
        _SlideFeature(
          icon: Icons.chat_bubble_rounded,
          title: 'Rich Room Chat',
          description:
              'Send media, voice notes, polls, payment reminders, and linked expenses or tasks.',
        ),
      ],
    ),
    _OnboardingSlideData(
      badge: 'NEW • ONE COMMUNITY',
      isNew: true,
      icon: Icons.groups_rounded,
      title: 'Meet One Community',
      subtitle:
          'Connect beyond your room—chat in the Lounge, trade on the Flea Market, and make friends.',
      features: [
        _SlideFeature(
          icon: Icons.forum_rounded,
          title: 'Community Lounge',
          description:
              'Join public roommate conversations with a custom alias, avatar & screenshot protection.',
        ),
        _SlideFeature(
          icon: Icons.storefront_rounded,
          title: 'Flea Market',
          description:
              'Buy, sell, or share furniture, appliances, kitchenware, electronics & bedding.',
        ),
        _SlideFeature(
          icon: Icons.people_alt_rounded,
          title: 'Friends & Direct Chat',
          description:
              'Send friend requests and chat 1-on-1 privately with instant notifications.',
        ),
      ],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _currentPage);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    if (!LoginScreen.sessionOnboardingSeen) {
      _restoreOnboardingState();
    }
  }

  Future<void> _restoreOnboardingState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(LoginScreen.onboardingSeenKey) == true && mounted) {
        LoginScreen.sessionOnboardingSeen = true;
        setState(() => _currentPage = 3);
        if (_pageController.hasClients) {
          _pageController.jumpToPage(3);
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _pageController.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  BoxDecoration _clayDecoration({
    Color color = _claySurface,
    double radius = 28,
    bool subtle = false,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.92),
        width: 1.5,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.white.withValues(alpha: subtle ? 0.85 : 0.95),
          offset: Offset(subtle ? -4 : -6, subtle ? -4 : -6),
          blurRadius: subtle ? 10 : 16,
        ),
        BoxShadow(
          color: _shadowDark.withValues(alpha: subtle ? 0.48 : 0.68),
          offset: Offset(subtle ? 4 : 6, subtle ? 4 : 6),
          blurRadius: subtle ? 12 : 18,
        ),
      ],
    );
  }

  void _goToPage(int page) {
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _loginError = null;
    });
    try {
      await Provider.of<AuthProvider>(
        context,
        listen: false,
      ).signIn(email: _emailCtrl.text.trim(), password: _passCtrl.text.trim());
      if (mounted &&
          firebase_auth.FirebaseAuth.instance.currentUser != null) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AuthWrapper()),
          (route) => false,
        );
      }
    } on firebase_auth.FirebaseAuthException catch (e) {
      final msg = _firebaseAuthErrorMessage(e);
      if (mounted) setState(() => _loginError = msg);
      _showMessage(msg);
    } catch (e) {
      const msg = 'Sign-in failed. Please check your details and try again.';
      if (mounted) setState(() => _loginError = msg);
      _showMessage(msg);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleGoogleSignIn() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _loading = true);
    try {
      await Provider.of<AuthProvider>(
        context,
        listen: false,
      ).signInWithGoogle();
      final user = firebase_auth.FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Google sign-in cancelled')),
          );
        }
      } else {
        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const AuthWrapper()),
            (route) => false,
          );
        }
      }
    } on firebase_auth.FirebaseAuthException catch (e) {
      _showMessage(_firebaseAuthErrorMessage(e));
    } catch (e) {
      final errorMsg = e.toString();
      if (errorMsg.contains('ApiException: 7') ||
          errorMsg.contains('NeedPermission')) {
        _showMessage(
          'Google Play Services error. Please:\n'
          '1. Ensure you\'re on a physical device with Google Play Services installed\n'
          '2. Or: On emulator, update Google Play Services and ensure network connectivity\n'
          '3. Try: Sign out from Google account and sign back in',
        );
      } else if (errorMsg.contains('ApiException: 10')) {
        _showMessage(
          'Google Sign-In requires a physical device or Google Play Services. '
          'Please use Email/Password login or Phone authentication for testing on emulator.',
        );
      } else if (errorMsg.contains('network_error')) {
        _showMessage(
          'Network error connecting to Google. Please check your internet connection and try again.',
        );
      } else {
        _showMessage('Error: $errorMsg');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handlePhoneSignIn() async {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PhoneSignInScreen()),
    );
  }

  Future<void> _handleAppleSignIn() async {
    setState(() => _loading = true);
    try {
      await Provider.of<AuthProvider>(context, listen: false).signInWithApple();
    } on firebase_auth.FirebaseAuthException catch (e) {
      _showMessage(_firebaseAuthErrorMessage(e));
    } catch (e) {
      if (e.toString().contains('SignInWithAppleAuthorizationError')) {
        return;
      }
      _showMessage(e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_bgTop, _bgBottom],
          ),
        ),
        child: Stack(
          children: [
            // Soft floating clay decorative orbs & stars with subtle swipe parallax
            AnimatedBuilder(
              animation: _pageController,
              builder: (context, _) {
                final page = _pageController.hasClients
                    ? (_pageController.page ?? _currentPage.toDouble())
                    : _currentPage.toDouble();
                return _ClayAmbientDecorations(pageOffset: page);
              },
            ),
            SafeArea(
              child: Column(
                children: [
                  _buildTopBar(),
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: 4,
                      onPageChanged: (index) {
                        setState(() => _currentPage = index);
                        if (index == 3) {
                          LoginScreen.markOnboardingSeen();
                        }
                      },
                      itemBuilder: (context, index) {
                        return AnimatedBuilder(
                          animation: _pageController,
                          builder: (context, _) {
                            final page = _pageController.hasClients
                                ? (_pageController.page ??
                                      _currentPage.toDouble())
                                : _currentPage.toDouble();
                            final delta = (index - page).clamp(-1.0, 1.0);
                            if (index < 3) {
                              return _buildOnboardingSlide(
                                _slides[index],
                                delta: delta,
                              );
                            }
                            return _buildLoginPage(context, delta: delta);
                          },
                        );
                      },
                    ),
                  ),
                  if (_currentPage < 3) _buildBottomOnboardingNav(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
      child: Row(
        children: [
          if (_currentPage == 3)
            TextButton.icon(
              onPressed: () => _goToPage(0),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text(
                'Features',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              style: TextButton.styleFrom(
                foregroundColor: _accent,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              ),
            )
          else
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/Images/logo.png',
                    height: 30,
                    width: 30,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  AppStrings.appName,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16.5,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
          const Spacer(),
          if (_currentPage < 3)
            GestureDetector(
              onTap: () => _goToPage(3),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.8),
                    width: 1.2,
                  ),
                ),
                child: const Text(
                  'Skip',
                  style: TextStyle(
                    color: _accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOnboardingSlide(
    _OnboardingSlideData slide, {
    double delta = 0.0,
  }) {
    final absDelta = delta.abs().clamp(0.0, 1.0);
    final heroScale = 1.0 - (absDelta * 0.07);
    final opacity = (1.0 - (absDelta * 0.55)).clamp(0.0, 1.0);

    return Opacity(
      opacity: opacity,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
        child: Column(
          children: [
            // Top Hero Clay Card with scale + icon parallax
            Transform.scale(
              scale: heroScale,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 24,
                ),
                decoration: _clayDecoration(radius: 28),
                child: Column(
                  children: [
                    Transform.translate(
                      offset: Offset(delta * 18, 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: slide.isNew ? _accent : _accentSoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          slide.badge,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: slide.isNew ? Colors.white : _accent,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    // Puffed 3D clay icon square with parallax + gentle float
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) {
                        final t = Curves.easeInOut.transform(
                          _pulseController.value,
                        );
                        return Transform.translate(
                          offset: Offset(delta * 34, -4.0 * t),
                          child: child,
                        );
                      },
                      child: Transform.scale(
                        scale: 1.0 - (absDelta * 0.14),
                        child: Container(
                          width: 78,
                          height: 78,
                          decoration: _clayDecoration(
                            color: _claySurface,
                            radius: 24,
                            subtle: true,
                          ),
                          child: Center(
                            child: ShaderMask(
                              shaderCallback: (bounds) => const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [_accentLight, _accentDark],
                              ).createShader(bounds),
                              child: Icon(
                                slide.icon,
                                size: 38,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Transform.translate(
                      offset: Offset(delta * 22, 0),
                      child: Text(
                        slide.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22.5,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Transform.translate(
                      offset: Offset(delta * 14, 0),
                      child: Text(
                        slide.subtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: _textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Feature List Clay Card with staggered row parallax
            Container(
              padding: const EdgeInsets.all(14),
              decoration: _clayDecoration(radius: 28),
              child: Column(
                children: slide.features.asMap().entries.map((entry) {
                  final rowIdx = entry.key;
                  final item = entry.value;
                  final isLast = rowIdx == slide.features.length - 1;
                  final rowParallax = delta * (24 + rowIdx * 20);
                  return Padding(
                    padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                    child: Transform.translate(
                      offset: Offset(rowParallax, 0),
                      child: Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [Color(0xFFF3EBFB), Color(0xFFE5F1FF)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.95),
                            width: 1.4,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: _shadowDark.withValues(alpha: 0.32),
                              offset: const Offset(0, 4),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: _clayDecoration(
                                color: _claySurface,
                                radius: 14,
                                subtle: true,
                              ),
                              child: Center(
                                child: ShaderMask(
                                  shaderCallback: (bounds) =>
                                      const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [Color(0xFFE07BD6), _accent],
                                      ).createShader(bounds),
                                  child: Icon(
                                    item.icon,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: _textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.description,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: _textSecondary,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomOnboardingNav() {
    final isLastSlide = _currentPage == 2;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              final t = Curves.easeInOut.transform(_pulseController.value);
              return Opacity(
                opacity: 0.35 + (0.65 * t),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.translate(
                      offset: Offset(-4.0 * t, 0),
                      child: const Icon(
                        Icons.keyboard_double_arrow_left_rounded,
                        size: 16,
                        color: _accent,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isLastSlide
                          ? 'Swipe or tap Get Started to Login'
                          : 'Swipe or tap Next to continue',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Row(
                children: List.generate(4, (index) {
                  final active = _currentPage == index;
                  return GestureDetector(
                    onTap: () => _goToPage(index),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.only(right: 7),
                      height: 8,
                      width: active ? 24 : 8,
                      decoration: BoxDecoration(
                        color: active ? _accent : _shadowDark,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  );
                }),
              ),
              const Spacer(),
              _ClayGradientPillButton(
                label: isLastSlide ? 'Get Started' : 'Next',
                icon: Icons.arrow_forward_rounded,
                pulseAnimation: _pulseController,
                onTap: () => _goToPage(_currentPage + 1),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLoginPage(BuildContext context, {double delta = 0.0}) {
    final absDelta = delta.abs().clamp(0.0, 1.0);
    final opacity = (1.0 - (absDelta * 0.55)).clamp(0.0, 1.0);
    final cardScale = 1.0 - (absDelta * 0.06);

    return Opacity(
      opacity: opacity,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            // One Room logo without white background container
            Transform.translate(
              offset: Offset(delta * 26, 0),
              child: Transform.scale(
                scale: 1.0 - (absDelta * 0.12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.asset(
                    'assets/Images/logo.png',
                    height: 88,
                    width: 88,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
              Transform.translate(
                offset: Offset(delta * 18, 0),
                child: const Text(
                  'One Room',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 27,
                    color: _textPrimary,
                    letterSpacing: -0.3,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 4),
              Transform.translate(
                offset: Offset(delta * 12, 0),
                child: const Text(
                  'Sign in to continue',
                  style: TextStyle(color: _textSecondary, fontSize: 14.5),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 22),
              // Clay Login Card with scale + parallax
              Transform.scale(
                scale: cardScale,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: _clayDecoration(radius: 28),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_loginError != null) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.redAccent.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              _loginError!,
                              style: const TextStyle(
                                color: Colors.redAccent,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        const Padding(
                          padding: EdgeInsets.only(left: 4, bottom: 6),
                          child: Text(
                            'Email',
                            style: TextStyle(
                              color: _accent,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        TextFormField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          style: const TextStyle(
                            color: _textPrimary,
                            fontSize: 14,
                          ),
                          decoration: _clayInputDecoration(
                            hint: 'Enter your email',
                            prefixIcon: Icons.email_rounded,
                          ),
                          validator: validateEmail,
                        ),
                        const SizedBox(height: 14),
                        const Padding(
                          padding: EdgeInsets.only(left: 4, bottom: 6),
                          child: Text(
                            'Password',
                            style: TextStyle(
                              color: _accent,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        TextFormField(
                          controller: _passCtrl,
                          obscureText: _obscurePassword,
                          style: const TextStyle(
                            color: _textPrimary,
                            fontSize: 14,
                          ),
                          decoration: _clayInputDecoration(
                            hint: 'Enter your password',
                            prefixIcon: Icons.lock_rounded,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: _textSecondary,
                                size: 20,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                          ),
                          validator: validatePassword,
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ForgotPasswordScreen(),
                                ),
                              );
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: _accent,
                            ),
                            child: const Text(
                              'Forgot password?',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        _ClayGradientPillButton(
                          label: 'Login',
                          isFullWidth: true,
                          isLoading: _loading,
                          onTap: _loading ? null : _handleLogin,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Divider(
                      color: _shadowDark.withValues(alpha: 0.85),
                      thickness: 1,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: Text(
                      'OR',
                      style: TextStyle(
                        color: _textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Divider(
                      color: _shadowDark.withValues(alpha: 0.85),
                      thickness: 1,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // Google & Phone side-by-side in a single compact row
              Transform.translate(
                offset: Offset(delta * 24, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: _SocialLoginButton(
                        icon: Image.asset(
                          'assets/Images/google_logo.png',
                          height: 19,
                        ),
                        label: 'Google',
                        onTap: _handleGoogleSignIn,
                        background: const Color(0xFFF3F8FF),
                        foreground: _textPrimary,
                        borderColor: Colors.white,
                        shadowColor: _shadowDark,
                        compact: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SocialLoginButton(
                        icon: const Icon(Icons.phone_android_rounded, size: 19),
                        label: 'Phone',
                        onTap: _handlePhoneSignIn,
                        background: const Color(0xFFEBE7FF),
                        foreground: _accentDark,
                        borderColor: Colors.white,
                        shadowColor: _shadowDark,
                        compact: true,
                      ),
                    ),
                  ],
                ),
              ),
              if (Theme.of(context).platform == TargetPlatform.iOS) ...[
                const SizedBox(height: 12),
                Transform.translate(
                  offset: Offset(delta * 32, 0),
                  child: _SocialLoginButton(
                    icon: const Icon(Icons.apple, size: 22),
                    label: 'Continue with Apple',
                    onTap: _handleAppleSignIn,
                    background: _textPrimary,
                    foreground: Colors.white,
                    borderColor: _textPrimary,
                    shadowColor: _shadowDark,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Don’t have an account?',
                    style: TextStyle(color: _textSecondary),
                  ),
                  TextButton(
                    onPressed: () async {
                      final createdEmail = await Navigator.push<String?>(
                        context,
                        MaterialPageRoute(builder: (_) => const SignupScreen()),
                      );
                      if (createdEmail != null &&
                          createdEmail.isNotEmpty &&
                          context.mounted) {
                        _emailCtrl.text = createdEmail;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Your account is created successfully! Please sign in with your credentials.',
                            ),
                            backgroundColor: Colors.green,
                            duration: Duration(seconds: 4),
                          ),
                        );
                      }
                    },
                    style: TextButton.styleFrom(foregroundColor: _accentDark),
                    child: const Text(
                      'Sign up',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
  }

  InputDecoration _clayInputDecoration({
    required String hint,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: _clayInner,
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 8, right: 8),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _claySurface,
            borderRadius: BorderRadius.circular(11),
            boxShadow: [
              BoxShadow(
                color: _shadowDark.withValues(alpha: 0.45),
                offset: const Offset(2, 2),
                blurRadius: 5,
              ),
            ],
          ),
          child: Icon(prefixIcon, color: _accent, size: 18),
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 50, minHeight: 38),
      suffixIcon: suffixIcon,
      hintStyle: const TextStyle(color: _textSecondary, fontSize: 13.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.95)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.95)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: _accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.3),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
    );
  }
}

class _ClayGradientPillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool isFullWidth;
  final bool isLoading;
  final Animation<double>? pulseAnimation;

  const _ClayGradientPillButton({
    required this.label,
    this.icon,
    required this.onTap,
    this.isFullWidth = false,
    this.isLoading = false,
    this.pulseAnimation,
  });

  @override
  Widget build(BuildContext context) {
    Widget buildButton(double pulse) {
      return Transform.scale(
        scale: 1.0 + (0.03 * pulse),
        child: Container(
          width: isFullWidth ? double.infinity : null,
          height: 50,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF8378FF), Color(0xFF5A4FF3)],
            ),
            borderRadius: BorderRadius.circular(25),
            boxShadow: [
              BoxShadow(
                color: const Color(
                  0xFF6C63FF,
                ).withValues(alpha: 0.30 + (0.28 * pulse)),
                offset: const Offset(0, 8),
                blurRadius: 16 + (8 * pulse),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(25),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Center(
                  child: isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            if (icon != null) ...[
                              const SizedBox(width: 8),
                              Transform.translate(
                                offset: Offset(4.0 * pulse, 0),
                                child: Icon(
                                  icon,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ],
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (pulseAnimation == null) {
      return buildButton(0.0);
    }

    return AnimatedBuilder(
      animation: pulseAnimation!,
      builder: (context, _) =>
          buildButton(Curves.easeInOut.transform(pulseAnimation!.value)),
    );
  }
}

class _ClayAmbientDecorations extends StatelessWidget {
  final double pageOffset;

  const _ClayAmbientDecorations({this.pageOffset = 0.0});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            top: 90,
            left: 16 - (pageOffset * 10),
            child: _orb(34, const [Color(0xFFCFE6FF), Color(0xFFB39DFF)]),
          ),
          Positioned(
            top: 150,
            left: 12 - (pageOffset * 6),
            child: _orb(22, const [Color(0xFFFEDAF4), Color(0xFFD5B7FF)]),
          ),
          Positioned(
            top: 80,
            right: 22 + (pageOffset * 8),
            child: Icon(
              Icons.star_rounded,
              size: 28,
              color: const Color(0xFFA7D8F8).withValues(alpha: 0.75),
            ),
          ),
          Positioned(
            top: 130,
            right: 14 + (pageOffset * 5),
            child: Icon(
              Icons.star_rounded,
              size: 24,
              color: const Color(0xFFF6A6B2).withValues(alpha: 0.7),
            ),
          ),
          Positioned(
            top: 175,
            right: -8 + (pageOffset * 7),
            child: _orb(34, const [Color(0xFFFFE5B8), Color(0xFFF2BE7E)]),
          ),
          Positioned(
            bottom: 95,
            left: -10 - (pageOffset * 8),
            child: _orb(38, const [Color(0xFFFCD2DB), Color(0xFFEB9CAE)]),
          ),
          Positioned(
            bottom: 85,
            left: 64 - (pageOffset * 12),
            child: _orb(18, const [Color(0xFFD3C9FF), Color(0xFF9F90FF)]),
          ),
        ],
      ),
    );
  }

  static Widget _orb(double size, List<Color> colors) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.35),
          colors: colors,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.last.withValues(alpha: 0.3),
            offset: const Offset(2, 4),
            blurRadius: 8,
          ),
        ],
      ),
    );
  }
}

class _OnboardingSlideData {
  final String badge;
  final bool isNew;
  final IconData icon;
  final String title;
  final String subtitle;
  final List<_SlideFeature> features;

  const _OnboardingSlideData({
    required this.badge,
    required this.isNew,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.features,
  });
}

class _SlideFeature {
  final IconData icon;
  final String title;
  final String description;

  const _SlideFeature({
    required this.icon,
    required this.title,
    required this.description,
  });
}

class _SocialLoginButton extends StatelessWidget {
  final Widget icon;
  final String label;
  final VoidCallback onTap;
  final Color background;
  final Color foreground;
  final Color borderColor;
  final Color shadowColor;
  final bool compact;

  const _SocialLoginButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.background,
    required this.foreground,
    required this.borderColor,
    required this.shadowColor,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final radius = compact ? 18.0 : 24.0;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.85),
            offset: const Offset(-3, -3),
            blurRadius: 8,
          ),
          BoxShadow(
            color: shadowColor.withValues(alpha: 0.55),
            offset: const Offset(3, 5),
            blurRadius: 12,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: compact ? 12 : 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                icon,
                SizedBox(width: compact ? 8 : 10),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: compact ? 14 : 15,
                    color: foreground,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _firebaseAuthErrorMessage(firebase_auth.FirebaseAuthException e) {
  switch (e.code) {
    case 'invalid-email':
      return 'Please enter a valid email address.';
    case 'user-disabled':
      return 'This account has been disabled.';
    case 'user-not-found':
      return 'No account found with this email.';
    case 'wrong-password':
    case 'invalid-credential':
      return 'Incorrect email or password. Please try again.';
    case 'too-many-requests':
      return 'Too many failed attempts. Please wait a few minutes and try again.';
    case 'account-exists-with-different-credential':
      return 'An account already exists with this email using a different sign-in method.';
    case 'network-request-failed':
      return 'No internet connection. Please check your network and try again.';
    default:
      return 'Sign-in failed. Please check your details and try again.';
  }
}
