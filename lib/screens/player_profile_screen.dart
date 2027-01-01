import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/award.dart';
import '../widgets/award_plaque_card.dart';
import '../database/database_helper.dart';
import '../engine/stats_repository.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../theme/app_colors.dart';
import '../widgets/player_avatar.dart';
import 'edit_player_screen.dart';
import 'live_match_screen.dart';

class PlayerProfileScreen extends StatefulWidget {
  final int playerId;
  final int? initialCouncilId;
  final CricketFormat? initialFormat;

  const PlayerProfileScreen({
    super.key,
    required this.playerId,
    this.initialCouncilId,
    this.initialFormat,
  });

  @override
  State<PlayerProfileScreen> createState() => _PlayerProfileScreenState();
}

class _PlayerProfileScreenState extends State<PlayerProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  Player? _player;
  PlayerProfileFilterOptions _filterOptions =
      const PlayerProfileFilterOptions();
  List<PlayerRatingSnapshot> _ratings = [];
  List<AwardRecord> _frozenAwards = [];
  PlayerCareerSummary _career = const PlayerCareerSummary();

  // Active Filters
  PlayerScopeOption _selectedScope = const PlayerScopeOption(
    type: PlayerProfileScopeType.global,
    id: null,
    label: 'Global Career',
  );
  CricketFormat? _selectedFormat;
  int? _selectedYear;
  StatsStageFilter _selectedStage = StatsStageFilter.all;

  // Player-vs-Player Compare State
  List<PlayerPickerItem> _allOtherPlayers = [];
  PlayerPickerItem? _comparePlayer;
  PlayerCareerSummary? _compareCareer;
  bool _loadingCompare = false;

  bool _isLoading = true;
  bool _isReloadingCareer = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _selectedFormat = widget.initialFormat;
    _initProfile();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _initProfile() async {
    try {
      final player = await DatabaseHelper.instance.getPlayerById(
        widget.playerId,
      );
      if (player == null) {
        if (mounted) Navigator.pop(context);
        return;
      }

      final options = await StatsRepository.loadPlayerFilterOptions(
        widget.playerId,
      );
      final ratings = await StatsRepository.loadPlayerRatingSnapshots(
        widget.playerId,
      );
      final awards = await DatabaseHelper.instance.getAwardsByPlayer(
        widget.playerId,
      );
      final others = await StatsRepository.loadAllPlayersForCompare(
        excludePlayerId: widget.playerId,
      );

      final career = await StatsRepository.loadPlayerCareer(
        playerId: widget.playerId,
        scope: _selectedScope,
        format: _selectedFormat,
        year: _selectedYear,
        stageFilter: _selectedStage,
      );

      if (!mounted) return;
      setState(() {
        _player = player;
        _filterOptions = options;
        _ratings = ratings;
        _frozenAwards = awards;
        _allOtherPlayers = others;
        _career = career;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _reloadCareerAndCompare() async {
    setState(() => _isReloadingCareer = true);
    try {
      final career = await StatsRepository.loadPlayerCareer(
        playerId: widget.playerId,
        scope: _selectedScope,
        format: _selectedFormat,
        year: _selectedYear,
        stageFilter: _selectedStage,
      );

      PlayerCareerSummary? cmpCareer;
      if (_comparePlayer != null) {
        cmpCareer = await StatsRepository.loadPlayerCareer(
          playerId: _comparePlayer!.playerId,
          scope: _compareScopeForOpponent(),
          format: _selectedFormat,
          year: _selectedYear,
          stageFilter: _selectedStage,
        );
      }

      if (!mounted) return;
      setState(() {
        _career = career;
        if (_comparePlayer != null) _compareCareer = cmpCareer;
      });
    } finally {
      if (mounted) setState(() => _isReloadingCareer = false);
    }
  }

  /// For Team-scoped filter, compare the other player globally so cross-team comparisons work smoothly.
  PlayerScopeOption _compareScopeForOpponent() {
    if (_selectedScope.type == PlayerProfileScopeType.team) {
      return const PlayerScopeOption(
        type: PlayerProfileScopeType.global,
        id: null,
        label: 'Global Career',
      );
    }
    return _selectedScope;
  }

  Future<void> _selectComparePlayer(PlayerPickerItem item) async {
    setState(() {
      _comparePlayer = item;
      _loadingCompare = true;
    });
    try {
      final cmp = await StatsRepository.loadPlayerCareer(
        playerId: item.playerId,
        scope: _compareScopeForOpponent(),
        format: _selectedFormat,
        year: _selectedYear,
        stageFilter: _selectedStage,
      );
      if (mounted) setState(() => _compareCareer = cmp);
    } finally {
      if (mounted) setState(() => _loadingCompare = false);
    }
  }

  Future<void> _openEditPlayer() async {
    final p = _player;
    if (p == null) return;
    final res = await Navigator.push<dynamic>(
      context,
      MaterialPageRoute(builder: (_) => EditPlayerScreen(player: p)),
    );
    if (!mounted) return;
    if (res == 'deleted') {
      Navigator.pop(context, 'deleted');
    } else if (res is Player) {
      setState(() => _player = res);
    }
  }

  // ===========================================================================
  // TOP FILTER BAR (Scope | Format | Year | Stage)
  // ===========================================================================
  Widget _buildFilterChip<T>({
    required String label,
    required List<PopupMenuEntry<T>> items,
    required ValueChanged<T> onSelected,
    bool highlighted = false,
  }) {
    return PopupMenuButton<T>(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.goldBorder),
      ),
      onSelected: onSelected,
      itemBuilder: (_) => items,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: highlighted
              ? AppColors.gold.withValues(alpha: 0.18)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: highlighted ? AppColors.gold : AppColors.goldBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: highlighted ? AppColors.gold : AppColors.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 15,
              color: AppColors.gold,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    final scopes = _filterOptions.scopes.isEmpty
        ? [_selectedScope]
        : _filterOptions.scopes;

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.gold.withValues(alpha: 0.16)),
        ),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          // Scope Selector
          _buildFilterChip<String>(
            label: _selectedScope.label,
            highlighted: _selectedScope.type != PlayerProfileScopeType.global,
            items: scopes.map((sc) {
              final active = sc.key == _selectedScope.key;
              return PopupMenuItem<String>(
                value: sc.key,
                child: Text(
                  sc.label,
                  style: TextStyle(
                    color: active ? AppColors.gold : AppColors.textPrimary,
                    fontWeight: active ? FontWeight.bold : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
              );
            }).toList(),
            onSelected: (key) {
              final found = scopes.firstWhere((s) => s.key == key);
              if (found.key == _selectedScope.key) return;
              setState(() => _selectedScope = found);
              _reloadCareerAndCompare();
            },
          ),
          const SizedBox(width: 8),

          // Format Selector
          _buildFilterChip<String>(
            label: _selectedFormat?.label ?? 'All Formats',
            highlighted: _selectedFormat != null,
            items: [
              PopupMenuItem<String>(
                value: 'all',
                child: Text(
                  'All Formats',
                  style: TextStyle(
                    color: _selectedFormat == null
                        ? AppColors.gold
                        : AppColors.textPrimary,
                    fontWeight: _selectedFormat == null
                        ? FontWeight.bold
                        : FontWeight.w500,
                  ),
                ),
              ),
              ...CricketFormat.values.map((f) {
                final active = _selectedFormat == f;
                return PopupMenuItem<String>(
                  value: f.name,
                  child: Text(
                    f.label,
                    style: TextStyle(
                      color: active ? AppColors.gold : AppColors.textPrimary,
                      fontWeight: active ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                );
              }),
            ],
            onSelected: (val) {
              final next = val == 'all' ? null : CricketFormat.fromString(val);
              if (next == _selectedFormat) return;
              setState(() => _selectedFormat = next);
              _reloadCareerAndCompare();
            },
          ),
          const SizedBox(width: 8),

          // Year Selector
          _buildFilterChip<int>(
            label: _selectedYear == null ? 'All Time' : 'Year $_selectedYear',
            highlighted: _selectedYear != null,
            items: [
              PopupMenuItem<int>(
                value: -1,
                child: Text(
                  'All Time',
                  style: TextStyle(
                    color: _selectedYear == null
                        ? AppColors.gold
                        : AppColors.textPrimary,
                    fontWeight: _selectedYear == null
                        ? FontWeight.bold
                        : FontWeight.w500,
                  ),
                ),
              ),
              ..._filterOptions.years.map((y) {
                final active = _selectedYear == y;
                return PopupMenuItem<int>(
                  value: y,
                  child: Text(
                    'Year $y',
                    style: TextStyle(
                      color: active ? AppColors.gold : AppColors.textPrimary,
                      fontWeight: active ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                );
              }),
            ],
            onSelected: (val) {
              final next = val == -1 ? null : val;
              if (next == _selectedYear) return;
              setState(() => _selectedYear = next);
              _reloadCareerAndCompare();
            },
          ),
          const SizedBox(width: 8),

          // Stage Selector
          _buildFilterChip<StatsStageFilter>(
            label: _selectedStage.label,
            highlighted: _selectedStage != StatsStageFilter.all,
            items: StatsStageFilter.values.map((st) {
              final active = _selectedStage == st;
              return PopupMenuItem<StatsStageFilter>(
                value: st,
                child: Text(
                  st.label,
                  style: TextStyle(
                    color: active ? AppColors.gold : AppColors.textPrimary,
                    fontWeight: active ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              );
            }).toList(),
            onSelected: (st) {
              if (st == _selectedStage) return;
              setState(() => _selectedStage = st);
              _reloadCareerAndCompare();
            },
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 1: CAREER (Identity + ICC Ratings + Batting/Bowling/Fielding + Form)
  // ===========================================================================
  Widget _buildStatGridCard({
    required String title,
    required IconData icon,
    required List<_MetricTileData> items,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.gold, size: 18),
              const SizedBox(width: 8),
              Text(
                title.toUpperCase(),
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: AppColors.gold.withValues(alpha: 0.18), height: 1),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              childAspectRatio: 1.25,
              crossAxisSpacing: 6,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (context, index) {
              final item = items[index];
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: item.accent
                        ? AppColors.gold.withValues(alpha: 0.6)
                        : AppColors.goldBorder.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      item.value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: item.accent
                            ? AppColors.gold
                            : AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (item.subLabel != null && item.subLabel!.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        item.subLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.champagne,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCareerTab() {
    final p = _player!;
    final c = _career;

    // Pick relevant ICC rating snapshot (matches active council/format if available)
    List<PlayerRatingSnapshot> visibleRatings = _ratings.where((r) {
      if (_selectedFormat != null && r.format != _selectedFormat) return false;
      if (_selectedScope.type == PlayerProfileScopeType.council &&
          _selectedScope.id != null &&
          r.councilId != _selectedScope.id) {
        return false;
      }
      return r.hasAny;
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
      children: [
        // 1. Player Identity Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.gold.withValues(alpha: 0.14),
                AppColors.surface,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.gold, width: 1.2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PlayerAvatar(
                    photoPath: p.photoPath,
                    jerseyNumber: p.jerseyNumber,
                    size: 64,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'ID #${p.id}  •  ${p.role.label}  •  ${p.battingStyleLabel}',
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Jersey #${p.jerseyNumber}',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_filterOptions.teamsRepresented.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Teams: ${_filterOptions.teamsRepresented.join(', ')}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
              ],
              if (visibleRatings.isNotEmpty) ...[
                const SizedBox(height: 12),
                Divider(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  height: 1,
                ),
                const SizedBox(height: 10),
                ...() {
                  final Map<int, List<PlayerRatingSnapshot>> byCouncil = {};
                  for (final snap in visibleRatings) {
                    byCouncil.putIfAbsent(snap.councilId, () => []).add(snap);
                  }
                  final entries = byCouncil.entries.toList();
                  return entries.asMap().entries.map((mapEntry) {
                    final idx = mapEntry.key;
                    final snaps = mapEntry.value.value;
                    final councilName = snaps.first.councilName;
                    return Padding(
                      padding: EdgeInsets.only(top: idx == 0 ? 0 : 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (councilName.isNotEmpty) ...[
                            Text(
                              councilName.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.champagne,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: snaps.expand((snap) {
                              final pills = <Widget>[];
                              final prefix = '${snap.format.label} ';
                              if (snap.batRating > 0) {
                                pills.add(
                                  _buildRatingPill(
                                    '${prefix}BAT',
                                    snap.batRating.toStringAsFixed(0),
                                    'Peak ${snap.batPeak.toStringAsFixed(0)}',
                                  ),
                                );
                              }
                              if (snap.bowlRating > 0) {
                                pills.add(
                                  _buildRatingPill(
                                    '${prefix}BOWL',
                                    snap.bowlRating.toStringAsFixed(0),
                                    'Peak ${snap.bowlPeak.toStringAsFixed(0)}',
                                  ),
                                );
                              }
                              if (snap.arRating > 0) {
                                pills.add(
                                  _buildRatingPill(
                                    '${prefix}AR',
                                    snap.arRating.toStringAsFixed(0),
                                    'Peak ${snap.arPeak.toStringAsFixed(0)}',
                                  ),
                                );
                              }
                              return pills;
                            }).toList(),
                          ),
                        ],
                      ),
                    );
                  }).toList();
                }(),
              ],
            ],
          ),
        ),

        if (_isReloadingCareer)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (c.matches == 0)
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: const Text(
              'No finalized matches match the selected filters yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
            ),
          )
        else ...[
          const SizedBox(height: 14),

          // 2. Batting Career Sheet (16 Fields)
          _buildStatGridCard(
            title: 'Batting Career',
            icon: Icons.sports_cricket,
            items: [
              _MetricTileData('Matches', '${c.matches}'),
              _MetricTileData('Innings', '${c.batInnings}'),
              _MetricTileData('Not Outs', '${c.notOuts}'),
              _MetricTileData('Runs', '${c.runs}', accent: true),
              _MetricTileData(
                'HS',
                c.highScoreText,
                subLabel: c.highScore >= 0 && c.highScoreOpp.isNotEmpty
                    ? 'vs ${c.highScoreOpp}'
                    : null,
                accent: true,
              ),
              _MetricTileData('Average', c.batAvg.toStringAsFixed(2)),
              _MetricTileData('Strike Rate', c.batSr.toStringAsFixed(1)),
              _MetricTileData('Balls', '${c.ballsFaced}'),
              _MetricTileData('30+', '${c.thirties}'),
              _MetricTileData('50s', '${c.fifties}', accent: c.fifties > 0),
              _MetricTileData('100s', '${c.hundreds}', accent: c.hundreds > 0),
              _MetricTileData('Ducks', '${c.ducks}'),
              _MetricTileData('Fours', '${c.fours}'),
              _MetricTileData('Sixes', '${c.sixes}'),
              _MetricTileData('Bdry %', '${c.boundaryPct.toStringAsFixed(0)}%'),
              _MetricTileData('Dot %', '${c.dotFacedPct.toStringAsFixed(0)}%'),
            ],
          ),

          const SizedBox(height: 14),

          // 3. Bowling Career Sheet (16 Fields)
          _buildStatGridCard(
            title: 'Bowling Career',
            icon: Icons.sports_baseball_outlined,
            items: [
              _MetricTileData('Innings', '${c.bowlInnings}'),
              _MetricTileData('Overs', c.oversText),
              _MetricTileData('Maidens', '${c.maidens}'),
              _MetricTileData('Wickets', '${c.wickets}', accent: true),
              _MetricTileData(
                'BBI',
                c.bestBowlText,
                subLabel: c.bestBowlWkts >= 0 && c.bestBowlOpp.isNotEmpty
                    ? 'vs ${c.bestBowlOpp}'
                    : null,
                accent: true,
              ),
              _MetricTileData('Runs', '${c.runsConceded}'),
              _MetricTileData(
                'Average',
                c.wickets > 0 ? c.bowlAvg.toStringAsFixed(2) : '-',
              ),
              _MetricTileData(
                'Economy',
                c.ballsBowled > 0 ? c.bowlEco.toStringAsFixed(2) : '-',
              ),
              _MetricTileData(
                'Strike Rate',
                c.wickets > 0 ? c.bowlSr.toStringAsFixed(1) : '-',
              ),
              _MetricTileData('3W', '${c.threeW}'),
              _MetricTileData('4W', '${c.fourW}', accent: c.fourW > 0),
              _MetricTileData('5W', '${c.fiveW}', accent: c.fiveW > 0),
              _MetricTileData('Dots', '${c.dotsBowled}'),
              _MetricTileData('Dot %', '${c.dotBowledPct.toStringAsFixed(0)}%'),
              _MetricTileData('Wides', '${c.wides}'),
              _MetricTileData('No Balls', '${c.noBalls}'),
            ],
          ),

          const SizedBox(height: 14),

          // 4. Fielding & Honors Sheet
          _buildStatGridCard(
            title: 'Fielding & Impact',
            icon: Icons.workspace_premium_outlined,
            items: [
              _MetricTileData('Catches', '${c.catches}'),
              _MetricTileData('Stumpings', '${c.stumpings}'),
              _MetricTileData('Run Outs', '${c.runOuts}'),
              _MetricTileData('Total Dis', '${c.totalDismissals}'),
              _MetricTileData(
                'POTM',
                '${c.potmCount}',
                accent: c.potmCount > 0,
              ),
              _MetricTileData(
                'Titles',
                '${c.titlesWon}',
                accent: c.titlesWon > 0,
              ),
              _MetricTileData('Avg Rtg', c.avgMatchRating.toStringAsFixed(1)),
              _MetricTileData('Best Rtg', c.bestMatchRating.toStringAsFixed(0)),
            ],
          ),

          // 4B. Trophy Cabinet (Frozen Hall of Fame Honors)
          if (_frozenAwards.isNotEmpty) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'TROPHY CABINET (${_frozenAwards.length} HONORS)',
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            SizedBox(
              height: 178,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _frozenAwards.length,
                separatorBuilder: (_, index) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final aw = _frozenAwards[index];
                  return SizedBox(
                    width: 248,
                    child: AwardMiniPlaqueCard(
                      award: aw,
                      onTap: () {
                        showDialog(
                          context: context,
                          builder: (_) => Dialog(
                            backgroundColor: Colors.transparent,
                            insetPadding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 24,
                            ),
                            child: SingleChildScrollView(
                              child: AwardPlaqueCard(award: aw),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],

          // 5. Recent Form Strip (Last 5 Finalized Matches)
          if (c.recentForm.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'RECENT FORM (LAST 5 MATCHES)',
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: c.recentForm.length,
                separatorBuilder: (_, index) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final f = c.recentForm[index];
                  return InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => LiveMatchScreen(
                            matchId: f.matchId,
                            tournament: f.edition,
                            councilName: f.councilName,
                          ),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 126,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: f.isPotm
                              ? AppColors.gold
                              : AppColors.goldBorder,
                          width: f.isPotm ? 1.4 : 1.0,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'vs ${f.oppShort}',
                                style: const TextStyle(
                                  color: AppColors.gold,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (f.isPotm)
                                const Icon(
                                  Icons.workspace_premium,
                                  size: 15,
                                  color: AppColors.gold,
                                )
                              else
                                Text(
                                  f.formatLabel,
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 10,
                                  ),
                                ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bat: ${f.batSummary}',
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'Bowl: ${f.bowlSummary}',
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'Impact ${f.matchRating.toStringAsFixed(0)} pts',
                            style: const TextStyle(
                              color: AppColors.champagne,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildRatingPill(String title, String value, String sub) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$title ',
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.gold,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            ' ($sub)',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 9.5),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 2: INSIGHTS (Traits, Stage/Win Splits, Scoring Profile, Dismissals, Opponents)
  // ===========================================================================
  Widget _buildSplitCard(
    String title,
    PlayerSplitMetrics left,
    PlayerSplitMetrics right,
  ) {
    Widget col(PlayerSplitMetrics m, Color accent) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                m.label,
                style: TextStyle(
                  color: accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Matches: ${m.matches}',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Bat: ${m.runs}R • Avg ${m.batAvg.toStringAsFixed(1)} • SR ${m.batSr.toStringAsFixed(0)}',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Bowl: ${m.wickets}W • Eco ${m.ballsBowled > 0 ? m.bowlEco.toStringAsFixed(2) : '-'}',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Avg Rating: ${m.avgRating.toStringAsFixed(1)}',
                style: TextStyle(
                  color: accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: AppColors.gold,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              col(left, AppColors.gold),
              const SizedBox(width: 10),
              col(right, AppColors.silver),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInsightsTab() {
    if (_isReloadingCareer) {
      return const Center(child: CircularProgressIndicator());
    }
    final c = _career;
    final ins = c.insights;

    if (c.matches == 0) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'Play finalized matches under this filter to unlock detailed player insights.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
      children: [
        // 1. Player Strength / Trait Tags
        if (ins.traitTags.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'PLAYER TRAITS & PROFILE',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ins.traitTags.map((tag) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.gold),
                      ),
                      child: Text(
                        tag,
                        style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 2. Stage Split (Group/League vs Knockouts/Finals)
        _buildSplitCard(
          'Pressure & Stage Split',
          ins.groupStageSplit,
          ins.knockoutSplit,
        ),
        const SizedBox(height: 14),

        // 3. Result Impact Split (In Wins vs In Losses)
        _buildSplitCard(
          'Impact in Wins vs Losses',
          ins.winsSplit,
          ins.lossesSplit,
        ),
        const SizedBox(height: 14),

        // 4. Scoring & Discipline Profile
        if (c.runs > 0 || c.ballsBowled > 0) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SCORING & CONTROL PROFILE',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 12),
                if (c.runs > 0) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Boundaries ${ins.boundaryRunPct.toStringAsFixed(0)}%',
                        style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Running ${ins.runningRunPct.toStringAsFixed(0)}%',
                        style: const TextStyle(
                          color: AppColors.silver,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: SizedBox(
                      height: 12,
                      child: Row(
                        children: [
                          if (ins.boundaryRunPct > 0)
                            Expanded(
                              flex: math.max(1, ins.boundaryRunPct.round()),
                              child: Container(color: AppColors.gold),
                            ),
                          if (ins.runningRunPct > 0)
                            Expanded(
                              flex: math.max(1, ins.runningRunPct.round()),
                              child: Container(color: AppColors.silver),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Dot Ball % Faced: ${c.dotFacedPct.toStringAsFixed(1)}% (${c.dotsFaced}/${c.ballsFaced} balls)',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
                if (c.ballsBowled > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Dot Ball % Bowled: ${c.dotBowledPct.toStringAsFixed(1)}% (${c.dotsBowled}/${c.ballsBowled} balls)',
                    style: const TextStyle(
                      color: AppColors.champagne,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 5. Dismissal Breakdown
        if (ins.dismissals.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'DISMISSAL BREAKDOWN',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 10),
                ...ins.dismissals.map((d) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              d.label,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${d.count} (${d.pct.toStringAsFixed(0)}%)',
                              style: const TextStyle(
                                color: AppColors.gold,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: LinearProgressIndicator(
                            value: (d.pct / 100.0).clamp(0.0, 1.0),
                            minHeight: 7,
                            backgroundColor: AppColors.surfaceElevated,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.gold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 6. Best / Toughest Opponents & Breakdown Table
        if (ins.allOpponents.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'OPPONENT BREAKDOWN',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 10),
                if (ins.bestBatOpponent != null)
                  _buildHighlightNote(
                    'Favourite Batting Opponent',
                    'vs ${ins.bestBatOpponent!.teamName} — ${ins.bestBatOpponent!.runs} runs (Avg ${ins.bestBatOpponent!.batAvg.toStringAsFixed(1)}, SR ${ins.bestBatOpponent!.batSr.toStringAsFixed(0)})',
                  ),
                if (ins.toughestBatOpponent != null)
                  _buildHighlightNote(
                    'Toughest Batting Opponent',
                    'vs ${ins.toughestBatOpponent!.teamName} — ${ins.toughestBatOpponent!.runs} runs (Avg ${ins.toughestBatOpponent!.batAvg.toStringAsFixed(1)})',
                  ),
                if (ins.bestBowlOpponent != null)
                  _buildHighlightNote(
                    'Favourite Bowling Opponent',
                    'vs ${ins.bestBowlOpponent!.teamName} — ${ins.bestBowlOpponent!.wickets} wkts (Eco ${ins.bestBowlOpponent!.bowlEco.toStringAsFixed(2)})',
                  ),
                const SizedBox(height: 6),
                Divider(color: AppColors.gold.withValues(alpha: 0.18)),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Opponent',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      _OppCell('M', width: 28, isHeader: true),
                      _OppCell('Runs', width: 42, isHeader: true),
                      _OppCell('Avg', width: 40, isHeader: true),
                      _OppCell('Wkts', width: 38, isHeader: true),
                    ],
                  ),
                ),
                ...ins.allOpponents.map((o) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            o.teamName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        _OppCell('${o.matches}', width: 28),
                        _OppCell('${o.runs}', width: 42, color: AppColors.gold),
                        _OppCell(
                          o.batInnings > 0 ? o.batAvg.toStringAsFixed(1) : '-',
                          width: 40,
                        ),
                        _OppCell(
                          '${o.wickets}',
                          width: 38,
                          color: AppColors.champagne,
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildHighlightNote(String label, String detail) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.gold,
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            detail,
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 3: COMPARE (Global Player-vs-Player with Same-Council Filter)
  // ===========================================================================
  void _openComparePlayerPicker() {
    final searchController = TextEditingController();
    bool sameCouncilOnly = false;
    final IntSet myCouncils = {
      ..._filterOptions.councilIds,
      if (widget.initialCouncilId != null) widget.initialCouncilId!,
    };

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final query = searchController.text.trim().toLowerCase();
            final filtered = _allOtherPlayers.where((item) {
              if (sameCouncilOnly && myCouncils.isNotEmpty) {
                final sharesCouncil = item.councilIds.any(
                  (cid) => myCouncils.contains(cid),
                );
                if (!sharesCouncil) return false;
              }
              if (query.isEmpty) return true;
              return item.name.toLowerCase().contains(query) ||
                  '#${item.playerId}'.contains(query) ||
                  '${item.playerId}' == query ||
                  item.teamSummary.toLowerCase().contains(query);
            }).toList();

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.78,
              maxChildSize: 0.92,
              minChildSize: 0.5,
              builder: (context, scrollController) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Compare With Player',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (myCouncils.isNotEmpty)
                            GestureDetector(
                              onTap: () => setSheetState(
                                () => sameCouncilOnly = !sameCouncilOnly,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: sameCouncilOnly
                                      ? AppColors.gold
                                      : AppColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: sameCouncilOnly
                                        ? AppColors.gold
                                        : AppColors.goldBorder,
                                  ),
                                ),
                                child: Text(
                                  sameCouncilOnly
                                      ? 'Same Council ✓'
                                      : 'All Global',
                                  style: TextStyle(
                                    color: sameCouncilOnly
                                        ? Colors.black
                                        : AppColors.textPrimary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: searchController,
                        onChanged: (_) => setSheetState(() {}),
                        decoration: const InputDecoration(
                          hintText:
                              'Search by Name, Team, or Global ID (#1)...',
                          prefixIcon: Icon(Icons.search, color: AppColors.gold),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: filtered.isEmpty
                            ? const Center(
                                child: Text(
                                  'No matching players found.',
                                  style: TextStyle(color: AppColors.textMuted),
                                ),
                              )
                            : ListView.separated(
                                controller: scrollController,
                                itemCount: filtered.length,
                                separatorBuilder: (_, index) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final item = filtered[index];
                                  return InkWell(
                                    onTap: () {
                                      Navigator.pop(sheetCtx);
                                      _selectComparePlayer(item);
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.surfaceElevated,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: AppColors.goldBorder,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          PlayerAvatar(
                                            photoPath: item.photoPath,
                                            jerseyNumber: item.jerseyNumber,
                                            size: 38,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.name,
                                                  style: const TextStyle(
                                                    color:
                                                        AppColors.textPrimary,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                                Text(
                                                  'ID #${item.playerId} • ${item.role.label} • ${item.teamSummary}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: AppColors.textMuted,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(
                                            Icons.chevron_right,
                                            color: AppColors.gold,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    ).whenComplete(() {
      Future<void>.delayed(
        const Duration(milliseconds: 350),
        searchController.dispose,
      );
    });
  }

  Widget _buildCompareBarRow({
    required String label,
    required String leftText,
    required String rightText,
    required double leftVal,
    required double rightVal,
    bool lowerIsBetter = false,
  }) {
    final maxVal = math.max(math.max(leftVal, rightVal), 1.0);
    final leftFrac = (leftVal / maxVal).clamp(0.0, 1.0);
    final rightFrac = (rightVal / maxVal).clamp(0.0, 1.0);

    bool leftWins = false;
    bool rightWins = false;
    if (leftVal > 0 || rightVal > 0) {
      if (lowerIsBetter) {
        if (leftVal > 0 && (rightVal == 0 || leftVal <= rightVal)) {
          leftWins = true;
        }
        if (rightVal > 0 && (leftVal == 0 || rightVal <= leftVal)) {
          rightWins = true;
        }
      } else {
        leftWins = leftVal >= rightVal && leftVal > 0;
        rightWins = rightVal >= leftVal && rightVal > 0;
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: leftVal > 0 ? math.max(0.10, leftFrac) : 0.0,
                      child: Container(
                        height: 16,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppColors.gold.withValues(alpha: 0.4),
                              AppColors.gold,
                            ],
                          ),
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  constraints: const BoxConstraints(minWidth: 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: leftWins ? AppColors.gold : AppColors.goldBorder,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    leftText,
                    style: TextStyle(
                      color: leftWins ? AppColors.gold : AppColors.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 80,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: rightWins
                          ? AppColors.silver
                          : AppColors.goldBorder,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    rightText,
                    style: TextStyle(
                      color: rightWins
                          ? AppColors.silver
                          : AppColors.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: rightVal > 0
                          ? math.max(0.10, rightFrac)
                          : 0.0,
                      child: Container(
                        height: 16,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppColors.silver,
                              AppColors.silver.withValues(alpha: 0.4),
                            ],
                          ),
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompareTab() {
    final p1 = _player!;
    final p2 = _comparePlayer;
    final c1 = _career;
    final c2 = _compareCareer;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
      children: [
        // Head-to-Head Player Header & Picker
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.goldBorder),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    PlayerAvatar(
                      photoPath: p1.photoPath,
                      jerseyNumber: p1.jerseyNumber,
                      size: 52,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      p1.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      p1.role.label,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'VS',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: _allOtherPlayers.isEmpty
                      ? null
                      : _openComparePlayerPicker,
                  child: Column(
                    children: [
                      if (p2 == null)
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceElevated,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.gold,
                              width: 1.5,
                            ),
                          ),
                          child: const Icon(
                            Icons.person_search,
                            color: AppColors.gold,
                            size: 26,
                          ),
                        )
                      else
                        PlayerAvatar(
                          photoPath: p2.photoPath,
                          jerseyNumber: p2.jerseyNumber,
                          size: 52,
                        ),
                      const SizedBox(height: 6),
                      Text(
                        p2?.name ?? 'Pick Player',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p2 != null ? AppColors.silver : AppColors.gold,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        p2 != null ? 'Tap to change' : 'Global search',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        if (p2 == null)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Column(
              children: [
                const Text(
                  'Select any player across your universe to compare Batting, Bowling, Fielding & Impact head-to-head.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _allOtherPlayers.isEmpty
                      ? null
                      : _openComparePlayerPicker,
                  icon: const Icon(Icons.compare_arrows_rounded),
                  label: const Text(
                    'Select Player to Compare',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (_loadingCompare || _isReloadingCareer || c2 == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          Container(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'BATTING COMPARISON',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 8),
                _buildCompareBarRow(
                  label: 'Matches',
                  leftText: '${c1.matches}',
                  rightText: '${c2.matches}',
                  leftVal: c1.matches.toDouble(),
                  rightVal: c2.matches.toDouble(),
                ),
                _buildCompareBarRow(
                  label: 'Runs',
                  leftText: '${c1.runs}',
                  rightText: '${c2.runs}',
                  leftVal: c1.runs.toDouble(),
                  rightVal: c2.runs.toDouble(),
                ),
                _buildCompareBarRow(
                  label: 'High Score',
                  leftText: c1.highScoreText,
                  rightText: c2.highScoreText,
                  leftVal: math.max(0, c1.highScore).toDouble(),
                  rightVal: math.max(0, c2.highScore).toDouble(),
                ),
                _buildCompareBarRow(
                  label: 'Bat Avg',
                  leftText: c1.batAvg.toStringAsFixed(1),
                  rightText: c2.batAvg.toStringAsFixed(1),
                  leftVal: c1.batAvg,
                  rightVal: c2.batAvg,
                ),
                _buildCompareBarRow(
                  label: 'Strike Rate',
                  leftText: c1.batSr.toStringAsFixed(1),
                  rightText: c2.batSr.toStringAsFixed(1),
                  leftVal: c1.batSr,
                  rightVal: c2.batSr,
                ),
                _buildCompareBarRow(
                  label: '50s / 100s',
                  leftText: '${c1.fifties}/${c1.hundreds}',
                  rightText: '${c2.fifties}/${c2.hundreds}',
                  leftVal: (c1.fifties + c1.hundreds * 2).toDouble(),
                  rightVal: (c2.fifties + c2.hundreds * 2).toDouble(),
                ),
                _buildCompareBarRow(
                  label: 'Sixes',
                  leftText: '${c1.sixes}',
                  rightText: '${c2.sixes}',
                  leftVal: c1.sixes.toDouble(),
                  rightVal: c2.sixes.toDouble(),
                ),

                const SizedBox(height: 12),
                Divider(color: AppColors.gold.withValues(alpha: 0.18)),
                const SizedBox(height: 8),

                const Text(
                  'BOWLING, FIELDING & IMPACT',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 8),
                _buildCompareBarRow(
                  label: 'Wickets',
                  leftText: '${c1.wickets}',
                  rightText: '${c2.wickets}',
                  leftVal: c1.wickets.toDouble(),
                  rightVal: c2.wickets.toDouble(),
                ),
                _buildCompareBarRow(
                  label: 'Bowl Avg',
                  leftText: c1.wickets > 0
                      ? c1.bowlAvg.toStringAsFixed(1)
                      : '-',
                  rightText: c2.wickets > 0
                      ? c2.bowlAvg.toStringAsFixed(1)
                      : '-',
                  leftVal: c1.bowlAvg,
                  rightVal: c2.bowlAvg,
                  lowerIsBetter: true,
                ),
                _buildCompareBarRow(
                  label: 'Economy',
                  leftText: c1.ballsBowled > 0
                      ? c1.bowlEco.toStringAsFixed(2)
                      : '-',
                  rightText: c2.ballsBowled > 0
                      ? c2.bowlEco.toStringAsFixed(2)
                      : '-',
                  leftVal: c1.bowlEco,
                  rightVal: c2.bowlEco,
                  lowerIsBetter: true,
                ),
                _buildCompareBarRow(
                  label: 'Field Dis',
                  leftText: '${c1.totalDismissals}',
                  rightText: '${c2.totalDismissals}',
                  leftVal: c1.totalDismissals.toDouble(),
                  rightVal: c2.totalDismissals.toDouble(),
                ),
                _buildCompareBarRow(
                  label: 'POTM',
                  leftText: '${c1.potmCount}',
                  rightText: '${c2.potmCount}',
                  leftVal: c1.potmCount.toDouble(),
                  rightVal: c2.potmCount.toDouble(),
                ),
                _buildCompareBarRow(
                  label: 'Avg Rating',
                  leftText: c1.avgMatchRating.toStringAsFixed(1),
                  rightText: c2.avgMatchRating.toStringAsFixed(1),
                  leftVal: math.max(0.0, c1.avgMatchRating),
                  rightVal: math.max(0.0, c2.avgMatchRating),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _player?.name ?? 'Player Profile',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_player != null)
            IconButton(
              onPressed: _openEditPlayer,
              icon: const Icon(Icons.edit_outlined, color: AppColors.gold),
              tooltip: 'Edit Player',
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.gold,
          indicatorWeight: 2.5,
          labelColor: AppColors.gold,
          unselectedLabelColor: AppColors.textMuted,
          dividerColor: AppColors.goldBorder,
          labelStyle: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
          tabs: const [
            Tab(text: 'CAREER'),
            Tab(text: 'INSIGHTS'),
            Tab(text: 'COMPARE'),
          ],
        ),
      ),
      body: _isLoading || _player == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildFilterBar(),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildCareerTab(),
                      _buildInsightsTab(),
                      _buildCompareTab(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _MetricTileData {
  final String label;
  final String value;
  final String? subLabel;
  final bool accent;

  const _MetricTileData(
    this.label,
    this.value, {
    this.subLabel,
    this.accent = false,
  });
}

class _OppCell extends StatelessWidget {
  final String text;
  final double width;
  final bool isHeader;
  final Color? color;

  const _OppCell(
    this.text, {
    required this.width,
    this.isHeader = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color:
              color ?? (isHeader ? AppColors.textMuted : AppColors.textPrimary),
          fontSize: isHeader ? 10.5 : 11.5,
          fontWeight: isHeader || color != null
              ? FontWeight.bold
              : FontWeight.w500,
        ),
      ),
    );
  }
}
