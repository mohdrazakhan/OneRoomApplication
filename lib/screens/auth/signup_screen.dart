import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../utils/validators.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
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
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _obscureConfirm = true;
  bool _loading = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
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

  String? _validateSignupEmail(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required';
    final email = value.trim();
    final emailReg = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    if (!emailReg.hasMatch(email)) {
      return 'Enter a valid email address (e.g. name@example.com)';
    }
    return null;
  }

  String? _validateStrongPassword(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    if (value.length < 6) {
      return 'Password must be at least 6 characters';
    }
    if (!RegExp(r'[A-Z]').hasMatch(value)) {
      return 'Include at least 1 uppercase letter (A-Z)';
    }
    if (!RegExp(r'[a-z]').hasMatch(value)) {
      return 'Include at least 1 lowercase letter (a-z)';
    }
    if (!RegExp(r'[0-9]').hasMatch(value)) {
      return 'Include at least 1 number (0-9)';
    }
    if (!RegExp(r'[^A-Za-z0-9]').hasMatch(value)) {
      return 'Include at least 1 special character (e.g. @, #, !)';
    }
    return null;
  }

  String _friendlySignupError(Object error) {
    if (error is firebase_auth.FirebaseAuthException) {
      switch (error.code) {
        case 'email-already-in-use':
          return 'This email is already registered. Please sign in instead.';
        case 'invalid-email':
          return 'Please enter a valid email address.';
        case 'weak-password':
          return 'Password is too weak. Please choose a stronger password.';
        case 'operation-not-allowed':
          return 'Email sign-up is currently unavailable. Please try another method.';
        case 'too-many-requests':
          return 'Too many attempts. Please wait a few minutes and try again.';
        case 'network-request-failed':
          return 'No internet connection. Please check your network and try again.';
        default:
          return 'Could not create account. Please try again.';
      }
    }
    return 'Could not create account. Please try again.';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final email = _emailCtrl.text.trim();
      await Provider.of<AuthProvider>(context, listen: false).signUp(
        email: email,
        password: _passCtrl.text.trim(),
        displayName: _nameCtrl.text.trim(),
      );
      if (mounted) {
        Navigator.pop(context, email);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_friendlySignupError(e)),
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
            const _AuthClayDecorations(),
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
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          // One Room logo without white background container
                          ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Image.asset(
                              'assets/Images/logo.png',
                              height: 82,
                              width: 82,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.person_add_rounded,
                                size: 52,
                                color: _accent,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                            const Text(
                              'Create Account',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 26,
                                color: _textPrimary,
                                letterSpacing: -0.3,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Sign up to get started with One Room',
                              style: TextStyle(
                                color: _textSecondary,
                                fontSize: 14,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 22),
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: _clayDecoration(radius: 28),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _fieldLabel('Full Name'),
                                    TextFormField(
                                      controller: _nameCtrl,
                                      style: const TextStyle(
                                        color: _textPrimary,
                                        fontSize: 14,
                                      ),
                                      decoration: _clayInputDecoration(
                                        hint: 'Enter your full name',
                                        prefixIcon: Icons.person_rounded,
                                      ),
                                      validator: validateDisplayName,
                                    ),
                                    const SizedBox(height: 14),
                                    _fieldLabel('Email'),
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
                                      validator: _validateSignupEmail,
                                    ),
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFECE9FF),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Icon(
                                            Icons.info_outline_rounded,
                                            size: 15,
                                            color: _accent,
                                          ),
                                          SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              'Use a real, accessible email—wrong or fake emails cannot reset passwords or recover accounts.',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: _textSecondary,
                                                height: 1.35,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _fieldLabel('Password'),
                                    TextFormField(
                                      controller: _passCtrl,
                                      obscureText: _obscurePass,
                                      style: const TextStyle(
                                        color: _textPrimary,
                                        fontSize: 14,
                                      ),
                                      decoration: _clayInputDecoration(
                                        hint: 'Min 6 chars: A-Z, a-z, 0-9 & symbol',
                                        prefixIcon: Icons.lock_rounded,
                                        suffixIcon: IconButton(
                                          icon: Icon(
                                            _obscurePass
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                            color: _textSecondary,
                                            size: 20,
                                          ),
                                          onPressed: () => setState(
                                            () => _obscurePass = !_obscurePass,
                                          ),
                                        ),
                                      ),
                                      validator: _validateStrongPassword,
                                    ),
                                    const SizedBox(height: 14),
                                    _fieldLabel('Confirm Password'),
                                    TextFormField(
                                      controller: _confirmCtrl,
                                      obscureText: _obscureConfirm,
                                      style: const TextStyle(
                                        color: _textPrimary,
                                        fontSize: 14,
                                      ),
                                      decoration: _clayInputDecoration(
                                        hint: 'Re-enter your password',
                                        prefixIcon: Icons.lock_outline_rounded,
                                        suffixIcon: IconButton(
                                          icon: Icon(
                                            _obscureConfirm
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                            color: _textSecondary,
                                            size: 20,
                                          ),
                                          onPressed: () => setState(
                                            () => _obscureConfirm =
                                                !_obscureConfirm,
                                          ),
                                        ),
                                      ),
                                      validator: (v) => validateConfirmPassword(
                                        v,
                                        _passCtrl.text,
                                      ),
                                    ),
                                    const SizedBox(height: 22),
                                    _buildGradientButton(
                                      label: 'Create Account',
                                      loading: _loading,
                                      onTap: _loading ? null : _submit,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text(
                                  'Already have an account?',
                                  style: TextStyle(color: _textSecondary),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  style: TextButton.styleFrom(
                                    foregroundColor: _accentDark,
                                  ),
                                  child: const Text(
                                    'Sign in',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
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

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: _accent,
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
      ),
    );
  }

  Widget _buildGradientButton({
    required String label,
    required bool loading,
    required VoidCallback? onTap,
  }) {
    return Container(
      width: double.infinity,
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
            color: _accent.withValues(alpha: 0.35),
            offset: const Offset(0, 8),
            blurRadius: 18,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(25),
          child: Center(
            child: loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                    ),
                  ),
          ),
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

class _AuthClayDecorations extends StatelessWidget {
  const _AuthClayDecorations();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            top: 85,
            left: 16,
            child: _orb(30, const [Color(0xFFCFE6FF), Color(0xFFB39DFF)]),
          ),
          Positioned(
            top: 135,
            right: -6,
            child: _orb(32, const [Color(0xFFFFE5B8), Color(0xFFF2BE7E)]),
          ),
          Positioned(
            top: 75,
            right: 26,
            child: Icon(
              Icons.star_rounded,
              size: 26,
              color: const Color(0xFFA7D8F8).withValues(alpha: 0.75),
            ),
          ),
          Positioned(
            bottom: 70,
            left: -10,
            child: _orb(36, const [Color(0xFFFCD2DB), Color(0xFFEB9CAE)]),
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
