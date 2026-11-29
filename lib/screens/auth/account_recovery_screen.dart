import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../models/user_profile.dart';
import '../../providers/auth_provider.dart';

class AccountRecoveryScreen extends StatefulWidget {
  final UserProfile profile;
  final AuthProvider authProvider;

  const AccountRecoveryScreen({
    super.key,
    required this.profile,
    required this.authProvider,
  });

  @override
  State<AccountRecoveryScreen> createState() => _AccountRecoveryScreenState();
}

class _AccountRecoveryScreenState extends State<AccountRecoveryScreen>
    with TickerProviderStateMixin {
  late final AnimationController _floatController;
  late final AnimationController _waveController;
  late final AnimationController _pulseController;

  bool _isReactivating = false;
  int _mascotTapCount = 0;

  static const Color _bg = Color(0xFFF3F5FC);
  static const Color _card = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF635BFF);
  static const Color _accentSecondary = Color(0xFF8B5CF6);
  static const Color _accentSoft = Color(0xFFEDEFFF);
  static const Color _textPrimary = Color(0xFF1F2430);
  static const Color _textSecondary = Color(0xFF687082);

  static const List<String> _mascotQuotes = [
    'Welcome back! Your rooms & wallet are safe.',
    'All your splits and Udhaar records are waiting!',
    'One tap and you are right back home.',
  ];

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _floatController.dispose();
    _waveController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _onMascotTap() {
    setState(() => _mascotTapCount++);
    _waveController.forward(from: 0);
  }

  Future<void> _handleReactivate() async {
    if (_isReactivating) return;
    setState(() => _isReactivating = true);
    try {
      await widget.authProvider.reactivateAccount();
    } catch (e) {
      if (mounted) {
        setState(() => _isReactivating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not reactivate: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canReactivate = widget.profile.canReactivate;
    final daysLeft = widget.profile.reactivationDaysLeft;
    final progress = (daysLeft / 7).clamp(0.0, 1.0);
    final firstName = (widget.profile.displayName ?? 'Roomie')
        .trim()
        .split(RegExp(r'\s+'))
        .first;

    return Scaffold(
      backgroundColor: _bg,
      body: Stack(
        children: [
          // Soft ambient background blobs
          Positioned(
            top: -80,
            right: -60,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _accent.withValues(alpha: 0.16),
                    _accent.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            left: -70,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _accentSecondary.withValues(alpha: 0.14),
                    _accentSecondary.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  // Interactive Animated Vector Mascot Illustration
                  GestureDetector(
                    onTap: _onMascotTap,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([
                        _floatController,
                        _waveController,
                        _pulseController,
                      ]),
                      builder: (context, _) {
                        final floatDy =
                            math.sin(_floatController.value * math.pi) * 8;
                        final waveAngle =
                            math.sin(_waveController.value * math.pi * 4) *
                            0.22;
                        final pulseScale = 1.0 + (_pulseController.value * 0.05);

                        return Column(
                          children: [
                            if (canReactivate)
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 250),
                                child: Container(
                                  key: ValueKey(_mascotTapCount),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _card,
                                    borderRadius: BorderRadius.circular(18),
                                    boxShadow: [
                                      BoxShadow(
                                        color: _accent.withValues(alpha: 0.12),
                                        blurRadius: 14,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    _mascotTapCount == 0
                                        ? 'Hey $firstName! Tap me 👋'
                                        : _mascotQuotes[_mascotTapCount %
                                              _mascotQuotes.length],
                                    style: const TextStyle(
                                      color: _accent,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                            Transform.translate(
                              offset: Offset(0, -floatDy),
                              child: SizedBox(
                                width: 210,
                                height: 190,
                                child: CustomPaint(
                                  painter: _MascotVectorPainter(
                                    isActive: canReactivate,
                                    waveAngle: waveAngle,
                                    pulseScale: pulseScale,
                                    floatPhase: _floatController.value,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 10),
                  Text(
                    canReactivate
                        ? 'Reactivate Your Account?'
                        : 'Account Permanently Deleted',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    canReactivate
                        ? 'Your account was scheduled for deletion, but all your data is still safely preserved.'
                        : 'The 7-day recovery window has ended. This account can no longer be restored.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: _textSecondary,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 22),

                  if (canReactivate) ...[
                    // 7-Day Countdown Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: _card,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFDCE1EF)
                                .withValues(alpha: 0.75),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: progress),
                            duration: const Duration(milliseconds: 900),
                            curve: Curves.easeOutCubic,
                            builder: (context, val, _) => SizedBox(
                              width: 68,
                              height: 68,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CircularProgressIndicator(
                                    value: val,
                                    strokeWidth: 7,
                                    backgroundColor: _accentSoft,
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                      _accent,
                                    ),
                                    strokeCap: StrokeCap.round,
                                  ),
                                  Center(
                                    child: Text(
                                      '$daysLeft/7',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: _accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$daysLeft Day${daysLeft == 1 ? '' : 's'} Remaining',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: _textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Reactivate now to immediately restore your rooms, splits, wallet & community profile.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: _textSecondary,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Saved Data Badges
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: const [
                        _SavedFeaturePill(
                          icon: Icons.meeting_room_outlined,
                          label: 'Rooms & Splits',
                        ),
                        _SavedFeaturePill(
                          icon: Icons.account_balance_wallet_outlined,
                          label: 'Personal Wallet',
                        ),
                        _SavedFeaturePill(
                          icon: Icons.swap_horiz_rounded,
                          label: 'Udhaar & Bills',
                        ),
                        _SavedFeaturePill(
                          icon: Icons.groups_outlined,
                          label: 'One Community',
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),

                    // Primary Gradient Reactivate Button
                    Container(
                      width: double.infinity,
                      height: 54,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_accent, _accentSecondary],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: _accent.withValues(alpha: 0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ElevatedButton.icon(
                        onPressed: _isReactivating ? null : _handleReactivate,
                        icon: _isReactivating
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.restore_rounded, size: 22),
                        label: Text(
                          _isReactivating
                              ? 'Restoring Account...'
                              : 'Reactivate My Account',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _isReactivating
                          ? null
                          : () => widget.authProvider.signOut(),
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text(
                        'Sign Out',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _textSecondary,
                        side: BorderSide(
                          color: _textSecondary.withValues(alpha: 0.3),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SavedFeaturePill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SavedFeaturePill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF635BFF).withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: const Color(0xFF635BFF)),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1F2430),
            ),
          ),
        ],
      ),
    );
  }
}

class _MascotVectorPainter extends CustomPainter {
  final bool isActive;
  final double waveAngle;
  final double pulseScale;
  final double floatPhase;

  _MascotVectorPainter({
    required this.isActive,
    required this.waveAngle,
    required this.pulseScale,
    required this.floatPhase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 6;
    final primary = isActive ? const Color(0xFF635BFF) : Colors.redAccent;
    final secondary =
        isActive ? const Color(0xFF8B5CF6) : const Color(0xFFF87171);

    // Outer pulsing halo
    final haloPaint = Paint()
      ..color = primary.withValues(alpha: 0.10)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), 68 * pulseScale, haloPaint);

    final innerHaloPaint = Paint()
      ..color = primary.withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), 52 * pulseScale, innerHaloPaint);

    // Floating vector sparkles
    _drawSparkle(
      canvas,
      Offset(cx - 64, cy - 42 + floatPhase * 6),
      8,
      const Color(0xFFF59E0B),
    );
    _drawSparkle(
      canvas,
      Offset(cx + 66, cy - 34 - floatPhase * 5),
      6,
      secondary,
    );
    _drawSparkle(
      canvas,
      Offset(cx + 56, cy + 44 + floatPhase * 4),
      7,
      const Color(0xFF10B981),
    );

    // Cute character body (rounded cozy roommate mascot)
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy + 8), width: 76, height: 74),
      const Radius.circular(32),
    );
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [primary, secondary],
      ).createShader(bodyRect.outerRect);
    canvas.drawRRect(bodyRect, bodyPaint);

    // Character little roof/antenna cap (OneRoom house motif)
    final roofPath = Path()
      ..moveTo(cx - 26, cy - 26)
      ..lineTo(cx, cy - 48)
      ..lineTo(cx + 26, cy - 26)
      ..close();
    canvas.drawPath(
      roofPath,
      Paint()..color = const Color(0xFF4F46E5),
    );

    // Waving right arm
    canvas.save();
    canvas.translate(cx + 36, cy + 8);
    canvas.rotate(-0.45 + waveAngle);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-6, -24, 13, 28),
        const Radius.circular(7),
      ),
      Paint()..color = secondary,
    );
    canvas.restore();

    // Left arm
    canvas.save();
    canvas.translate(cx - 36, cy + 12);
    canvas.rotate(0.35);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-7, -6, 13, 24),
        const Radius.circular(7),
      ),
      Paint()..color = primary,
    );
    canvas.restore();

    // Face visor
    final faceRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy + 4), width: 52, height: 34),
      const Radius.circular(16),
    );
    canvas.drawRRect(faceRect, Paint()..color = Colors.white);

    // Eyes
    final eyePaint = Paint()..color = const Color(0xFF1F2430);
    if (isActive) {
      canvas.drawCircle(Offset(cx - 11, cy + 2), 3.6, eyePaint);
      canvas.drawCircle(Offset(cx + 11, cy + 2), 3.6, eyePaint);
      // Eye shine
      final shine = Paint()..color = Colors.white;
      canvas.drawCircle(Offset(cx - 10, cy + 0.8), 1.3, shine);
      canvas.drawCircle(Offset(cx + 12, cy + 0.8), 1.3, shine);
      // Rosy cheeks
      final cheek = Paint()..color = const Color(0xFFFB7185).withValues(alpha: 0.45);
      canvas.drawCircle(Offset(cx - 17, cy + 9), 3.5, cheek);
      canvas.drawCircle(Offset(cx + 17, cy + 9), 3.5, cheek);
      // Smile
      final smilePaint = Paint()
        ..color = const Color(0xFF1F2430)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCenter(center: Offset(cx, cy + 7), width: 14, height: 10),
        0.15,
        math.pi - 0.3,
        false,
        smilePaint,
      );
    } else {
      // Sad eyes for expired account
      canvas.drawCircle(Offset(cx - 11, cy + 2), 3.2, eyePaint);
      canvas.drawCircle(Offset(cx + 11, cy + 2), 3.2, eyePaint);
      final frownPaint = Paint()
        ..color = const Color(0xFF1F2430)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCenter(center: Offset(cx, cy + 14), width: 14, height: 9),
        math.pi + 0.25,
        math.pi - 0.5,
        false,
        frownPaint,
      );
    }

    // Small shield/heart badge on chest
    canvas.drawCircle(
      Offset(cx, cy + 31),
      8,
      Paint()..color = Colors.white.withValues(alpha: 0.25),
    );
    canvas.drawCircle(
      Offset(cx, cy + 31),
      4,
      Paint()..color = const Color(0xFF34D399),
    );
  }

  void _drawSparkle(Canvas canvas, Offset center, double r, Color color) {
    final p = Paint()..color = color.withValues(alpha: 0.85);
    final path = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r)
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _MascotVectorPainter oldDelegate) =>
      oldDelegate.isActive != isActive ||
      oldDelegate.waveAngle != waveAngle ||
      oldDelegate.pulseScale != pulseScale ||
      oldDelegate.floatPhase != floatPhase;
}
