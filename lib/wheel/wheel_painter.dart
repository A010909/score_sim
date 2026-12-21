import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'wheel_engine.dart';

class WheelPainter extends CustomPainter {
  final List<SliceGeometry> slices;

  WheelPainter({required this.slices});

  // High-contrast 4-tone Black & Gold palette so adjacent slices stay distinct
  static const List<Color> _palette = [
    Color(0xFF141414), // Deep Charcoal
    Color(0xFFD4AF37), // Classic Gold
    Color(0xFF262626), // Elevated Matte Black
    Color(0xFFF3E5AB), // Soft Champagne Gold
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final borderPaint = Paint()
      ..color = AppColors.background
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (int i = 0; i < slices.length; i++) {
      final slice = slices[i];

      // Avoid matching the first slice's color on the last slice
      int colorIndex = i % _palette.length;
      if (i == slices.length - 1 && colorIndex == 0) {
        colorIndex = 2;
      }
      final sliceColor = _palette[colorIndex];

      final fillPaint = Paint()
        ..color = sliceColor
        ..style = PaintingStyle.fill;

      canvas.drawArc(rect, slice.startAngle, slice.sweepAngle, true, fillPaint);
      canvas.drawArc(
        rect,
        slice.startAngle,
        slice.sweepAngle,
        true,
        borderPaint,
      );

      _drawLabel(canvas, center, radius, slice, sliceColor);
    }

    // Gold outer rim
    final rimPaint = Paint()
      ..color = AppColors.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0;
    canvas.drawCircle(center, radius, rimPaint);
  }

  void _drawLabel(
    Canvas canvas,
    Offset center,
    double radius,
    SliceGeometry slice,
    Color sliceColor,
  ) {
    final midAngle = slice.startAngle + (slice.sweepAngle / 2);
    final isDarkBg = sliceColor.computeLuminance() < 0.4;

    // Scale font size down for very thin slices (e.g., 0.4 weight)
    double fontSize = 14.0;
    if (slice.sweepAngle < 0.12) {
      fontSize = 8.5;
    } else if (slice.sweepAngle < 0.22) {
      fontSize = 11.0;
    }

    final textPainter = TextPainter(
      text: TextSpan(
        text: slice.segment.label,
        style: TextStyle(
          color: isDarkBg ? AppColors.champagne : AppColors.background,
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(midAngle);

    // Position label along the radius, slightly outward from center
    final textOffset = Offset(
      radius * 0.62 - (textPainter.width / 2),
      -textPainter.height / 2,
    );
    textPainter.paint(canvas, textOffset);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant WheelPainter oldDelegate) {
    return oldDelegate.slices != slices;
  }
}
