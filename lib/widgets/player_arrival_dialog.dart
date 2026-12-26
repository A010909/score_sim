import 'package:material_ui/material_ui.dart';

import '../database/database_helper.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../theme/app_colors.dart';
import 'player_avatar.dart';

class _RankBadgeInfo {
  final String label;
  final int rank;
  final double rating;

  const _RankBadgeInfo({
    required this.label,
    required this.rank,
    required this.rating,
  });
}

class _ArrivalStatBucket {
  final String tabLabel;
  final String emptyLabel;
  final int matches;

  // Batting
  final int batInnings;
  final int notOuts;
  final int runs;
  final int ballsFaced;
  final int fours;
  final int sixes;
  final int fifties;
  final int hundreds;
  final int highScore;
  final bool highScoreNotOut;
  final List<String> recentBat;

  // Bowling
  final int bowlInnings;
  final int ballsBowled;
  final int maidens;
  final int runsConceded;
  final int wickets;
  final int threeW;
  final int fiveW;
  final int bestBowlWkts;
  final int bestBowlRuns;
  final List<String> recentBowl;

  final int potmCount;

  const _ArrivalStatBucket({
    required this.tabLabel,
    required this.emptyLabel,
    this.matches = 0,
    this.batInnings = 0,
    this.notOuts = 0,
    this.runs = 0,
    this.ballsFaced = 0,
    this.fours = 0,
    this.sixes = 0,
    this.fifties = 0,
    this.hundreds = 0,
    this.highScore = -1,
    this.highScoreNotOut = false,
    this.recentBat = const [],
    this.bowlInnings = 0,
    this.ballsBowled = 0,
    this.maidens = 0,
    this.runsConceded = 0,
    this.wickets = 0,
    this.threeW = 0,
    this.fiveW = 0,
    this.bestBowlWkts = -1,
    this.bestBowlRuns = 0,
    this.recentBowl = const [],
    this.potmCount = 0,
  });

  int get dismissals => batInnings - notOuts;
  double get batAvg =>
      dismissals > 0 ? runs / dismissals : (runs > 0 ? runs.toDouble() : 0.0);
  double get batSr => ballsFaced > 0 ? (runs / ballsFaced) * 100.0 : 0.0;
  String get hsText =>
      highScore < 0 ? '-' : '$highScore${highScoreNotOut ? '*' : ''}';

  String get oversText => '${ballsBowled ~/ 6}.${ballsBowled % 6}';
  double get bowlEco =>
      ballsBowled > 0 ? (runsConceded * 6.0) / ballsBowled : 0.0;
  double get bowlAvg => wickets > 0 ? runsConceded / wickets : 0.0;
  double get bowlSr => wickets > 0 ? ballsBowled / wickets : 0.0;
  String get bbiText => bestBowlWkts < 0 ? '-' : '$bestBowlWkts/$bestBowlRuns';
}

class _ArrivalPlayerBundle {
  final Player player;
  final String teamShort;
  final String roleTag;
  final _RankBadgeInfo? primaryRank;
  final _RankBadgeInfo? allRounderRank;
  final int hofHonorsCount;
  final List<_ArrivalStatBucket> buckets;

  const _ArrivalPlayerBundle({
    required this.player,
    required this.teamShort,
    required this.roleTag,
    this.primaryRank,
    this.allRounderRank,
    this.hofHonorsCount = 0,
    required this.buckets,
  });

  bool get isFormatDebut => buckets.isNotEmpty && buckets.first.matches == 0;
}

class _ArrivalStatsLoader {
  static Future<_ArrivalPlayerBundle?> load({
    required int playerId,
    required int councilId,
    required int editionId,
    required CricketFormat format,
    required MatchStage matchStage,
    required int opponentTeamId,
    required String opponentShort,
    required String teamShort,
    required String roleTag,
    required bool isBowlingMode,
  }) async {
    final player = await DatabaseHelper.instance.getPlayerById(playerId);
    if (player == null) return null;

    final db = await DatabaseHelper.instance.database;

    // 1. Live Council ICC Rankings for this format
    Future<_RankBadgeInfo?> fetchRank(String category, String label) async {
      final selfRows = await db.query(
        'council_ratings',
        columns: ['rating'],
        where:
            'council_id = ? AND format = ? AND category = ? AND entity_id = ?',
        whereArgs: [councilId, format.name, category, playerId],
        limit: 1,
      );
      if (selfRows.isEmpty) return null;
      final rating = (selfRows.first['rating'] as num?)?.toDouble() ?? 0.0;
      if (rating <= 0) return null;

      final higherRows = await db.rawQuery(
        '''
        SELECT COUNT(*) + 1 AS rank_pos
        FROM council_ratings
        WHERE council_id = ? AND format = ? AND category = ? AND rating > ?
      ''',
        [councilId, format.name, category, rating],
      );
      final rankPos = (higherRows.first['rank_pos'] as num?)?.toInt() ?? 1;
      return _RankBadgeInfo(label: label, rank: rankPos, rating: rating);
    }

    final primaryCategory = isBowlingMode ? 'bowling' : 'batting';
    final primaryLabel = isBowlingMode
        ? '${format.label} BOWLER'
        : '${format.label} BATTER';
    final primaryRank = await fetchRank(primaryCategory, primaryLabel);
    final arRank = await fetchRank(
      'all_rounder',
      '${format.label} ALL-ROUNDER',
    );

    final hofRows = await db.rawQuery(
      "SELECT COUNT(*) AS cnt FROM awards WHERE council_id = ? AND recipient_type = 'player' AND recipient_id = ?",
      [councilId, playerId],
    );
    final hofCount = (hofRows.first['cnt'] as num?)?.toInt() ?? 0;

    // 2. Helper to aggregate a scoped stat bucket
    Future<_ArrivalStatBucket> loadBucket({
      required String tabLabel,
      required String emptyLabel,
      required String extraWhere,
      required List<Object?> extraArgs,
    }) async {
      final rows = await db.rawQuery(
        '''
        SELECT mps.match_id, mps.did_bat, mps.runs_scored, mps.balls_faced,
               mps.fours, mps.sixes, mps.is_not_out,
               mps.balls_bowled, mps.maidens, mps.runs_conceded, mps.wickets_taken,
               m.potm_player_id
        FROM match_player_stats mps
        INNER JOIN matches m ON mps.match_id = m.id
        INNER JOIN tournament_editions te ON m.edition_id = te.id
        INNER JOIN competitions comp ON te.competition_id = comp.id
        WHERE mps.player_id = ?
          AND m.status IN ('completed', 'abandoned')
          $extraWhere
        ORDER BY COALESCE(m.completed_at, m.created_at) DESC, m.id DESC
      ''',
        [playerId, ...extraArgs],
      );

      final Set<int> matchIds = {};
      int batInn = 0;
      int notOuts = 0;
      int runs = 0;
      int ballsF = 0;
      int fours = 0;
      int sixes = 0;
      int fifties = 0;
      int hundreds = 0;
      int highScore = -1;
      bool hsNotOut = false;
      int hsBalls = 0;
      final List<String> recentBat = [];

      int bowlInn = 0;
      int ballsB = 0;
      int maidens = 0;
      int runsC = 0;
      int wickets = 0;
      int threeW = 0;
      int fiveW = 0;
      int bestWkts = -1;
      int bestRuns = 9999;
      final List<String> recentBowl = [];

      int potms = 0;

      for (final r in rows) {
        final mid = (r['match_id'] as num).toInt();
        final isNewMatch = matchIds.add(mid);
        final potmId = (r['potm_player_id'] as num?)?.toInt();
        if (isNewMatch && potmId != null && potmId == playerId) {
          potms++;
        }

        final didBat = ((r['did_bat'] as num?)?.toInt() ?? 0) == 1;
        final rRuns = (r['runs_scored'] as num?)?.toInt() ?? 0;
        final rBallsF = (r['balls_faced'] as num?)?.toInt() ?? 0;
        final rFours = (r['fours'] as num?)?.toInt() ?? 0;
        final rSixes = (r['sixes'] as num?)?.toInt() ?? 0;
        final isNotOut = ((r['is_not_out'] as num?)?.toInt() ?? 0) == 1;

        if (didBat) {
          batInn++;
          if (isNotOut) notOuts++;
          runs += rRuns;
          ballsF += rBallsF;
          fours += rFours;
          sixes += rSixes;
          if (rRuns >= 50 && rRuns < 100) fifties++;
          if (rRuns >= 100) hundreds++;

          final betterHs =
              rRuns > highScore ||
              (rRuns == highScore && isNotOut && !hsNotOut) ||
              (rRuns == highScore && isNotOut == hsNotOut && rBallsF < hsBalls);
          if (betterHs) {
            highScore = rRuns;
            hsNotOut = isNotOut;
            hsBalls = rBallsF;
          }

          if (recentBat.length < 5) {
            recentBat.add('$rRuns${isNotOut ? '*' : ''}');
          }
        }

        final rBallsB = (r['balls_bowled'] as num?)?.toInt() ?? 0;
        final rMdns = (r['maidens'] as num?)?.toInt() ?? 0;
        final rRunsC = (r['runs_conceded'] as num?)?.toInt() ?? 0;
        final rWkts = (r['wickets_taken'] as num?)?.toInt() ?? 0;

        if (rBallsB > 0) {
          bowlInn++;
          ballsB += rBallsB;
          maidens += rMdns;
          runsC += rRunsC;
          wickets += rWkts;
          if (rWkts >= 3) threeW++;
          if (rWkts >= 5) fiveW++;

          if (rWkts > bestWkts || (rWkts == bestWkts && rRunsC < bestRuns)) {
            bestWkts = rWkts;
            bestRuns = rRunsC;
          }

          if (recentBowl.length < 5) {
            recentBowl.add('$rWkts/$rRunsC');
          }
        }
      }

      return _ArrivalStatBucket(
        tabLabel: tabLabel,
        emptyLabel: emptyLabel,
        matches: matchIds.length,
        batInnings: batInn,
        notOuts: notOuts,
        runs: runs,
        ballsFaced: ballsF,
        fours: fours,
        sixes: sixes,
        fifties: fifties,
        hundreds: hundreds,
        highScore: highScore,
        highScoreNotOut: hsNotOut,
        recentBat: recentBat,
        bowlInnings: bowlInn,
        ballsBowled: ballsB,
        maidens: maidens,
        runsConceded: runsC,
        wickets: wickets,
        threeW: threeW,
        fiveW: fiveW,
        bestBowlWkts: bestWkts,
        bestBowlRuns: bestWkts < 0 ? 0 : bestRuns,
        recentBowl: recentBowl,
        potmCount: potms,
      );
    }

    // Build Broadcast Context Tabs
    final buckets = <_ArrivalStatBucket>[];

    // 1. Format Career (Council-scoped to match ICC Rankings)
    buckets.add(
      await loadBucket(
        tabLabel: '${format.label} Career',
        emptyLabel:
            'Official ${format.label} debut in this council — career stats begin after this match.',
        extraWhere: 'AND comp.council_id = ? AND m.format = ?',
        extraArgs: [councilId, format.name],
      ),
    );

    // 2. Current Tournament Edition
    buckets.add(
      await loadBucket(
        tabLabel: 'This Tour',
        emptyLabel: 'First completed appearance in this tournament.',
        extraWhere: 'AND m.edition_id = ?',
        extraArgs: [editionId],
      ),
    );

    // 3. Stage-Specific Relevant Stats (Final or Knockouts)
    if (matchStage == MatchStage.finalMatch) {
      buckets.add(
        await loadBucket(
          tabLabel: 'In Finals',
          emptyLabel: 'First ${format.label} Final appearance in this council.',
          extraWhere: "AND comp.council_id = ? AND m.format = ? AND m.match_stage = 'finalMatch'",
          extraArgs: [councilId, format.name],
        ),
      );
    } else if (matchStage.isKnockout) {
      buckets.add(
        await loadBucket(
          tabLabel: 'Knockouts',
          emptyLabel:
              'First ${format.label} Knockout appearance in this council.',
          extraWhere: "AND comp.council_id = ? AND m.format = ? AND m.match_stage IN ('knockout', 'qualifier', 'eliminator', 'quarterFinal', 'semiFinal', 'finalMatch')",
          extraArgs: [councilId, format.name],
        ),
      );
    }

    // 4. Head-to-Head vs Opposing Team
    buckets.add(
      await loadBucket(
        tabLabel: 'vs $opponentShort',
        emptyLabel:
            'First ${format.label} match against $opponentShort in this council.',
        extraWhere: 'AND comp.council_id = ? AND m.format = ? AND mps.opponent_team_id = ?',
        extraArgs: [councilId, format.name, opponentTeamId],
      ),
    );

    return _ArrivalPlayerBundle(
      player: player,
      teamShort: teamShort,
      roleTag: roleTag,
      primaryRank: primaryRank,
      allRounderRank: arRank,
      hofHonorsCount: hofCount,
      buckets: buckets,
    );
  }
}

/// Shows a TV broadcast-style Arrival Card for a single Batter or Bowler.
Future<void> showPlayerArrivalDialog({
  required BuildContext context,
  required int playerId,
  required int councilId,
  required int editionId,
  required CricketFormat format,
  required MatchStage matchStage,
  required String matchTitle,
  required int opponentTeamId,
  required String opponentShort,
  required String teamShort,
  required bool isBowlingMode,
  required bool isSuperOver,
  String? customBanner,
}) async {
  final bundle = await _ArrivalStatsLoader.load(
    playerId: playerId,
    councilId: councilId,
    editionId: editionId,
    format: format,
    matchStage: matchStage,
    opponentTeamId: opponentTeamId,
    opponentShort: opponentShort,
    teamShort: teamShort,
    roleTag: isBowlingMode ? 'BOWLER' : 'BATTER',
    isBowlingMode: isBowlingMode,
  );
  if (bundle == null || !context.mounted) return;

  final banner =
      customBanner ??
      (isBowlingMode
          ? (isSuperOver ? 'SUPER OVER BOWLER' : 'NEW BOWLER INTO THE ATTACK')
          : (isSuperOver ? 'SUPER OVER BATTER' : 'NEW BATTER AT THE CREASE'));

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PlayerArrivalDialog(
      bundles: [bundle],
      bannerTitle: banner,
      matchTitle: matchTitle,
      isBowlingMode: isBowlingMode,
      isSuperOver: isSuperOver,
    ),
  );
}

/// Shows a single unified TV broadcast-style Arrival Card for both Opening Batters
/// with a quick Striker / Non-Striker switcher and one OK button.
Future<void> showOpenersArrivalDialog({
  required BuildContext context,
  required int strikerId,
  required int nonStrikerId,
  required int councilId,
  required int editionId,
  required CricketFormat format,
  required MatchStage matchStage,
  required String matchTitle,
  required int opponentTeamId,
  required String opponentShort,
  required String teamShort,
  required bool isSuperOver,
}) async {
  final striker = await _ArrivalStatsLoader.load(
    playerId: strikerId,
    councilId: councilId,
    editionId: editionId,
    format: format,
    matchStage: matchStage,
    opponentTeamId: opponentTeamId,
    opponentShort: opponentShort,
    teamShort: teamShort,
    roleTag: 'STRIKER',
    isBowlingMode: false,
  );
  final nonStriker = await _ArrivalStatsLoader.load(
    playerId: nonStrikerId,
    councilId: councilId,
    editionId: editionId,
    format: format,
    matchStage: matchStage,
    opponentTeamId: opponentTeamId,
    opponentShort: opponentShort,
    teamShort: teamShort,
    roleTag: 'NON-STRIKER',
    isBowlingMode: false,
  );

  final list = <_ArrivalPlayerBundle>[
    if (striker != null) striker,
    if (nonStriker != null) nonStriker,
  ];
  if (list.isEmpty || !context.mounted) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PlayerArrivalDialog(
      bundles: list,
      bannerTitle: isSuperOver ? 'SUPER OVER OPENERS' : 'OPENERS AT THE CREASE',
      matchTitle: matchTitle,
      isBowlingMode: false,
      isSuperOver: isSuperOver,
    ),
  );
}

class _PlayerArrivalDialog extends StatefulWidget {
  final List<_ArrivalPlayerBundle> bundles;
  final String bannerTitle;
  final String matchTitle;
  final bool isBowlingMode;
  final bool isSuperOver;

  const _PlayerArrivalDialog({
    required this.bundles,
    required this.bannerTitle,
    required this.matchTitle,
    required this.isBowlingMode,
    required this.isSuperOver,
  });

  @override
  State<_PlayerArrivalDialog> createState() => _PlayerArrivalDialogState();
}

class _PlayerArrivalDialogState extends State<_PlayerArrivalDialog> {
  int _activePlayerIdx = 0;
  int _activeBucketIdx = 0;

  Widget _buildStatTile(String label, String value, {bool accent = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent
              ? AppColors.gold.withValues(alpha: 0.75)
              : AppColors.goldBorder.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent ? AppColors.gold : AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRankPill(_RankBadgeInfo info, {bool isPrimary = true}) {
    final accent = isPrimary ? AppColors.gold : AppColors.champagne;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isPrimary ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.75)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.workspace_premium, size: 13, color: accent),
          const SizedBox(width: 4),
          Text(
            '#${info.rank} ${info.label}  •  ${info.rating.toStringAsFixed(0)}',
            style: TextStyle(
              color: accent,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsBody(_ArrivalStatBucket bucket) {
    final hasRelevantData = widget.isBowlingMode
        ? bucket.bowlInnings > 0
        : bucket.batInnings > 0;

    if (bucket.matches == 0) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 14),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.goldBorder),
        ),
        child: Text(
          bucket.emptyLabel,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            height: 1.45,
          ),
        ),
      );
    }

    if (!hasRelevantData) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.goldBorder),
        ),
        child: Text(
          widget.isBowlingMode
              ? 'Played ${bucket.matches} match${bucket.matches == 1 ? '' : 'es'} in this scope without bowling yet.'
              : 'Played ${bucket.matches} match${bucket.matches == 1 ? '' : 'es'} in this scope without batting yet.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      );
    }

    if (widget.isBowlingMode) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 1.55,
            children: [
              _buildStatTile(
                'MAT / INN',
                '${bucket.matches}/${bucket.bowlInnings}',
              ),
              _buildStatTile('WICKETS', '${bucket.wickets}', accent: true),
              _buildStatTile('BBI', bucket.bbiText, accent: true),
              _buildStatTile('ECONOMY', bucket.bowlEco.toStringAsFixed(2)),
              _buildStatTile(
                'AVERAGE',
                bucket.wickets > 0 ? bucket.bowlAvg.toStringAsFixed(1) : '-',
              ),
              _buildStatTile(
                'STRIKE RATE',
                bucket.wickets > 0 ? bucket.bowlSr.toStringAsFixed(1) : '-',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.goldBorder.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _MiniFooterStat('Overs', bucket.oversText),
                _MiniFooterStat('Maidens', '${bucket.maidens}'),
                _MiniFooterStat('3W / 5W', '${bucket.threeW}/${bucket.fiveW}'),
                if (bucket.potmCount > 0)
                  _MiniFooterStat('POTM', '${bucket.potmCount}'),
              ],
            ),
          ),
          if (bucket.recentBowl.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildRecentStrip('RECENT SPELLS', bucket.recentBowl),
          ],
        ],
      );
    }

    // Batting Broadcast Layout
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: 1.55,
          children: [
            _buildStatTile(
              'MAT / INN',
              '${bucket.matches}/${bucket.batInnings}',
            ),
            _buildStatTile('RUNS', '${bucket.runs}', accent: true),
            _buildStatTile('HIGH SCORE', bucket.hsText, accent: true),
            _buildStatTile('AVERAGE', bucket.batAvg.toStringAsFixed(1)),
            _buildStatTile('STRIKE RATE', bucket.batSr.toStringAsFixed(1)),
            _buildStatTile(
              '50s / 100s',
              '${bucket.fifties}/${bucket.hundreds}',
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: AppColors.goldBorder.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _MiniFooterStat('4s', '${bucket.fours}'),
              _MiniFooterStat('6s', '${bucket.sixes}'),
              _MiniFooterStat('Not Outs', '${bucket.notOuts}'),
              if (bucket.potmCount > 0)
                _MiniFooterStat('POTM', '${bucket.potmCount}'),
            ],
          ),
        ),
        if (bucket.recentBat.isNotEmpty) ...[
          const SizedBox(height: 10),
          _buildRecentStrip('RECENT SCORES', bucket.recentBat),
        ],
      ],
    );
  }

  Widget _buildRecentStrip(String label, List<String> values) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 9.5,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: values.map((v) {
                return Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.goldBorder),
                  ),
                  child: Text(
                    v,
                    style: const TextStyle(
                      color: AppColors.champagne,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bundle = widget.bundles[_activePlayerIdx];
    final safeBucketIdx = _activeBucketIdx.clamp(0, bundle.buckets.length - 1);
    final activeBucket = bundle.buckets[safeBucketIdx];
    final p = bundle.player;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.0, -0.85),
            radius: 1.25,
            colors: [
              AppColors.gold.withValues(alpha: 0.22),
              AppColors.surface,
              const Color(0xFF0C0C0C),
            ],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.gold, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: AppColors.gold.withValues(alpha: 0.16),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Top TV Broadcast Lower-Third Strip
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.gold,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            widget.bannerTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.goldBorder),
                    ),
                    child: Text(
                      widget.matchTitle.toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.champagne,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),

              // Optional Striker / Non-Striker Switcher when Openers arrive
              if (widget.bundles.length > 1) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.goldBorder),
                  ),
                  child: Row(
                    children: widget.bundles.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final b = entry.value;
                      final selected = idx == _activePlayerIdx;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _activePlayerIdx = idx),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 7,
                              horizontal: 6,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.gold
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${b.roleTag}: ${b.player.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: selected
                                    ? Colors.black
                                    : AppColors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],

              const SizedBox(height: 14),

              // 2. Player Broadcast Identity Row
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.gold, width: 1.6),
                    ),
                    child: PlayerAvatar(
                      photoPath: p.photoPath,
                      jerseyNumber: p.jerseyNumber,
                      size: 58,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            if (bundle.isFormatDebut)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.gold,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'DEBUT',
                                  style: TextStyle(
                                    color: Colors.black,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${bundle.teamShort}  •  ${p.role.label}  •  ${p.battingStyleLabel}',
                          style: const TextStyle(
                            color: AppColors.champagne,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (bundle.hofHonorsCount > 0) ...[
                          const SizedBox(height: 3),
                          Text(
                            '${bundle.hofHonorsCount} Hall of Fame Honor${bundle.hofHonorsCount == 1 ? '' : 's'}',
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),

              // 3. Live Council ICC Rankings Strip
              if (bundle.primaryRank != null ||
                  bundle.allRounderRank != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (bundle.primaryRank != null)
                      _buildRankPill(bundle.primaryRank!, isPrimary: true),
                    if (bundle.allRounderRank != null)
                      _buildRankPill(bundle.allRounderRank!, isPrimary: false),
                  ],
                ),
              ],

              const SizedBox(height: 14),
              Divider(color: AppColors.gold.withValues(alpha: 0.22), height: 1),
              const SizedBox(height: 12),

              // 4. Context Toggles (Format Career | This Tour | In Finals/KO | vs OPP)
              SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: bundle.buckets.length,
                  separatorBuilder: (_, index) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final b = bundle.buckets[index];
                    final selected = index == safeBucketIdx;
                    return GestureDetector(
                      onTap: () => setState(() => _activeBucketIdx = index),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.gold
                              : AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? AppColors.gold
                                : AppColors.goldBorder,
                          ),
                        ),
                        child: Text(
                          b.tabLabel,
                          style: TextStyle(
                            color: selected
                                ? Colors.black
                                : AppColors.textPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 12),

              // 5. Dynamic Stats Grid & Recent Form
              _buildStatsBody(activeBucket),

              const SizedBox(height: 16),

              // 6. OK Button to Continue Match
              SizedBox(
                height: 46,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'OK  •  CONTINUE MATCH',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniFooterStat extends StatelessWidget {
  final String label;
  final String value;

  const _MiniFooterStat(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
