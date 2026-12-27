import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:score_sim/engine/rating_engine.dart';
import 'package:score_sim/models/match.dart';
import 'package:score_sim/screens/app_guide_screen.dart';
import 'package:score_sim/wheel/wheel_models.dart';
import 'package:score_sim/wheel/wheel_selector.dart';

void main() {
  test('WheelSelector resolves T20 rules accurately', () {
    final selector = WheelSelector();

    // Pure bowler stays on Bowlers Batting even in Super Over
    final bowlerSel = selector.resolveWheel(
      const WheelContext(
        currentOver: 20,
        strikerRole: BatterRole.bowler,
        strikerRuns: 60,
        isSuperOver: true,
      ),
    );
    expect(bowlerSel.preset.type, WheelType.bowlersBatting);

    // 19th over activates Finisher T20 for balanced batter
    final deathSel = selector.resolveWheel(
      const WheelContext(
        currentOver: 19,
        strikerRole: BatterRole.balanced,
        strikerRuns: 10,
      ),
    );
    expect(deathSel.preset.type, WheelType.finisherT20);

    // Free Hit converts Out to Dot
    final fhTransition = selector.processSpinOutcome(
      const WheelContext(
        currentOver: 5,
        strikerRole: BatterRole.balanced,
        strikerRuns: 12,
        isFreeHit: true,
      ),
      const WheelSegment(label: 'Out', weight: 2.0, outcome: WheelOutcome.out),
    );
    expect(fhTransition.effectiveOutcome, WheelOutcome.dot);
    expect(fhTransition.nextPhase, WheelPhase.delivery);
  });

  test('RatingEngine computes realistic match impact & stage multipliers', () {
    final fiftyKnock = RatingEngine.calculateMatchRating(
      format: CricketFormat.t20,
      didBat: true,
      runs: 50,
      ballsFaced: 30,
      fours: 5,
      sixes: 2,
      isOut: false,
      ballsBowled: 0,
      maidens: 0,
      runsConceded: 0,
      wickets: 0,
      catches: 1,
      stumpings: 0,
      runOuts: 0,
      isWinnerTeam: true,
    );

    // 50 runs + 5 (4s) + 4 (6s) + 16 (50 bonus) + 8 (SR 166.7) + 8 (catch) + 3 (win) = 94
    expect(fiftyKnock.totalPoints, closeTo(94.0, 0.01));
    expect(RatingEngine.stageMultiplier(MatchStage.finalMatch), 1.25);
    expect(RatingEngine.stageMultiplier(MatchStage.semiFinal), 1.15);
  });

  testWidgets('AppGuideScreen renders cleanly', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AppGuideScreen()));
    expect(find.text('Score Sim Rulebook'), findsOneWidget);
    expect(find.text('4-TIER RATINGS'), findsOneWidget);
  });
}
