import 'wheel_models.dart';

enum MatchFormat { t20, odi, test }

enum BatterRole { balanced, finisher, bowler }

enum WheelPhase { delivery, outType, pcoFielder }

class WheelContext {
  final MatchFormat format;
  final int currentOver; // 1-indexed (e.g., 1 to 20 for T20)
  final BatterRole strikerRole;
  final int strikerRuns;
  final bool isFreeHit;
  final bool isSuperOver;
  final WheelPhase phase;

  const WheelContext({
    this.format = MatchFormat.t20,
    required this.currentOver,
    required this.strikerRole,
    required this.strikerRuns,
    this.isFreeHit = false,
    this.isSuperOver = false,
    this.phase = WheelPhase.delivery,
  });

  WheelContext copyWith({
    MatchFormat? format,
    int? currentOver,
    BatterRole? strikerRole,
    int? strikerRuns,
    bool? isFreeHit,
    bool? isSuperOver,
    WheelPhase? phase,
  }) {
    return WheelContext(
      format: format ?? this.format,
      currentOver: currentOver ?? this.currentOver,
      strikerRole: strikerRole ?? this.strikerRole,
      strikerRuns: strikerRuns ?? this.strikerRuns,
      isFreeHit: isFreeHit ?? this.isFreeHit,
      isSuperOver: isSuperOver ?? this.isSuperOver,
      phase: phase ?? this.phase,
    );
  }
}

class WheelSelection {
  final WheelPreset preset;
  final String reason;
  final WheelPhase phase;

  const WheelSelection({
    required this.preset,
    required this.reason,
    required this.phase,
  });
}

class SpinTransition {
  final WheelOutcome effectiveOutcome;
  final WheelPhase nextPhase;
  final bool nextIsFreeHit;
  final String summary;

  const SpinTransition({
    required this.effectiveOutcome,
    required this.nextPhase,
    required this.nextIsFreeHit,
    required this.summary,
  });
}

class WheelSelector {
  /// Determines which wheel should be active right now based on [context].
  WheelSelection resolveWheel(WheelContext context) {
    // Layer 1: Chained event wheels take absolute priority
    if (context.phase == WheelPhase.outType) {
      return const WheelSelection(
        preset: WheelPresets.outWheel,
        reason: 'Wicket fallen — deciding dismissal type',
        phase: WheelPhase.outType,
      );
    }

    if (context.phase == WheelPhase.pcoFielder) {
      return const WheelSelection(
        preset: WheelPresets.pcoWheel,
        reason: 'Fielder dismissal — picking fielder',
        phase: WheelPhase.pcoFielder,
      );
    }

    // Layer 2: Format-specific primary delivery wheel
    return switch (context.format) {
      MatchFormat.t20 => _resolveT20DeliveryWheel(context),
      MatchFormat.odi => _resolveT20DeliveryWheel(context),
      MatchFormat.test => _resolveT20DeliveryWheel(context),
    };
  }

  WheelSelection _resolveT20DeliveryWheel(WheelContext context) {
    // Priority 1: Pure bowler stays on Bowlers Batting (realistic even in Super Over)
    if (context.strikerRole == BatterRole.bowler) {
      return WheelSelection(
        preset: WheelPresets.bowlersBatting,
        reason: context.isSuperOver
            ? 'Super Over • Bowler on strike'
            : 'Bowler on strike',
        phase: WheelPhase.delivery,
      );
    }

    // Priority 2: Super Over (Finisher T20 for batsmen)
    if (context.isSuperOver) {
      return WheelSelection(
        preset: WheelPresets.finisherT20,
        reason: context.isFreeHit ? 'Super Over • Free Hit' : 'Super Over',
        phase: WheelPhase.delivery,
      );
    }

    // Priority 3: Free Hit (batsman)
    if (context.isFreeHit) {
      return const WheelSelection(
        preset: WheelPresets.finisherT20,
        reason: 'Free Hit active',
        phase: WheelPhase.delivery,
      );
    }

    // Priority 4: 19th–20th over (any batsman)
    if (context.currentOver >= 19) {
      return const WheelSelection(
        preset: WheelPresets.finisherT20,
        reason: 'Death overs (19th–20th over)',
        phase: WheelPhase.delivery,
      );
    }

    // Priority 5: 18th over (Finisher OR 50+ runs)
    if (context.currentOver == 18 &&
        (context.strikerRole == BatterRole.finisher ||
            context.strikerRuns >= 50)) {
      final detail = context.strikerRole == BatterRole.finisher
          ? 'Finisher in 18th over'
          : '50+ runs in 18th over';
      return WheelSelection(
        preset: WheelPresets.finisherT20,
        reason: detail,
        phase: WheelPhase.delivery,
      );
    }

    // Priority 6: Default T20 wheel
    return const WheelSelection(
      preset: WheelPresets.balancedT20,
      reason: 'Standard T20 delivery',
      phase: WheelPhase.delivery,
    );
  }

  /// Processes the landed segment and returns the next phase + Free Hit state.
  SpinTransition processSpinOutcome(
    WheelContext context,
    WheelSegment landedSegment,
  ) {
    final outcome = landedSegment.outcome;

    // 1. Primary delivery wheel outcome
    if (context.phase == WheelPhase.delivery) {
      if (outcome == WheelOutcome.out) {
        if (context.isFreeHit) {
          return const SpinTransition(
            effectiveOutcome: WheelOutcome.dot,
            nextPhase: WheelPhase.delivery,
            nextIsFreeHit: false,
            summary: 'Free Hit! Out converted to Dot ball',
          );
        }
        return const SpinTransition(
          effectiveOutcome: WheelOutcome.out,
          nextPhase: WheelPhase.outType,
          nextIsFreeHit: false,
          summary: 'OUT! Spin Out Wheel for dismissal type',
        );
      }

      if (outcome == WheelOutcome.noBall) {
        return const SpinTransition(
          effectiveOutcome: WheelOutcome.noBall,
          nextPhase: WheelPhase.delivery,
          nextIsFreeHit: true,
          summary: 'No Ball! Next ball is a Free Hit',
        );
      }

      if (outcome == WheelOutcome.wide) {
        return SpinTransition(
          effectiveOutcome: WheelOutcome.wide,
          nextPhase: WheelPhase.delivery,
          nextIsFreeHit: context.isFreeHit,
          summary: context.isFreeHit
              ? 'Wide Ball! Free Hit still active'
              : 'Wide Ball',
        );
      }

      return SpinTransition(
        effectiveOutcome: outcome,
        nextPhase: WheelPhase.delivery,
        nextIsFreeHit: false,
        summary: 'Outcome: ${landedSegment.label}',
      );
    }

    // 2. Out Wheel outcome
    if (context.phase == WheelPhase.outType) {
      if (outcome == WheelOutcome.catchOut || outcome == WheelOutcome.runOut) {
        return SpinTransition(
          effectiveOutcome: outcome,
          nextPhase: WheelPhase.pcoFielder,
          nextIsFreeHit: false,
          summary: '${landedSegment.label}! Spin PCO Wheel for fielder',
        );
      }

      return SpinTransition(
        effectiveOutcome: outcome,
        nextPhase: WheelPhase.delivery,
        nextIsFreeHit: false,
        summary: 'Dismissal: ${landedSegment.label}',
      );
    }

    // 3. PCO Wheel outcome (Fielder 1–11)
    return SpinTransition(
      effectiveOutcome: outcome,
      nextPhase: WheelPhase.delivery,
      nextIsFreeHit: false,
      summary: 'Fielder #${landedSegment.label} took the wicket',
    );
  }
}
