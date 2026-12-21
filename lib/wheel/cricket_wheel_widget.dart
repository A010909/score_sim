import 'package:material_ui/material_ui.dart';

import 'wheel_engine.dart';
import 'wheel_models.dart';
import 'wheel_painter.dart';
import '../theme/app_colors.dart';

class CricketWheelWidget extends StatefulWidget {
  final WheelPreset preset;
  final WheelEngine engine;
  final ValueChanged<WheelSegment> onSpinComplete;
  final double size;

  const CricketWheelWidget({
    super.key,
    required this.preset,
    required this.engine,
    required this.onSpinComplete,
    this.size = 300,
  });

  @override
  State<CricketWheelWidget> createState() => _CricketWheelWidgetState();
}

class _CricketWheelWidgetState extends State<CricketWheelWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  Animation<double>? _rotationAnimation;

  double _currentRotation = 0.0;
  bool _isSpinning = false;
  WheelSegment? _pendingWinner;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3500),
    );

    _controller.addListener(() {
      if (_rotationAnimation != null) {
        setState(() {
          _currentRotation = _rotationAnimation!.value;
        });
      }
    });

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && _pendingWinner != null) {
        final winner = _pendingWinner!;
        setState(() {
          _isSpinning = false;
          _pendingWinner = null;
        });
        widget.onSpinComplete(winner);
      }
    });
  }

  @override
  void didUpdateWidget(covariant CricketWheelWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset rotation cleanly when switching presets
    if (oldWidget.preset.type != widget.preset.type && !_isSpinning) {
      setState(() {
        _currentRotation = 0.0;
      });
    }
  }

  void _spin() {
    if (_isSpinning) return;

    final result = widget.engine.spin(
      preset: widget.preset,
      currentRotation: _currentRotation,
    );

    _pendingWinner = result.winningSegment;
    _rotationAnimation = Tween<double>(
      begin: _currentRotation,
      end: result.targetRotation,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutQuart));

    setState(() => _isSpinning = true);
    _controller.forward(from: 0.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slices = widget.engine.computeSlices(widget.preset);

    return SizedBox(
      width: widget.size,
      height: widget.size + 24,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Rotating Wheel
          Positioned(
            bottom: 0,
            child: Transform.rotate(
              angle: _currentRotation,
              child: CustomPaint(
                size: Size(widget.size, widget.size),
                painter: WheelPainter(slices: slices),
              ),
            ),
          ),

          // Fixed 12 o'clock Pointer
          Positioned(
            top: 4,
            child: CustomPaint(
              size: const Size(26, 28),
              painter: _PointerPainter(),
            ),
          ),

          // Center SPIN Button
          Positioned(
            bottom: (widget.size / 2) - 30,
            child: GestureDetector(
              onTap: _spin,
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: _isSpinning
                      ? AppColors.surfaceElevated
                      : AppColors.background,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.gold, width: 3),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black54,
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  'SPIN',
                  style: TextStyle(
                    color: _isSpinning ? AppColors.textMuted : AppColors.gold,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PointerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, size.height) // Tip pointing down into the wheel
      ..lineTo(0, 0)
      ..lineTo(size.width, 0)
      ..close();

    final fillPaint = Paint()..color = AppColors.danger;
    final borderPaint = Paint()
      ..color = AppColors.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
