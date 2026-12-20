import 'dart:math';
import 'wheel_models.dart';

class SliceGeometry {
  final int index;
  final WheelSegment segment;
  final double startAngle; // Radians, starting from 0 (3 o'clock) clockwise
  final double sweepAngle; // Radians

  const SliceGeometry({
    required this.index,
    required this.segment,
    required this.startAngle,
    required this.sweepAngle,
  });

  double get endAngle => startAngle + sweepAngle;
}

class SpinResult {
  final int winningIndex;
  final WheelSegment winningSegment;
  final double targetRotation; // Cumulative clockwise rotation in radians

  const SpinResult({
    required this.winningIndex,
    required this.winningSegment,
    required this.targetRotation,
  });
}

class WheelEngine {
  final Random _random;

  /// Default pointer is at 12 o'clock (-pi / 2 in Flutter Canvas coordinates).
  /// Pass a different angle if you place the pointer elsewhere (e.g. top-left).
  final double pointerAngle;

  WheelEngine({
    Random? random,
    this.pointerAngle = -pi / 2,
  }) : _random = random ?? Random();

  /// Computes the exact start and sweep angles (in radians) for every slice.
  /// Both the engine and the UI CustomPainter will use this single source of truth.
  List<SliceGeometry> computeSlices(WheelPreset preset) {
    final total = preset.totalWeight;
    final slices = <SliceGeometry>[];
    double currentAngle = 0.0;

    for (int i = 0; i < preset.segments.length; i++) {
      final segment = preset.segments[i];
      final sweep = (segment.weight / total) * 2 * pi;
      slices.add(SliceGeometry(
        index: i,
        segment: segment,
        startAngle: currentAngle,
        sweepAngle: sweep,
      ));
      currentAngle += sweep;
    }
    return slices;
  }

  /// Picks a weighted random segment and calculates the exact target rotation
  /// from [currentRotation] so the wheel lands cleanly inside that slice.
  SpinResult spin({
    required WheelPreset preset,
    required double currentRotation,
    int minFullSpins = 5,
    int maxFullSpins = 8,
  }) {
    final slices = computeSlices(preset);
    final winningIndex = _rollWeightedIndex(preset);
    final winningSlice = slices[winningIndex];

    // Pick a landing spot inside the slice, staying 15% away from both borders
    // so the pointer never looks ambiguously stuck on a divider line.
    final safeOffset = 0.15 + (_random.nextDouble() * 0.70);
    final landingAngleOnWheel =
        winningSlice.startAngle + (winningSlice.sweepAngle * safeOffset);

    // Solve: (landingAngleOnWheel + targetRotation) ≡ pointerAngle (mod 2π)
    final desiredModRotation = _normalizeAngle(pointerAngle - landingAngleOnWheel);
    final currentModRotation = _normalizeAngle(currentRotation);
    final delta = _normalizeAngle(desiredModRotation - currentModRotation);

    final extraSpins =
        minFullSpins + _random.nextInt((maxFullSpins - minFullSpins) + 1);
    final targetRotation = currentRotation + (extraSpins * 2 * pi) + delta;

    return SpinResult(
      winningIndex: winningIndex,
      winningSegment: winningSlice.segment,
      targetRotation: targetRotation,
    );
  }

  /// Utility to verify which slice is currently under the pointer at any [rotation].
  SliceGeometry getSliceAtRotation(WheelPreset preset, double rotation) {
    final slices = computeSlices(preset);
    final angleOnWheel = _normalizeAngle(pointerAngle - rotation);

    for (final slice in slices) {
      if (angleOnWheel >= slice.startAngle && angleOnWheel < slice.endAngle) {
        return slice;
      }
    }
    return slices.last;
  }

  int _rollWeightedIndex(WheelPreset preset) {
    final roll = _random.nextDouble() * preset.totalWeight;
    double cumulative = 0.0;

    for (int i = 0; i < preset.segments.length; i++) {
      cumulative += preset.segments[i].weight;
      if (roll < cumulative) {
        return i;
      }
    }
    return preset.segments.length - 1;
  }

  double _normalizeAngle(double angle) {
    final twoPi = 2 * pi;
    return ((angle % twoPi) + twoPi) % twoPi;
  }
}