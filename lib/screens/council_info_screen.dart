import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../database/database_helper.dart';
import '../engine/council_info_repository.dart';
import '../models/council.dart';
import '../models/match.dart';
import '../theme/app_colors.dart';
import '../widgets/player_avatar.dart';
import 'player_profile_screen.dart';
import 'team_detail_screen.dart';
import 'tournament_detail_screen.dart';

class CouncilInfoScreen extends StatefulWidget {
  final Council council;

  const CouncilInfoScreen({super.key, required this.council});

  @override
  State<CouncilInfoScreen> createState() => _CouncilInfoScreenState();
}

class _CouncilInfoScreenState extends State<CouncilInfoScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  CouncilInfoBundle _bundle = const CouncilInfoBundle();
  CricketFormat? _recordFormatFilter; // null = All Formats
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadInfo();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadInfo() async {
    if (widget.council.id == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final data = await CouncilInfoRepository.loadCouncilInfo(
        councilId: widget.council.id!,
        foundedYear: widget.council.foundedYear,
        formatFilter: _recordFormatFilter,
      );
      if (!mounted) return;
      setState(() => _bundle = data);
    } catch (e, st) {
      debugPrint('CouncilInfoScreen._loadInfo error: $e\n$st');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openRecordHolder(CouncilRecordItem rec) async {
    if (rec.isTeam) {
      final team = await DatabaseHelper.instance.getTeamById(rec.entityId);
      if (!mounted || team == null) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => TeamDetailScreen(team: team)),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PlayerProfileScreen(
            playerId: rec.entityId,
            initialCouncilId: widget.council.id,
            initialFormat: _recordFormatFilter,
          ),
        ),
      );
    }
    _loadInfo();
  }

  IconData _iconForKey(String key) => switch (key) {
    'team_high' || 'chase' => Icons.trending_up_rounded,
    'team_low' || 'defend' => Icons.shield_outlined,
    'margin_run' || 'margin_wkt' => Icons.bolt_rounded,
    'bat_hs' || 'career_runs' => Icons.sports_cricket,
    'bat_sr' || 'sixes' => Icons.local_fire_department,
    'impact' || 'potm' => Icons.workspace_premium,
    'bowl_bbi' || 'career_wkts' => Icons.sports_baseball,
    'bowl_eco' || 'maidens' => Icons.lock_outline,
    'fielding' => Icons.pan_tool_alt_outlined,
    'trophies' => Icons.emoji_events,
    _ => Icons.military_tech,
  };

  Widget _buildCouncilCrest() {
    final hasFile =
        widget.council.logoPath != null &&
        File(widget.council.logoPath!).existsSync();

    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasFile
          ? Image.file(
              File(widget.council.logoPath!),
              fit: BoxFit.cover,
              width: 72,
              height: 72,
            )
          : Text(
              widget.council.name.isNotEmpty
                  ? widget.council.name[0].toUpperCase()
                  : 'C',
              style: const TextStyle(
                color: AppColors.gold,
                fontSize: 30,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }

  Widget _buildTeamBadge(
    String? logoPath,
    String shortName, {
    double size = 40,
  }) {
    final hasFile = logoPath != null && File(logoPath).existsSync();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.gold, width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasFile
          ? Image.file(
              File(logoPath),
              fit: BoxFit.cover,
              width: size,
              height: size,
            )
          : Text(
              shortName.isNotEmpty ? shortName : 'TM',
              style: TextStyle(
                color: AppColors.gold,
                fontSize: size * 0.27,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }

  // ===========================================================================
  // TAB 1: OVERVIEW (Council Identity + Universe Counters + Recent Champions)
  // ===========================================================================
  Widget _buildOverviewTab() {
    final b = _bundle;
    final counters = <_CounterTile>[
      _CounterTile('Teams', '${b.totalTeams}', Icons.groups_outlined),
      _CounterTile('Players', '${b.totalPlayers}', Icons.person_outline),
      _CounterTile(
        'Tournaments',
        '${b.completedTournaments}',
        Icons.emoji_events_outlined,
        accent: b.completedTournaments > 0,
      ),
      _CounterTile(
        'Matches',
        '${b.totalMatches}',
        Icons.sports_cricket_outlined,
        accent: b.totalMatches > 0,
      ),
      _CounterTile('Total Runs', '${b.totalRuns}', Icons.bar_chart_rounded),
      _CounterTile(
        'Total Wickets',
        '${b.totalWickets}',
        Icons.sports_baseball_outlined,
      ),
      _CounterTile(
        'Total Sixes',
        '${b.totalSixes}',
        Icons.local_fire_department,
      ),
      _CounterTile('Total Fours', '${b.totalFours}', Icons.flash_on_outlined),
      _CounterTile(
        'HOF Honors',
        '${b.totalAwards}',
        Icons.workspace_premium_outlined,
        accent: b.totalAwards > 0,
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        // 1. Council Monument Header
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.gold.withValues(alpha: 0.16),
                AppColors.surface,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.gold, width: 1.3),
          ),
          child: Row(
            children: [
              _buildCouncilCrest(),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.council.name,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Established ${b.foundedYear}  •  Active Year ${b.currentYear}',
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${b.seasonsActive} Calendar Year${b.seasonsActive == 1 ? '' : 's'}  •  ${b.totalCompetitions} Competition Brand${b.totalCompetitions == 1 ? '' : 's'}${b.ongoingTournaments > 0 ? '  •  ${b.ongoingTournaments} Ongoing' : ''}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 2. Universe Counters Grid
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
                'COUNCIL UNIVERSE STATS',
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: counters.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 1.18,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemBuilder: (context, index) {
                  final item = counters[index];
                  return Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: item.accent
                            ? AppColors.gold.withValues(alpha: 0.65)
                            : AppColors.goldBorder.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          item.icon,
                          size: 16,
                          color: item.accent
                              ? AppColors.gold
                              : AppColors.champagne,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: item.accent
                                ? AppColors.gold
                                : AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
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
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),

        // 3. Recent Champions Preview
        if (b.championsRoll.isNotEmpty) ...[
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'RECENT CHAMPIONS',
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.9,
                ),
              ),
              GestureDetector(
                onTap: () => _tabController.animateTo(2),
                child: Text(
                  'View All (${b.championsRoll.length})',
                  style: const TextStyle(
                    color: AppColors.champagne,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...b.championsRoll.take(3).map(_buildRollCard),
        ],
      ],
    );
  }

  // ===========================================================================
  // TAB 2: ALL-TIME RECORDS WALL
  // ===========================================================================
  Widget _buildFormatPill(String label, CricketFormat? fmt) {
    final selected = _recordFormatFilter == fmt;
    return GestureDetector(
      onTap: () {
        if (_recordFormatFilter == fmt) return;
        setState(() => _recordFormatFilter = fmt);
        _loadInfo();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.gold : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.gold : AppColors.goldBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : AppColors.textPrimary,
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildRecordPlaque(CouncilRecordItem rec) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => _openRecordHolder(rec),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.gold.withValues(alpha: 0.13),
                AppColors.surface,
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.gold.withValues(alpha: 0.55),
              width: 1.1,
            ),
          ),
          child: Row(
            children: [
              rec.isTeam
                  ? _buildTeamBadge(rec.imagePath, rec.shortName, size: 44)
                  : PlayerAvatar(
                      photoPath: rec.imagePath,
                      jerseyNumber: rec.jerseyNumber,
                      size: 44,
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _iconForKey(rec.iconKey),
                          size: 13,
                          color: AppColors.gold,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            rec.title.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      rec.holderSub.isNotEmpty && !rec.isTeam
                          ? '${rec.holderName} (${rec.holderSub})'
                          : rec.holderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      rec.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.gold),
                ),
                child: Text(
                  rec.headline,
                  style: const TextStyle(
                    color: AppColors.gold,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecordSection(String title, List<CouncilRecordItem> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 10, left: 2),
          child: Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: AppColors.champagne,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
        ),
        ...items.map(_buildRecordPlaque),
      ],
    );
  }

  Widget _buildRecordsWallTab() {
    final b = _bundle;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: [
              _buildFormatPill('All', null),
              const SizedBox(width: 8),
              _buildFormatPill('T20', CricketFormat.t20),
              const SizedBox(width: 8),
              _buildFormatPill('ODI', CricketFormat.odi),
              const SizedBox(width: 8),
              _buildFormatPill('Test', CricketFormat.test),
            ],
          ),
        ),
        Expanded(
          child: !b.hasAnyRecords
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      'No records etched on the wall yet.\nComplete matches in this council to establish all-time records.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
                  children: [
                    _buildRecordSection('Team Records', b.teamRecords),
                    _buildRecordSection('Batting Records', b.battingRecords),
                    _buildRecordSection('Bowling Records', b.bowlingRecords),
                    _buildRecordSection(
                      'All-Time Milestones & Dynasties',
                      b.careerRecords,
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 3: CHAMPIONSHIP ROLL OF HONOUR
  // ===========================================================================
  Widget _buildRollCard(CouncilChampionRollItem item) {
    final ed = item.edition;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TournamentDetailScreen(
                tournament: ed,
                council: widget.council,
              ),
            ),
          );
          _loadInfo();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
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
            border: Border.all(color: AppColors.goldBorder, width: 1.2),
          ),
          child: Row(
            children: [
              _buildTeamBadge(
                item.winnerLogo,
                item.winnerShort.isNotEmpty ? item.winnerShort : 'WIN',
                size: 46,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${ed.name}  •  Season ${ed.seasonNumber}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.emoji_events,
                          size: 14,
                          color: AppColors.gold,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            ed.winnerTeamName ?? 'No Winner / Drawn',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Year ${ed.year}  •  ${item.matchesPlayed} Finalized Match${item.matchesPlayed == 1 ? '' : 'es'}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.gold),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRollOfHonourTab() {
    if (_bundle.championsRoll.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'No completed tournaments yet.\nFinish a tournament to etch its Champion onto the Roll of Honour.',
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

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      itemCount: _bundle.championsRoll.length,
      itemBuilder: (context, index) =>
          _buildRollCard(_bundle.championsRoll[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Council Info & Records',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            Text(
              widget.council.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.gold,
          indicatorWeight: 2.5,
          labelColor: AppColors.gold,
          unselectedLabelColor: AppColors.textMuted,
          dividerColor: AppColors.goldBorder,
          labelStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
          tabs: const [
            Tab(text: 'OVERVIEW'),
            Tab(text: 'RECORDS WALL'),
            Tab(text: 'CHAMPIONS'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildOverviewTab(),
                _buildRecordsWallTab(),
                _buildRollOfHonourTab(),
              ],
            ),
    );
  }
}

class _CounterTile {
  final String label;
  final String value;
  final IconData icon;
  final bool accent;

  const _CounterTile(this.label, this.value, this.icon, {this.accent = false});
}
