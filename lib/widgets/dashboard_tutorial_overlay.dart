// lib/widgets/dashboard_tutorial_overlay.dart
import 'package:flutter/material.dart';

class DashboardTutorialStep {
  final GlobalKey targetKey;
  final IconData icon;
  final String title;
  final String description;
  final double borderRadius;

  const DashboardTutorialStep({
    required this.targetKey,
    required this.icon,
    required this.title,
    required this.description,
    this.borderRadius = 20,
  });
}

class DashboardTutorialOverlay extends StatefulWidget {
  final List<DashboardTutorialStep> steps;
  final VoidCallback onComplete;
  final VoidCallback onSkip;

  const DashboardTutorialOverlay({
    super.key,
    required this.steps,
    required this.onComplete,
    required this.onSkip,
  });

  @override
  State<DashboardTutorialOverlay> createState() =>
      _DashboardTutorialOverlayState();
}

class _DashboardTutorialOverlayState extends State<DashboardTutorialOverlay> {
  static const Color _surface = Color(0xFFF8FAFF);
  static const Color _accent = Color(0xFF6C63FF);
  static const Color _accentSoft = Color(0xFFECE9FF);
  static const Color _textPrimary = Color(0xFF1A1F36);
  static const Color _textSecondary = Color(0xFF5E667A);

  int _currentIndex = 0;

  Rect? _getTargetRect(GlobalKey key) {
    final context = key.currentContext;
    if (context == null) return null;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    final offset = renderObject.localToGlobal(Offset.zero);
    return offset & renderObject.size;
  }

  void _next() {
    if (_currentIndex < widget.steps.length - 1) {
      setState(() => _currentIndex++);
    } else {
      widget.onComplete();
    }
  }

  void _back() {
    if (_currentIndex > 0) {
      setState(() => _currentIndex--);
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_currentIndex];
    final screenSize = MediaQuery.of(context).size;
    final rawRect = _getTargetRect(step.targetKey);
    final spotlightRect = rawRect?.inflate(6);

    final bool showCardAbove = spotlightRect != null
        ? spotlightRect.center.dy > screenSize.height * 0.52
        : false;

    final isLast = _currentIndex == widget.steps.length - 1;

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          // Dark overlay with rounded spotlight cutout
          Positioned.fill(
            child: GestureDetector(
              onTap: _next,
              child: CustomPaint(
                painter: _SpotlightPainter(
                  spotlightRect: spotlightRect,
                  borderRadius: step.borderRadius,
                ),
              ),
            ),
          ),

          // Highlight ring around target
          if (spotlightRect != null)
            Positioned.fromRect(
              rect: spotlightRect,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(step.borderRadius),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.9),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _accent.withValues(alpha: 0.45),
                        blurRadius: 14,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Tooltip clay card
          Positioned(
            left: 18,
            right: 18,
            top: showCardAbove
                ? null
                : (spotlightRect != null
                      ? (spotlightRect.bottom + 16).clamp(
                          80.0,
                          screenSize.height - 250,
                        )
                      : 120),
            bottom: showCardAbove
                ? (screenSize.height - spotlightRect.top + 16).clamp(
                    90.0,
                    screenSize.height - 240,
                  )
                : null,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Container(
                key: ValueKey(_currentIndex),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.95),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      offset: const Offset(0, 10),
                      blurRadius: 24,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: _accentSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(step.icon, color: _accent, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Step ${_currentIndex + 1} of ${widget.steps.length}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _accent,
                                ),
                              ),
                              Text(
                                step.title,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: _textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: widget.onSkip,
                          style: TextButton.styleFrom(
                            foregroundColor: _textSecondary,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text(
                            'Skip',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      step.description,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: _textSecondary,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        // Step dots
                        Row(
                          children: List.generate(widget.steps.length, (i) {
                            final active = i == _currentIndex;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: const EdgeInsets.only(right: 5),
                              height: 6,
                              width: active ? 18 : 6,
                              decoration: BoxDecoration(
                                color: active ? _accent : const Color(0xFFD0D8EC),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            );
                          }),
                        ),
                        const Spacer(),
                        if (_currentIndex > 0)
                          TextButton(
                            onPressed: _back,
                            style: TextButton.styleFrom(
                              foregroundColor: _textSecondary,
                            ),
                            child: const Text('Back'),
                          ),
                        const SizedBox(width: 4),
                        FilledButton(
                          onPressed: _next,
                          style: FilledButton.styleFrom(
                            backgroundColor: _accent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            isLast ? 'Got it!' : 'Next →',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  final Rect? spotlightRect;
  final double borderRadius;

  _SpotlightPainter({required this.spotlightRect, required this.borderRadius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.62);
    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));

    if (spotlightRect == null) {
      canvas.drawPath(backgroundPath, paint);
      return;
    }

    final holePath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          spotlightRect!,
          Radius.circular(borderRadius),
        ),
      );
    final combined = Path.combine(
      PathOperation.difference,
      backgroundPath,
      holePath,
    );
    canvas.drawPath(combined, paint);
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter oldDelegate) {
    return oldDelegate.spotlightRect != spotlightRect ||
        oldDelegate.borderRadius != borderRadius;
  }
}
