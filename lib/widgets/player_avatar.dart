import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

class PlayerAvatar extends StatelessWidget {
  final String? photoPath;
  final int jerseyNumber;
  final double size;

  const PlayerAvatar({
    super.key,
    this.photoPath,
    required this.jerseyNumber,
    this.size = 46,
  });

  @override
  Widget build(BuildContext context) {
    final hasFile = photoPath != null && File(photoPath!).existsSync();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        shape: BoxShape.circle,
        border: hasFile ? null : Border.all(color: AppColors.gold, width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasFile
          ? Image.file(
              File(photoPath!),
              fit: BoxFit.cover,
              width: size,
              height: size,
            )
          : Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: Size(size * 0.72, size * 0.72),
                  painter: _JerseyPainter(),
                ),
                Padding(
                  padding: EdgeInsets.only(top: size * 0.06),
                  child: Text(
                    '$jerseyNumber',
                    style: TextStyle(
                      color: AppColors.background,
                      fontSize: size * 0.26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _JerseyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(w * 0.30, h * 0.12)
      ..lineTo(w * 0.05, h * 0.28)
      ..lineTo(w * 0.16, h * 0.48)
      ..lineTo(w * 0.26, h * 0.42)
      ..lineTo(w * 0.26, h * 0.92)
      ..lineTo(w * 0.74, h * 0.92)
      ..lineTo(w * 0.74, h * 0.42)
      ..lineTo(w * 0.84, h * 0.48)
      ..lineTo(w * 0.95, h * 0.28)
      ..lineTo(w * 0.70, h * 0.12)
      ..quadraticBezierTo(w * 0.50, h * 0.24, w * 0.30, h * 0.12)
      ..close();

    final fillPaint = Paint()
      ..color = AppColors.gold
      ..style = PaintingStyle.fill;

    canvas.drawPath(path, fillPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
