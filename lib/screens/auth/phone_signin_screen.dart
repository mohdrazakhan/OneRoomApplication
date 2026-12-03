import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';

class PhoneSignInScreen extends StatefulWidget {
  const PhoneSignInScreen({super.key});

  @override
  State<PhoneSignInScreen> createState() => _PhoneSignInScreenState();
}

class _PhoneSignInScreenState extends State<PhoneSignInScreen> {
  static const Color _bgTop = Color(0xFFF3F5FD);
  static const Color _bgBottom = Color(0xFFE9EDFA);
  static const Color _claySurface = Color(0xFFF8FAFF);
  static const Color _clayInner = Color(0xFFF0F3FB);
  static const Color _accent = Color(0xFF6C63FF);
  static const Color _accentDark = Color(0xFF5A4FF3);
  static const Color _textPrimary = Color(0xFF1A1F36);
  static const Color _textSecondary = Color(0xFF5E667A);
  static const Color _shadowDark = Color(0xFFD0D8EC);

  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  bool _loading = false;
  bool _codeSent = false;
  String? _verificationId;
  int? _resendToken;
  String _countryCode = '+91';
  Timer? _resendTimer;
  int _resendSecondsLeft = 0;

  final List<Map<String, String>> _countries = [
    {'code': '+91', 'name': 'India', 'flag': '🇮🇳'},
    {'code': '+1', 'name': 'USA/Canada', 'flag': '🇺🇸'},
    {'code': '+44', 'name': 'UK', 'flag': '🇬🇧'},
    {'code': '+86', 'name': 'China', 'flag': '🇨🇳'},
    {'code': '+81', 'name': 'Japan', 'flag': '🇯🇵'},
    {'code': '+82', 'name': 'South Korea', 'flag': '🇰🇷'},
    {'code': '+61', 'name': 'Australia', 'flag': '🇦🇺'},
    {'code': '+49', 'name': 'Germany', 'flag': '🇩🇪'},
    {'code': '+33', 'name': 'France', 'flag': '🇫🇷'},
    {'code': '+39', 'name': 'Italy', 'flag': '🇮🇹'},
    {'code': '+7', 'name': 'Russia', 'flag': '🇷🇺'},
    {'code': '+971', 'name': 'UAE', 'flag': '🇦🇪'},
    {'code': '+966', 'name': 'Saudi Arabia', 'flag': '🇸🇦'},
    {'code': '+92', 'name': 'Pakistan', 'flag': '🇵🇰'},
    {'code': '+880', 'name': 'Bangladesh', 'flag': '🇧🇩'},
    {'code': '+94', 'name': 'Sri Lanka', 'flag': '🇱🇰'},
    {'code': '+977', 'name': 'Nepal', 'flag': '🇳🇵'},
    {'code': '+62', 'name': 'Indonesia', 'flag': '🇮🇩'},
    {'code': '+60', 'name': 'Malaysia', 'flag': '🇲🇾'},
    {'code': '+65', 'name': 'Singapore', 'flag': '🇸🇬'},
    {'code': '+66', 'name': 'Thailand', 'flag': '🇹🇭'},
    {'code': '+84', 'name': 'Vietnam', 'flag': '🇻🇳'},
    {'code': '+63', 'name': 'Philippines', 'flag': '🇵🇭'},
    {'code': '+55', 'name': 'Brazil', 'flag': '🇧🇷'},
    {'code': '+52', 'name': 'Mexico', 'flag': '🇲🇽'},
    {'code': '+20', 'name': 'Egypt', 'flag': '🇪🇬'},
    {'code': '+27', 'name': 'South Africa', 'flag': '🇿🇦'},
    {'code': '+234', 'name': 'Nigeria', 'flag': '🇳🇬'},
  ];

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendSecondsLeft = 15);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSecondsLeft <= 1) {
        timer.cancel();
        setState(() => _resendSecondsLeft = 0);
      } else {
        setState(() => _resendSecondsLeft--);
      }
    });
  }

  String? _normalizePhoneNumber(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (cleaned.isEmpty) return null;
    if (cleaned.startsWith('+')) {
      return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(cleaned) ? cleaned : null;
    }
    final digits = cleaned.replaceFirst(RegExp(r'^0+'), '');
    if (!RegExp(r'^\d{7,15}$').hasMatch(digits)) return null;
    if (_countryCode == '+91' && digits.length != 10) return null;
    return '$_countryCode$digits';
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

  Widget _buildPhoneInput() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: _clayInner,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.95)),
      ),
      child: Row(
        children: [
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _countryCode,
              dropdownColor: _claySurface,
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: _accent,
              ),
              style: const TextStyle(
                fontSize: 15,
                color: _textPrimary,
                fontWeight: FontWeight.w600,
              ),
              onChanged: (val) {
                if (val != null) setState(() => _countryCode = val);
              },
              menuMaxHeight: 300,
              items: _countries.map((country) {
                return DropdownMenuItem<String>(
                  value: country['code'],
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(country['flag']!),
                      const SizedBox(width: 6),
                      Text(country['code']!),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          Container(
            height: 24,
            width: 1,
            color: _shadowDark,
            margin: const EdgeInsets.symmetric(horizontal: 10),
          ),
          Expanded(
            child: TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              style: const TextStyle(
                fontSize: 15.5,
                color: _textPrimary,
                letterSpacing: 0.4,
              ),
              decoration: const InputDecoration(
                hintText: 'Enter Phone Number',
                hintStyle: TextStyle(color: _textSecondary, fontSize: 14),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _sendCode() async {
    if (_loading) return;
    final rawPhone = _phoneCtrl.text.trim();
    if (rawPhone.isEmpty) {
      _showMessage('Please enter your phone number');
      return;
    }

    final fullPhone = _normalizePhoneNumber(rawPhone);
    if (fullPhone == null) {
      _showMessage(
        _countryCode == '+91'
            ? 'Please enter a valid 10-digit mobile number'
            : 'Please enter a valid phone number',
      );
      return;
    }
    setState(() => _loading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);

      await authProvider.sendPhoneVerificationCode(
        phoneNumber: fullPhone,
        forceResendingToken: _resendToken,
        verificationCompleted:
            (firebase_auth.PhoneAuthCredential credential) async {
          _dismissVerificationScreen();
          if (mounted) {
            setState(() {
              if (credential.smsCode != null &&
                  credential.smsCode!.isNotEmpty) {
                _otpCtrl.text = credential.smsCode!;
              }
              _loading = true;
            });
          }
          try {
            debugPrint('✅ Phone auto-verification successful');
            await authProvider.signInWithPhoneCredential(credential);
            TextInput.finishAutofillContext();
            if (mounted) Navigator.of(context).pop();
          } on firebase_auth.FirebaseAuthException catch (e) {
            if (mounted) {
              setState(() => _loading = false);
              _showMessage(_getPhoneAuthErrorMessage(e));
            }
          } catch (e) {
            if (mounted) {
              setState(() => _loading = false);
              _showMessage('Auto-verification failed: ${e.toString()}');
            }
          }
        },
        verificationFailed: (firebase_auth.FirebaseAuthException e) {
          _dismissVerificationScreen();
          if (mounted) {
            setState(() => _loading = false);
            _showMessage(_getPhoneAuthErrorMessage(e));
          }
        },
        codeSent: (String verificationId, int? resendToken) {
          _dismissVerificationScreen();
          if (mounted) {
            setState(() {
              _verificationId = verificationId;
              _resendToken = resendToken;
              _codeSent = true;
              _loading = false;
            });
            _startResendCooldown();
            _showMessage('Verification code sent to $fullPhone');
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
          if (mounted && _loading) {
            setState(() => _loading = false);
          }
        },
      );
    } on firebase_auth.FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _showMessage(_getPhoneAuthErrorMessage(e));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _showMessage('Error: ${e.toString()}');
      }
    }
  }

  Future<void> _verifyCode() async {
    if (_loading) return;
    final code = _otpCtrl.text.trim();
    if (code.isEmpty) {
      _showMessage('Please enter the verification code');
      return;
    }
    if (_verificationId == null) {
      _showMessage('Please request a code first');
      return;
    }

    setState(() => _loading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final credential = firebase_auth.PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: code,
      );
      await authProvider.signInWithPhoneCredential(credential);
      TextInput.finishAutofillContext();
      if (mounted) Navigator.of(context).pop();
    } on firebase_auth.FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _showMessage(_getPhoneAuthErrorMessage(e));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _showMessage('Verification failed: ${e.toString()}');
      }
    }
  }

  String _getPhoneAuthErrorMessage(firebase_auth.FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-phone-number':
        return 'Invalid phone number. Please check and try again.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a few minutes and try again.';
      case 'invalid-verification-code':
        return 'Invalid OTP. Please check the 6-digit code and try again.';
      case 'session-expired':
        return 'OTP expired. Please request a new code.';
      case 'credential-already-in-use':
        return 'This phone number is already registered with another account.';
      case 'network-request-failed':
        return 'No internet connection. Please check your network and try again.';
      case 'app-not-authorized':
        return 'Phone verification is not authorized on this build.';
      case 'missing-phone-number':
        return 'Please enter your phone number.';
      default:
        return 'Phone verification failed. Please try again.';
    }
  }

  void _dismissVerificationScreen() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) {
      final name = route.settings.name;
      return name == null || !name.startsWith('/link');
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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
            const _PhoneClayDecorations(),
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
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                            Container(
                              width: 82,
                              height: 82,
                              decoration: _clayDecoration(
                                radius: 26,
                                subtle: true,
                              ),
                              child: Icon(
                                _codeSent
                                    ? Icons.mark_email_read_rounded
                                    : Icons.phonelink_ring_rounded,
                                size: 38,
                                color: _accent,
                              ),
                            ),
                            const SizedBox(height: 20),
                            Text(
                              _codeSent ? 'Enter OTP' : 'Verification',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 27,
                                color: _textPrimary,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _codeSent
                                  ? 'Enter the 6-digit code sent to\n$_countryCode ${_phoneCtrl.text.trim()}'
                                  : 'We will send you a One Time Password\non your phone number',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 14.5,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 28),
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: _clayDecoration(radius: 28),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: 4,
                                      bottom: 8,
                                    ),
                                    child: Text(
                                      _codeSent ? '6-Digit Code' : 'Mobile Number',
                                      style: const TextStyle(
                                        color: _accent,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                  if (!_codeSent)
                                    _buildPhoneInput()
                                  else
                                    _buildOtpInput(),
                                  const SizedBox(height: 22),
                                  Container(
                                    width: double.infinity,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFF8378FF),
                                          Color(0xFF5A4FF3),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(26),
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
                                        onTap: _loading
                                            ? null
                                            : (_codeSent
                                                  ? _verifyCode
                                                  : _sendCode),
                                        borderRadius: BorderRadius.circular(26),
                                        child: Center(
                                          child: _loading
                                              ? const SizedBox(
                                                  width: 22,
                                                  height: 22,
                                                  child:
                                                      CircularProgressIndicator(
                                                        color: Colors.white,
                                                        strokeWidth: 2.2,
                                                      ),
                                                )
                                              : Text(
                                                  _codeSent
                                                      ? 'VERIFY OTP'
                                                      : 'GET OTP',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 15.5,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: 0.8,
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_codeSent) ...[
                              const SizedBox(height: 18),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed:
                                          (_loading || _resendSecondsLeft > 0)
                                              ? null
                                              : () {
                                                  _otpCtrl.clear();
                                                  _sendCode();
                                                },
                                      icon: Icon(
                                        _resendSecondsLeft > 0
                                            ? Icons.timer_outlined
                                            : Icons.refresh_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        _resendSecondsLeft > 0
                                            ? 'Resend (${_resendSecondsLeft}s)'
                                            : 'Resend OTP',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: _accentDark,
                                        disabledForegroundColor: _textSecondary,
                                        side: BorderSide(
                                          color: _resendSecondsLeft > 0
                                              ? const Color(0xFFD8DFEF)
                                              : _accent.withValues(alpha: 0.45),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: _loading
                                          ? null
                                          : () {
                                              _resendTimer?.cancel();
                                              setState(() {
                                                _codeSent = false;
                                                _resendSecondsLeft = 0;
                                                _otpCtrl.clear();
                                              });
                                            },
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Change Number',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: _textPrimary,
                                        side: const BorderSide(
                                          color: Color(0xFFD8DFEF),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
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

  Widget _buildOtpInput() {
    return AutofillGroup(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: _clayInner,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.95)),
        ),
        child: TextField(
          controller: _otpCtrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 6,
          textAlign: TextAlign.center,
          onChanged: (value) {
            if (value.length == 6 && !_loading) {
              _verifyCode();
            }
          },
          onSubmitted: (_) {
            if (!_loading) _verifyCode();
          },
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: _textPrimary,
            letterSpacing: 8.0,
          ),
          decoration: const InputDecoration(
            counterText: '',
            hintText: '• • • • • •',
            hintStyle: TextStyle(color: _textSecondary, letterSpacing: 8.0),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
    );
  }
}

class _PhoneClayDecorations extends StatelessWidget {
  const _PhoneClayDecorations();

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
            top: 80,
            right: 24,
            child: Icon(
              Icons.star_rounded,
              size: 26,
              color: const Color(0xFFA7D8F8).withValues(alpha: 0.75),
            ),
          ),
          Positioned(
            bottom: 85,
            right: -8,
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
