import 'package:material_ui/material_ui.dart';

import 'player_profile_screen.dart';
import '../database/database_helper.dart';
import '../engine/stats_repository.dart';
import '../models/council.dart';
import '../models/match.dart';
import '../models/team.dart';
import '../theme/app_colors.dart';
import '../widgets/side_scroll_stats_view.dart';
import 'team_detail_screen.dart';

class CouncilStatsScreen extends StatefulWidget {
  final Council council;

  const CouncilStatsScreen({super.key, required this.council});

  @override
  State<CouncilStatsScreen> createState() => _CouncilStatsScreenState();
}

class _CouncilStatsScreenState extends State<CouncilStatsScreen> {
  bool _isTeamMode = false; // Default: Player Stats (toggleable to Team)
  CricketFormat _selectedFormat = CricketFormat.t20;
  int? _selectedYear; // null = All Time
  StatsStageFilter _stageFilter = StatsStageFilter.all;

  List<int> _availableYears = [];
  List<Team> _councilTeams = [];
  List<StatLeaderboard> _leaderboards = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initScreen();
  }

  Future<void> _initScreen() async {
    try {
      final currentYear = await DatabaseHelper.instance.getCurrentYear();
      final startYear = widget.council.foundedYear <= currentYear
          ? widget.council.foundedYear
          : currentYear;
      final years = <int>[];
      for (int y = currentYear; y >= startYear; y--) {
        years.add(y);
      }

      final teams = widget.council.id != null
          ? await DatabaseHelper.instance.getTeamsByCouncil(widget.council.id!)
          : <Team>[];

      if (!mounted) return;
      _availableYears = years;
      _councilTeams = teams;
      await _loadLeaderboards();
    } catch (e, st) {
      debugPrint('CouncilStatsScreen._initScreen error: $e\n$st');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadLeaderboards() async {
    if (widget.council.id == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final filter = StatsFilter(
        scope: StatsScope.council,
        councilId: widget.council.id,
        format: _selectedFormat,
        year: _selectedYear,
        stageFilter: _stageFilter,
      );

      final boards = _isTeamMode
          ? await StatsRepository.loadTeamLeaderboards(filter)
          : await StatsRepository.loadPlayerLeaderboards(filter);

      if (!mounted) return;
      setState(() => _leaderboards = boards);
    } catch (e, st) {
      debugPrint('CouncilStatsScreen._loadLeaderboards error: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to load stats: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onEntryTap(StatEntry entry) async {
    if (entry.isTeam) {
      final found = _councilTeams.where((t) => t.id == entry.entityId);
      if (found.isNotEmpty) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TeamDetailScreen(team: found.first),
          ),
        );
        _loadLeaderboards();
      }
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerProfileScreen(
          playerId: entry.entityId,
          initialCouncilId: widget.council.id,
          initialFormat: _selectedFormat,
        ),
      ),
    );
    _loadLeaderboards();
  }

  Widget _buildModeButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.gold : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildFormatButton(CricketFormat format) {
    final selected = _selectedFormat == format;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_selectedFormat == format) return;
          setState(() => _selectedFormat = format);
          _loadLeaderboards();
        },
        child: Container(
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.gold : AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected ? AppColors.gold : AppColors.goldBorder,
            ),
          ),
          child: Text(
            format.label,
            style: TextStyle(
              color: selected ? Colors.black : AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopControls() {
    final isAllTime = _selectedYear == null;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Left: Stacked Team / Player Switcher (matches wireframe)
              Container(
                width: 86,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: Column(
                  children: [
                    _buildModeButton(
                      label: 'Team',
                      selected: _isTeamMode,
                      onTap: () {
                        if (_isTeamMode) return;
                        setState(() => _isTeamMode = true);
                        _loadLeaderboards();
                      },
                    ),
                    const SizedBox(height: 4),
                    _buildModeButton(
                      label: 'Player',
                      selected: !_isTeamMode,
                      onTap: () {
                        if (!_isTeamMode) return;
                        setState(() => _isTeamMode = false);
                        _loadLeaderboards();
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 10),

              // Right: Row 1 (T20 | ODI | Test) + Row 2 (All Time | Year Dropdown)
              Expanded(
                child: Column(
                  children: [
                    Row(
                      children: [
                        _buildFormatButton(CricketFormat.t20),
                        const SizedBox(width: 6),
                        _buildFormatButton(CricketFormat.odi),
                        const SizedBox(width: 6),
                        _buildFormatButton(CricketFormat.test),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              if (isAllTime) return;
                              setState(() => _selectedYear = null);
                              _loadLeaderboards();
                            },
                            child: Container(
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isAllTime
                                    ? AppColors.gold
                                    : AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: isAllTime
                                      ? AppColors.gold
                                      : AppColors.goldBorder,
                                ),
                              ),
                              child: Text(
                                'All Time',
                                style: TextStyle(
                                  color: isAllTime
                                      ? Colors.black
                                      : AppColors.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: PopupMenuButton<int>(
                            color: AppColors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(
                                color: AppColors.goldBorder,
                              ),
                            ),
                            onSelected: (year) {
                              if (_selectedYear == year) return;
                              setState(() => _selectedYear = year);
                              _loadLeaderboards();
                            },
                            itemBuilder: (context) {
                              return _availableYears.map((y) {
                                final active = _selectedYear == y;
                                return PopupMenuItem<int>(
                                  value: y,
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Year $y',
                                        style: TextStyle(
                                          color: active
                                              ? AppColors.gold
                                              : AppColors.textPrimary,
                                          fontWeight: active
                                              ? FontWeight.bold
                                              : FontWeight.w500,
                                        ),
                                      ),
                                      if (active)
                                        const Icon(
                                          Icons.check,
                                          color: AppColors.gold,
                                          size: 16,
                                        ),
                                    ],
                                  ),
                                );
                              }).toList();
                            },
                            child: Container(
                              height: 32,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              decoration: BoxDecoration(
                                color: !isAllTime
                                    ? AppColors.gold
                                    : AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: !isAllTime
                                      ? AppColors.gold
                                      : AppColors.goldBorder,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    isAllTime ? 'Year' : '$_selectedYear',
                                    style: TextStyle(
                                      color: !isAllTime
                                          ? Colors.black
                                          : AppColors.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 16,
                                    color: !isAllTime
                                        ? Colors.black
                                        : AppColors.gold,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Compact Stage Filter Strip
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: StatsStageFilter.values.length,
              separatorBuilder: (_, index) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final stage = StatsStageFilter.values[index];
                final selected = _stageFilter == stage;
                return GestureDetector(
                  onTap: () {
                    if (_stageFilter == stage) return;
                    setState(() => _stageFilter = stage);
                    _loadLeaderboards();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.gold.withValues(alpha: 0.18)
                          : AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected ? AppColors.gold : AppColors.goldBorder,
                      ),
                    ),
                    child: Text(
                      stage.label,
                      style: TextStyle(
                        color: selected ? AppColors.gold : AppColors.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scopeSubtitle = _selectedYear == null
        ? '${_selectedFormat.label} • All Time'
        : '${_selectedFormat.label} • Year $_selectedYear';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Council Stats',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            Text(
              '${widget.council.name}  •  $scopeSubtitle',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildTopControls(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : SideScrollStatsView(
                    key: ValueKey(
                      'council_stats_${_isTeamMode}_${_selectedFormat.name}_${_selectedYear ?? 'all'}_${_stageFilter.name}',
                    ),
                    leaderboards: _leaderboards,
                    onEntryTap: _onEntryTap,
                    emptyMessage: _selectedYear == null
                        ? 'No finalized ${_selectedFormat.label} matches in ${widget.council.name} yet.'
                        : 'No finalized ${_selectedFormat.label} matches recorded in $_selectedYear.',
                  ),
          ),
        ],
      ),
    );
  }
}
