import 'package:flutter/material.dart';

enum EmptyStateKind {
  market,
  expenses,
  chat,
  tasks,
  notifications,
  history,
  general,
}

/// Crisp CustomPainter vector illustration for empty states (light & dark mode aware).
class EmptyStateIllustration extends StatelessWidget {
  final EmptyStateKind kind;
  final double size;
  final Color? accentColor;

  const EmptyStateIllustration({
    super.key,
    this.kind = EmptyStateKind.general,
    this.size = 132,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = accentColor ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _EmptyStateVectorPainter(
          kind: kind,
          primary: primary,
          isDark: isDark,
        ),
      ),
    );
  }
}

class _EmptyStateVectorPainter extends CustomPainter {
  final EmptyStateKind kind;
  final Color primary;
  final bool isDark;

  _EmptyStateVectorPainter({
    required this.kind,
    required this.primary,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;

    // 1. Soft organic pastel/dark backdrop circle
    final bgPaint = Paint()
      ..color = primary.withValues(alpha: isDark ? 0.14 : 0.09);
    canvas.drawCircle(Offset(cx, cy), w * 0.43, bgPaint);

    // Inner ring
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = primary.withValues(alpha: isDark ? 0.28 : 0.18);
    canvas.drawCircle(Offset(cx, cy), w * 0.34, ringPaint);

    // Decorative floating dots & sparkles
    final dotPaint = Paint()
      ..color = primary.withValues(alpha: isDark ? 0.45 : 0.35);
    canvas.drawCircle(Offset(w * 0.18, h * 0.25), w * 0.032, dotPaint);
    canvas.drawCircle(Offset(w * 0.84, h * 0.72), w * 0.028, dotPaint);
    canvas.drawCircle(
      Offset(w * 0.80, h * 0.22),
      w * 0.022,
      Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.6),
    );
    _drawSparkle(
      canvas,
      Offset(w * 0.20, h * 0.75),
      w * 0.055,
      primary.withValues(alpha: 0.6),
    );

    // 2. Main vector artwork per kind
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.028
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = primary;

    final fillSoft = Paint()
      ..style = PaintingStyle.fill
      ..color = isDark
          ? primary.withValues(alpha: 0.22)
          : Colors.white.withValues(alpha: 0.95);

    switch (kind) {
      case EmptyStateKind.market:
        // Shopping bag / parcel box vector
        final bagRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, cy + h * 0.05),
            width: w * 0.40,
            height: h * 0.36,
          ),
          Radius.circular(w * 0.06),
        );
        canvas.drawRRect(bagRect, fillSoft);
        canvas.drawRRect(bagRect, stroke);
        // Handle arc
        final handlePath = Path()
          ..moveTo(cx - w * 0.10, cy - h * 0.13)
          ..cubicTo(
            cx - w * 0.10,
            cy - h * 0.25,
            cx + w * 0.10,
            cy - h * 0.25,
            cx + w * 0.10,
            cy - h * 0.13,
          );
        canvas.drawPath(handlePath, stroke);
        // Tag line inside bag
        canvas.drawLine(
          Offset(cx - w * 0.09, cy + h * 0.03),
          Offset(cx + w * 0.09, cy + h * 0.03),
          stroke,
        );
        canvas.drawLine(
          Offset(cx - w * 0.05, cy + h * 0.10),
          Offset(cx + w * 0.05, cy + h * 0.10),
          stroke,
        );
        break;

      case EmptyStateKind.expenses:
        // Receipt / bill vector
        final receipt = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx - w * 0.03, cy),
            width: w * 0.36,
            height: h * 0.44,
          ),
          Radius.circular(w * 0.05),
        );
        canvas.drawRRect(receipt, fillSoft);
        canvas.drawRRect(receipt, stroke);
        for (var i = -1; i <= 1; i++) {
          final y = cy + i * h * 0.08;
          canvas.drawLine(
            Offset(cx - w * 0.13, y),
            Offset(cx + w * 0.07, y),
            stroke,
          );
        }
        // Accent coin badge
        final coinCenter = Offset(cx + w * 0.16, cy + h * 0.15);
        canvas.drawCircle(
          coinCenter,
          w * 0.10,
          Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.2),
        );
        canvas.drawCircle(
          coinCenter,
          w * 0.10,
          stroke..color = const Color(0xFF10B981),
        );
        break;

      case EmptyStateKind.chat:
        // Back bubble
        final backBubble = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx + w * 0.08, cy - h * 0.06),
            width: w * 0.34,
            height: h * 0.24,
          ),
          Radius.circular(w * 0.07),
        );
        canvas.drawRRect(
          backBubble,
          Paint()..color = primary.withValues(alpha: 0.16),
        );
        // Front bubble
        final frontBubble = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx - w * 0.04, cy + h * 0.03),
            width: w * 0.38,
            height: h * 0.26,
          ),
          Radius.circular(w * 0.07),
        );
        canvas.drawRRect(frontBubble, fillSoft);
        canvas.drawRRect(frontBubble, stroke);
        // 3 dots inside front bubble
        for (var i = -1; i <= 1; i++) {
          canvas.drawCircle(
            Offset(cx - w * 0.04 + i * w * 0.07, cy + h * 0.03),
            w * 0.022,
            Paint()..color = primary,
          );
        }
        break;

      case EmptyStateKind.tasks:
        final board = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, cy + h * 0.02),
            width: w * 0.38,
            height: h * 0.44,
          ),
          Radius.circular(w * 0.06),
        );
        canvas.drawRRect(board, fillSoft);
        canvas.drawRRect(board, stroke);
        // Top clip
        final clip = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, cy - h * 0.19),
            width: w * 0.16,
            height: h * 0.06,
          ),
          Radius.circular(w * 0.03),
        );
        canvas.drawRRect(clip, Paint()..color = primary);
        // Checkmark
        final check = Path()
          ..moveTo(cx - w * 0.08, cy + h * 0.02)
          ..lineTo(cx - w * 0.02, cy + h * 0.08)
          ..lineTo(cx + w * 0.09, cy - h * 0.04);
        canvas.drawPath(check, stroke);
        break;

      case EmptyStateKind.notifications:
        final bellPath = Path()
          ..moveTo(cx - w * 0.16, cy + h * 0.10)
          ..lineTo(cx - w * 0.13, cy - h * 0.04)
          ..cubicTo(
            cx - w * 0.13,
            cy - h * 0.20,
            cx + w * 0.13,
            cy - h * 0.20,
            cx + w * 0.13,
            cy - h * 0.04,
          )
          ..lineTo(cx + w * 0.16, cy + h * 0.10)
          ..close();
        canvas.drawPath(bellPath, fillSoft);
        canvas.drawPath(bellPath, stroke);
        canvas.drawCircle(
          Offset(cx, cy + h * 0.16),
          w * 0.035,
          Paint()..color = primary,
        );
        break;

      case EmptyStateKind.history:
      case EmptyStateKind.general:
        canvas.drawCircle(Offset(cx, cy), w * 0.22, fillSoft);
        canvas.drawCircle(Offset(cx, cy), w * 0.22, stroke);
        canvas.drawLine(
          Offset(cx, cy),
          Offset(cx, cy - h * 0.10),
          stroke,
        );
        canvas.drawLine(
          Offset(cx, cy),
          Offset(cx + w * 0.09, cy + h * 0.04),
          stroke,
        );
        break;
    }
  }

  void _drawSparkle(Canvas canvas, Offset c, double r, Color color) {
    final p = Paint()
      ..color = color
      ..strokeWidth = r * 0.32
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(c.dx - r, c.dy), Offset(c.dx + r, c.dy), p);
    canvas.drawLine(Offset(c.dx, c.dy - r), Offset(c.dx, c.dy + r), p);
  }

  @override
  bool shouldRepaint(covariant _EmptyStateVectorPainter oldDelegate) =>
      oldDelegate.kind != kind ||
      oldDelegate.primary != primary ||
      oldDelegate.isDark != isDark;
}
