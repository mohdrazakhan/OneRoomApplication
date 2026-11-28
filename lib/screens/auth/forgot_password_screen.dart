import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../utils/validators.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static const Color _bgTop = Color(0xFFF3F5FD);
  static const Color _bgBottom = Color(0xFFE9EDFA);
  static const Color _claySurface = Color(0xFFF8FAFF);
  static const Color _clayInner = Color(0xFFF0F3FB);
  static const Color _accent = Color(0xFF6C63FF);
  static const Color _accentDark = Color(0xFF5A4FF3);
  static const Color _textPrimary = Color(0xFF1A1F36);
  static const Color _textSecondary = Color(0xFF5E667A);
  static const Color _shadowDark = Color(0xFFD0D8EC);

  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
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

  String _friendlyResetError(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'user-not-found':
          return 'No account found with this email address.';
        case 'invalid-email':
          return 'Please enter a valid email address.';
        case 'too-many-requests':
          return 'Too many requests. Please wait a few minutes and try again.';
        case 'network-request-failed':
          return 'No internet connection. Please check your network and try again.';
        default:
          return 'Could not send reset link. Please try again.';
      }
    }
    return 'Could not send reset link. Please try again.';
  }

  Future<void> _reset() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: _emailCtrl.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password reset email sent! Check your inbox.'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_friendlyResetError(e)),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
            const _ForgotClayDecorations(),
            SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: IconButton(
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: _textPrimary,
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 82,
                              height: 82,
                              decoration: _clayDecoration(
                                radius: 26,
                                subtle: true,
                              ),
                              child: const Icon(
                                Icons.lock_reset_rounded,
                                size: 40,
                                color: _accent,
                              ),
                            ),
                            const SizedBox(height: 20),
                            const Text(
                              'Forgot Password?',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 27,
                                color: _textPrimary,
                                letterSpacing: -0.3,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Enter your email to receive a password reset link',
                              style: TextStyle(
                                color: _textSecondary,
                                fontSize: 14.5,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 26),
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: _clayDecoration(radius: 28),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(
                                        left: 4,
                                        bottom: 6,
                                      ),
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
                                      decoration: InputDecoration(
                                        hintText: 'Enter your email',
                                        filled: true,
                                        fillColor: _clayInner,
                                        prefixIcon: Padding(
                                          padding: const EdgeInsets.only(
                                            left: 8,
                                            right: 8,
                                          ),
                                          child: Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              color: _claySurface,
                                              borderRadius:
                                                  BorderRadius.circular(11),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: _shadowDark.withValues(
                                                    alpha: 0.45,
                                                  ),
                                                  offset: const Offset(2, 2),
                                                  blurRadius: 5,
                                                ),
                                              ],
                                            ),
                                            child: const Icon(
                                              Icons.email_rounded,
                                              color: _accent,
                                              size: 18,
                                            ),
                                          ),
                                        ),
                                        prefixIconConstraints:
                                            const BoxConstraints(
                                              minWidth: 50,
                                              minHeight: 38,
                                            ),
                                        hintStyle: const TextStyle(
                                          color: _textSecondary,
                                          fontSize: 13.5,
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 14,
                                            ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                          borderSide: BorderSide(
                                            color: Colors.white.withValues(
                                              alpha: 0.95,
                                            ),
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                          borderSide: BorderSide(
                                            color: Colors.white.withValues(
                                              alpha: 0.95,
                                            ),
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                          borderSide: const BorderSide(
                                            color: _accent,
                                            width: 1.5,
                                          ),
                                        ),
                                      ),
                                      validator: validateEmail,
                                    ),
                                    const SizedBox(height: 22),
                                    Container(
                                      width: double.infinity,
                                      height: 50,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Color(0xFF8378FF),
                                            Color(0xFF5A4FF3),
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(25),
                                        boxShadow: [
                                          BoxShadow(
                                            color: _accent.withValues(
                                              alpha: 0.35,
                                            ),
                                            offset: const Offset(0, 8),
                                            blurRadius: 18,
                                          ),
                                        ],
                                      ),
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          onTap: _loading ? null : _reset,
                                          borderRadius: BorderRadius.circular(
                                            25,
                                          ),
                                          child: Center(
                                            child: _loading
                                                ? const SizedBox(
                                                    width: 20,
                                                    height: 20,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color: Colors.white,
                                                        ),
                                                  )
                                                : const Text(
                                                    'Send Reset Link',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 15.5,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              style: TextButton.styleFrom(
                                foregroundColor: _accentDark,
                              ),
                              child: const Text(
                                'Back to Login',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ForgotClayDecorations extends StatelessWidget {
  const _ForgotClayDecorations();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            top: 90,
            left: 18,
            child: _orb(30, const [Color(0xFFCFE6FF), Color(0xFFB39DFF)]),
          ),
          Positioned(
            top: 85,
            right: 26,
            child: Icon(
              Icons.star_rounded,
              size: 26,
              color: const Color(0xFFA7D8F8).withValues(alpha: 0.75),
            ),
          ),
          Positioned(
            bottom: 85,
            left: -8,
            child: _orb(34, const [Color(0xFFFCD2DB), Color(0xFFEB9CAE)]),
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
            color: colors.last.withValues(alpha: 0.28),
            offset: const Offset(2, 4),
            blurRadius: 8,
          ),
        ],
      ),
    );
  }
}
