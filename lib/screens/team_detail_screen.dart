import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/media_storage.dart';
import 'player_profile_screen.dart';
import '../database/database_helper.dart';
import '../engine/stats_repository.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../theme/app_colors.dart';
import '../wheel/wheel_selector.dart';
import '../widgets/player_avatar.dart';
import '../widgets/side_scroll_stats_view.dart';
import '../widgets/team_comparison_widget.dart';
import 'edit_player_screen.dart';
import 'live_match_screen.dart';
import 'team_settings_screen.dart';
import 'tournament_detail_screen.dart';

class TeamDetailScreen extends StatefulWidget {
  final Team team;

  const TeamDetailScreen({super.key, required this.team});

  @override
  State<TeamDetailScreen> createState() => _TeamDetailScreenState();
}

class _TeamDetailScreenState extends State<TeamDetailScreen> {
  static const List<String> _tabs = [
    'Team Overview',
    'Players',
    'Matches',
    'Tournaments',
    'Statistics',
    'Compare',
  ];

  late Team _team;
  int _selectedTabIndex = 0;

  // Squad & Overview Data
  List<TeamPlayer> _squad = [];
  PlayerQuickStatsMap _playerQuickStats = {};
  List<CricketMatch> _scheduledMatches = [];
  TeamWinLossSummary _winLossRecent = const TeamWinLossSummary();
  TeamWinLossSummary _winLossAll = const TeamWinLossSummary();
  List<TeamTopPerformer> _topPerfRecent = [];
  List<TeamTopPerformer> _topPerfAll = [];

  // Matches & Tournaments Tabs
  List<TeamMatchHistoryItem> _matchHistory = [];
  List<TeamTournamentRecord> _tournamentRecords = [];

  // Statistics Tab
  CricketFormat? _statsFormat; // null = All Formats
  int? _statsYear; // null = All Time
  List<int> _availableYears = [];
  List<StatLeaderboard> _teamStatsBoards = [];
  bool _loadingTeamStats = false;

  // Compare Tab
  List<Team> _councilOpponents = [];
  Team? _selectedOpponent;
  bool _compareHeadToHead = false;
  CricketFormat? _compareFormat; // null = All Formats
  TeamComparisonData? _compareData;
  bool _loadingCompare = false;
  static const int _matchPageSize = 50;
  bool _matchesLoaded = false;
  bool _loadingMatches = false;
  bool _loadingMoreMatches = false;
  bool _hasMoreMatches = false;

  bool _tournamentsLoaded = false;
  bool _loadingTournaments = false;

  bool _statsLoaded = false;
  bool _compareLoaded = false;

  // Toggle states for Overview cards
  bool _winLossRecent20 = true;
  bool _topPerfRecent5 = true;

  @override
  void initState() {
    super.initState();
    _team = widget.team;
    _loadAllTeamData();
  }

  Future<void> _loadAllTeamData() async {
    if (_team.id == null) return;
    final teamId = _team.id!;

    try {
      final squad = await DatabaseHelper.instance.getTeamPlayers(teamId);
      final quickStats = await StatsRepository.loadTeamPlayerQuickStats(teamId);
      final scheduled = await DatabaseHelper.instance.getScheduledMatchesByTeam(
        teamId,
      );
      final wlRecent = await StatsRepository.loadTeamWinLoss(
        teamId,
        recentLimit: 20,
      );
      final wlAll = await StatsRepository.loadTeamWinLoss(teamId);
      final tpRecent = await StatsRepository.loadTeamTopPerformers(
        teamId,
        recentMatchesLimit: 5,
      );
      final tpAll = await StatsRepository.loadTeamTopPerformers(teamId);

      if (!mounted) return;
      setState(() {
        _squad = squad;
        _playerQuickStats = quickStats;
        _scheduledMatches = scheduled;
        _winLossRecent = wlRecent;
        _winLossAll = wlAll;
        _topPerfRecent = tpRecent;
        _topPerfAll = tpAll;
        // Mark secondary tabs stale so they refresh lazily when visited
        _matchesLoaded = false;
        _tournamentsLoaded = false;
        _statsLoaded = false;
        _compareLoaded = false;
      });

      // Immediately reload ONLY the currently visible secondary tab
      _ensureTabLoaded(_selectedTabIndex);
    } catch (_) {}
  }

  void _ensureTabLoaded(int index) {
    switch (index) {
      case 2:
        if (!_matchesLoaded && !_loadingMatches) {
          _loadTeamMatches(reset: true);
        }
        break;
      case 3:
        if (!_tournamentsLoaded && !_loadingTournaments) {
          _loadTeamTournaments();
        }
        break;
      case 4:
        if (!_statsLoaded && !_loadingTeamStats) {
          _reloadTeamStats(refreshYears: true);
        }
        break;
      case 5:
        if (!_compareLoaded && !_loadingCompare) {
          _loadCompareTab();
        }
        break;
    }
  }

  Future<void> _loadTeamMatches({required bool reset}) async {
    if (_team.id == null) return;
    if (reset) {
      setState(() => _loadingMatches = true);
    } else {
      if (_loadingMoreMatches || !_hasMoreMatches) return;
      setState(() => _loadingMoreMatches = true);
    }

    try {
      final offset = reset ? 0 : _matchHistory.length;
      final batch = await StatsRepository.loadTeamMatchHistory(
        _team.id!,
        limit: _matchPageSize,
        offset: offset,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _matchHistory = batch;
        } else {
          _matchHistory = [..._matchHistory, ...batch];
        }
        _hasMoreMatches = batch.length == _matchPageSize;
        _matchesLoaded = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _loadingMatches = false;
          _loadingMoreMatches = false;
        });
      }
    }
  }

  Future<void> _loadTeamTournaments() async {
    if (_team.id == null) return;
    setState(() => _loadingTournaments = true);
    try {
      final tournaments = await StatsRepository.loadTeamTournaments(_team.id!);
      if (!mounted) return;
      setState(() {
        _tournamentRecords = tournaments;
        _tournamentsLoaded = true;
      });
    } finally {
      if (mounted) setState(() => _loadingTournaments = false);
    }
  }

  Future<void> _reloadTeamStats({bool refreshYears = false}) async {
    if (_team.id == null) return;
    setState(() => _loadingTeamStats = true);
    try {
      if (refreshYears) {
        final years = await StatsRepository.loadTeamAvailableYears(_team.id!);
        _availableYears = years;
        if (_statsYear != null && !years.contains(_statsYear)) {
          _statsYear = null;
        }
      }
      final boards = await StatsRepository.loadPlayerLeaderboards(
        StatsFilter(
          scope: StatsScope.team,
          councilId: _team.councilId,
          teamId: _team.id,
          format: _statsFormat,
          year: _statsYear,
        ),
      );
      if (mounted) {
        setState(() {
          _teamStatsBoards = boards;
          _statsLoaded = true;
        });
      }
    } finally {
      if (mounted) setState(() => _loadingTeamStats = false);
    }
  }

  Future<void> _loadCompareTab() async {
    if (_team.id == null) return;
    setState(() => _loadingCompare = true);
    try {
      final councilTeams = await DatabaseHelper.instance.getTeamsByCouncil(
        _team.councilId,
      );
      final opponents = councilTeams.where((t) => t.id != _team.id).toList();
      Team? resolvedOpp = _selectedOpponent;
      if (resolvedOpp == null ||
          !opponents.any((o) => o.id == resolvedOpp?.id)) {
        resolvedOpp = opponents.isNotEmpty ? opponents.first : null;
      }

      TeamComparisonData? cmp;
      if (resolvedOpp != null && resolvedOpp.id != null) {
        cmp = await StatsRepository.loadTeamComparison(
          teamAId: _team.id!,
          teamAName: _team.name,
          teamAShort: _team.shortName,
          teamBId: resolvedOpp.id!,
          teamBName: resolvedOpp.name,
          teamBShort: resolvedOpp.shortName,
          headToHeadOnly: _compareHeadToHead,
          format: _compareFormat,
        );
      }

      if (!mounted) return;
      setState(() {
        _councilOpponents = opponents;
        _selectedOpponent = resolvedOpp;
        _compareData = cmp;
        _compareLoaded = true;
      });
    } finally {
      if (mounted) setState(() => _loadingCompare = false);
    }
  }

  Future<void> _reloadCompare() async {
    final opp = _selectedOpponent;
    if (_team.id == null || opp == null || opp.id == null) {
      setState(() => _compareData = null);
      return;
    }
    setState(() => _loadingCompare = true);
    try {
      final cmp = await StatsRepository.loadTeamComparison(
        teamAId: _team.id!,
        teamAName: _team.name,
        teamAShort: _team.shortName,
        teamBId: opp.id!,
        teamBName: opp.name,
        teamBShort: opp.shortName,
        headToHeadOnly: _compareHeadToHead,
        format: _compareFormat,
      );
      if (mounted) setState(() => _compareData = cmp);
    } finally {
      if (mounted) setState(() => _loadingCompare = false);
    }
  }

  String get _teamCode => '${_team.shortName.toLowerCase()}#${_team.id ?? 0}';

  String get _captainName {
    final match = _squad.where((tp) => tp.isCaptain);
    return match.isNotEmpty ? match.first.player.name : 'Not assigned';
  }

  String get _viceCaptainName {
    final match = _squad.where((tp) => tp.isViceCaptain);
    return match.isNotEmpty ? match.first.player.name : 'Not assigned';
  }

  Future<void> _openSettings() async {
    final result = await Navigator.push<dynamic>(
      context,
      MaterialPageRoute(builder: (_) => TeamSettingsScreen(team: _team)),
    );

    if (!mounted) return;
    if (result == 'deleted') {
      Navigator.pop(context, 'deleted');
    } else if (result is Team) {
      setState(() => _team = result);
      _loadAllTeamData();
    }
  }

  // ===========================================================================
  // ADD PLAYER BOTTOM SHEET (Create New OR Add by Global ID)
  // ===========================================================================
  void _openAddPlayerSheet() {
    bool isCreateNew = true;
    final nameController = TextEditingController();
    final jerseyController = TextEditingController();
    final idController = TextEditingController();
    PlayerRole selectedRole = PlayerRole.batsman;
    BatterRole selectedStyle = BatterRole.balanced;
    String? pickedPhotoPath;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final isPureBowler = selectedRole == PlayerRole.bowler;

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Add Player',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppColors.gold,
                          ),
                        ),
                        _buildSegmentedToggle(
                          leftLabel: 'Create New',
                          rightLabel: 'Add by ID',
                          isLeftSelected: isCreateNew,
                          onChanged: (val) => setSheetState(() {
                            isCreateNew = val;
                            errorMsg = null;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    if (isCreateNew) ...[
                      Center(
                        child: GestureDetector(
                          onTap: () async {
                            final picker = ImagePicker();
                            final image = await picker.pickImage(
                              source: ImageSource.gallery,
                            );
                            if (image != null) {
                              final saved =
                                  await MediaStorage.persistPickedImage(
                                    image.path,
                                    prefix: 'player',
                                  );
                              if (saved != null) {
                                setSheetState(() => pickedPhotoPath = saved);
                              }
                            }
                          },
                          child: Container(
                            width: 78,
                            height: 78,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceElevated,
                              shape: BoxShape.circle,
                              border: pickedPhotoPath != null
                                  ? null
                                  : Border.all(
                                      color: AppColors.gold,
                                      width: 1.5,
                                    ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: pickedPhotoPath != null
                                ? Image.file(
                                    File(pickedPhotoPath!),
                                    fit: BoxFit.cover,
                                  )
                                : const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.add_a_photo_outlined,
                                        size: 24,
                                        color: AppColors.gold,
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'Photo',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: AppColors.gold,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      TextField(
                        controller: nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Player Name',
                          hintText: 'e.g. Virat Kohli',
                        ),
                      ),
                      const SizedBox(height: 12),

                      TextField(
                        controller: jerseyController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Jersey Number',
                          hintText: 'e.g. 18',
                        ),
                      ),
                      const SizedBox(height: 14),

                      const Text(
                        'Playing Role',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: PlayerRole.values.map((role) {
                          final selected = selectedRole == role;
                          return ChoiceChip(
                            label: Text(role.label),
                            selected: selected,
                            selectedColor: AppColors.gold,
                            backgroundColor: AppColors.surfaceElevated,
                            labelStyle: TextStyle(
                              color: selected
                                  ? Colors.black
                                  : AppColors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            onSelected: (_) {
                              setSheetState(() {
                                selectedRole = role;
                                if (role == PlayerRole.bowler) {
                                  selectedStyle = BatterRole.bowler;
                                } else if (selectedStyle == BatterRole.bowler) {
                                  selectedStyle = BatterRole.balanced;
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),

                      const Text(
                        'Batting Style (Wheel Engine)',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (isPureBowler)
                        const Text(
                          'Auto-locked to Bowler (Bowlers Batting wheel)',
                          style: TextStyle(color: AppColors.gold, fontSize: 12),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          children: [BatterRole.balanced, BatterRole.finisher]
                              .map((style) {
                                final selected = selectedStyle == style;
                                final label = style == BatterRole.balanced
                                    ? 'Balanced'
                                    : 'Finisher';
                                return ChoiceChip(
                                  label: Text(label),
                                  selected: selected,
                                  selectedColor: AppColors.gold,
                                  backgroundColor: AppColors.surfaceElevated,
                                  labelStyle: TextStyle(
                                    color: selected
                                        ? Colors.black
                                        : AppColors.textPrimary,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                  onSelected: (_) => setSheetState(
                                    () => selectedStyle = style,
                                  ),
                                );
                              })
                              .toList(),
                        ),
                      const SizedBox(height: 20),

                      ElevatedButton(
                        onPressed: () async {
                          final name = nameController.text.trim();
                          if (name.isEmpty || _team.id == null) return;

                          final jersey =
                              int.tryParse(jerseyController.text.trim()) ?? 0;

                          final created = await DatabaseHelper.instance
                              .createPlayer(
                                Player(
                                  name: name,
                                  role: selectedRole,
                                  battingStyle: selectedStyle,
                                  jerseyNumber: jersey,
                                  photoPath: pickedPhotoPath,
                                  createdAt: DateTime.now(),
                                ),
                              );

                          if (created.id != null) {
                            await DatabaseHelper.instance.addPlayerToTeam(
                              _team.id!,
                              created.id!,
                            );
                          }

                          if (context.mounted) Navigator.pop(context);
                          _loadAllTeamData();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text(
                          'Create & Add to Squad',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ] else ...[
                      TextField(
                        controller: idController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Global Player ID',
                          hintText: 'e.g. 1',
                        ),
                      ),
                      if (errorMsg != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          errorMsg!,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),

                      ElevatedButton(
                        onPressed: () async {
                          final pid = int.tryParse(idController.text.trim());
                          if (pid == null || _team.id == null) {
                            setSheetState(
                              () =>
                                  errorMsg = 'Enter a valid numeric Player ID.',
                            );
                            return;
                          }

                          final player = await DatabaseHelper.instance
                              .getPlayerById(pid);
                          if (player == null) {
                            setSheetState(
                              () => errorMsg = 'No player found with ID #$pid.',
                            );
                            return;
                          }

                          final added = await DatabaseHelper.instance
                              .addPlayerToTeam(_team.id!, pid);
                          if (!added) {
                            setSheetState(
                              () => errorMsg =
                                  '${player.name} is already in this squad.',
                            );
                            return;
                          }

                          if (context.mounted) Navigator.pop(context);
                          _loadAllTeamData();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text(
                          'Add Player to Squad',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        nameController.dispose();
        jerseyController.dispose();
        idController.dispose();
      });
    });
  }

  // ===========================================================================
  // PLAYER QUICK-ACTION CARD (Live Team-Scoped M / R / W)
  // ===========================================================================
  void _openPlayerQuickCard(TeamPlayer tp) {
    bool isC = tp.isCaptain;
    bool isVC = tp.isViceCaptain;
    bool isWK = tp.isWicketKeeper;
    final stats = _playerQuickStats[tp.player.id] ?? const PlayerQuickStats();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setCardState) {
            Widget roleToggleBtn({
              required String label,
              required bool active,
              required String column,
              required VoidCallback onLocalToggle,
            }) {
              return GestureDetector(
                onTap: () async {
                  if (_team.id == null || tp.player.id == null) return;
                  await DatabaseHelper.instance.toggleTeamRole(
                    teamId: _team.id!,
                    playerId: tp.player.id!,
                    column: column,
                    currentlyActive: active,
                  );
                  onLocalToggle();
                  _loadAllTeamData();
                },
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: active ? AppColors.gold : AppColors.surfaceElevated,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: active ? AppColors.gold : AppColors.goldBorder,
                      width: 1.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: active ? Colors.black : AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              );
            }

            return Dialog(
              backgroundColor: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: AppColors.gold, width: 1.2),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        PlayerAvatar(
                          photoPath: tp.player.photoPath,
                          jerseyNumber: tp.player.jerseyNumber,
                          size: 48,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tp.player.name,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'ID #${tp.player.id} • ${tp.player.battingStyleLabel}',
                                style: const TextStyle(
                                  color: AppColors.gold,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit Player Identity',
                          icon: const Icon(
                            Icons.edit_outlined,
                            color: AppColors.gold,
                            size: 22,
                          ),
                          onPressed: () async {
                            Navigator.pop(dialogContext);
                            await Navigator.push(
                              this.context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    EditPlayerScreen(player: tp.player),
                              ),
                            );
                            _loadAllTeamData();
                          },
                        ),
                        IconButton(
                          tooltip: 'Remove from Team',
                          icon: const Icon(
                            Icons.delete_outline,
                            color: AppColors.danger,
                            size: 22,
                          ),
                          onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: dialogContext,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Remove from Team?'),
                                content: Text(
                                  'Remove ${tp.player.name} from ${_team.name}? Their global player ID and career stats will stay safe.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancel'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.danger,
                                    ),
                                    child: const Text('Remove'),
                                  ),
                                ],
                              ),
                            );

                            if (confirm == true &&
                                _team.id != null &&
                                tp.player.id != null) {
                              await DatabaseHelper.instance
                                  .removePlayerFromTeam(
                                    _team.id!,
                                    tp.player.id!,
                                  );
                              if (dialogContext.mounted) {
                                Navigator.pop(dialogContext);
                              }
                              _loadAllTeamData();
                            }
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),
                    Divider(
                      color: AppColors.gold.withValues(alpha: 0.25),
                      height: 1,
                    ),
                    const SizedBox(height: 14),

                    // Live Team-Scoped Stats Row (All Formats Combined)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _QuickStatCol(
                          label: 'Matches',
                          value: '${stats.matches}',
                        ),
                        _QuickStatCol(label: 'Runs', value: '${stats.runs}'),
                        _QuickStatCol(
                          label: 'Wickets',
                          value: '${stats.wickets}',
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'For ${_team.shortName} (All Formats)',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),

                    const SizedBox(height: 16),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            roleToggleBtn(
                              label: 'C',
                              active: isC,
                              column: 'is_captain',
                              onLocalToggle: () =>
                                  setCardState(() => isC = !isC),
                            ),
                            const SizedBox(width: 8),
                            roleToggleBtn(
                              label: 'VC',
                              active: isVC,
                              column: 'is_vice_captain',
                              onLocalToggle: () =>
                                  setCardState(() => isVC = !isVC),
                            ),
                            const SizedBox(width: 8),
                            roleToggleBtn(
                              label: 'WK',
                              active: isWK,
                              column: 'is_wk',
                              onLocalToggle: () =>
                                  setCardState(() => isWK = !isWK),
                            ),
                          ],
                        ),
                        OutlinedButton(
                          onPressed: () async {
                            Navigator.pop(dialogContext);
                            if (tp.player.id == null) return;
                            await Navigator.push(
                              this.context,
                              MaterialPageRoute(
                                builder: (_) => PlayerProfileScreen(
                                  playerId: tp.player.id!,
                                  initialCouncilId: _team.councilId,
                                ),
                              ),
                            );
                            _loadAllTeamData();
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.gold,
                            side: const BorderSide(color: AppColors.gold),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'View Profile',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // TAB 1: TEAM OVERVIEW (Live Win/Loss Ratio + Top Performers + Scheduled)
  // ===========================================================================
  Widget _buildOverviewTab() {
    final wl = _winLossRecent20 ? _winLossRecent : _winLossAll;
    final topPerformers = _topPerfRecent5 ? _topPerfRecent : _topPerfAll;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Team Identity Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _buildTeamLogo(),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _team.name,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Captain: $_captainName',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Vice Captain: $_viceCaptainName',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  height: 1,
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Team ID: $_teamCode',
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    IconButton(
                      onPressed: _openSettings,
                      icon: const Icon(Icons.settings, color: AppColors.gold),
                      tooltip: 'Team Settings',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 2. Win / Loss Ratio Section (Live)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Win Loss Ratio',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              _buildSegmentedToggle(
                leftLabel: 'Recent 20',
                rightLabel: 'All Time',
                isLeftSelected: _winLossRecent20,
                onChanged: (val) => setState(() => _winLossRecent20 = val),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Won - ${wl.winPct.toStringAsFixed(1)}%',
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Loss - ${wl.lossPct.toStringAsFixed(1)}%',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 14,
                    width: double.infinity,
                    child: wl.matches == 0
                        ? Container(color: AppColors.surfaceElevated)
                        : Row(
                            children: [
                              if (wl.won > 0)
                                Expanded(
                                  flex: wl.won,
                                  child: Container(color: AppColors.gold),
                                ),
                              if (wl.tiedOrNr > 0)
                                Expanded(
                                  flex: wl.tiedOrNr,
                                  child: Container(
                                    color: AppColors.champagne.withValues(
                                      alpha: 0.45,
                                    ),
                                  ),
                                ),
                              if (wl.lost > 0)
                                Expanded(
                                  flex: wl.lost,
                                  child: Container(
                                    color: AppColors.danger.withValues(
                                      alpha: 0.65,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Matches - ${wl.matches}   •   Won - ${wl.won}   •   Lost - ${wl.lost}${wl.tiedOrNr > 0 ? '   •   T/NR - ${wl.tiedOrNr}' : ''}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 3. Top Performers Section (Live Tier-3 Team Stars + Podium Cards)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Top Performers',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              _buildSegmentedToggle(
                leftLabel: 'Recent 5',
                rightLabel: 'All Time',
                isLeftSelected: _topPerfRecent5,
                onChanged: (val) => setState(() => _topPerfRecent5 = val),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (topPerformers.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.goldBorder),
              ),
              child: const Text(
                'No top performers yet.\nFinish matches to generate player ratings.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.goldBorder),
              ),
              child: Column(
                children: topPerformers.asMap().entries.map((entry) {
                  final rank = entry.key + 1;
                  final p = entry.value;
                  final medalColor = switch (rank) {
                    1 => AppColors.gold,
                    2 => AppColors.silver,
                    3 => AppColors.bronze,
                    _ => null,
                  };
                  final isPodium = medalColor != null;

                  final content = Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          '$rank',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: medalColor ?? AppColors.textMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PlayerAvatar(
                        photoPath: p.photoPath,
                        jerseyNumber: p.jerseyNumber,
                        size: 36,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13.5,
                                fontWeight: isPodium
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${p.matches}M  •  ${p.runs}R  •  ${p.wickets}W',
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            p.starScore.toStringAsFixed(0),
                            style: TextStyle(
                              color: medalColor ?? AppColors.gold,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Text(
                            'RATING',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );

                  final rowWidget = isPodium
                      ? Container(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                medalColor.withValues(alpha: 0.16),
                                AppColors.surfaceElevated,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: medalColor.withValues(alpha: 0.7),
                              width: 1.1,
                            ),
                          ),
                          child: content,
                        )
                      : Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 8,
                          ),
                          child: content,
                        );

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PlayerProfileScreen(
                            playerId: p.playerId,
                            initialCouncilId: _team.councilId,
                          ),
                        ),
                      );
                      _loadAllTeamData();
                    },
                    child: rowWidget,
                  );
                }).toList(),
              ),
            ),

          const SizedBox(height: 20),

          // 4. Scheduled Matches Section
          const Text(
            'Scheduled Matches',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          if (_scheduledMatches.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.goldBorder),
              ),
              child: const Text(
                'No scheduled matches yet.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
            )
          else
            ..._scheduledMatches.map((match) {
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${match.matchTitle} • ${match.format.label}',
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${match.year}',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${match.teamAName}  vs  ${match.teamBName}',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 2: PLAYERS (Live Team-Scoped M • R • W)
  // ===========================================================================
  Widget _buildPlayersTab() {
    final batters = _squad
        .where((tp) => tp.player.role == PlayerRole.batsman)
        .toList();
    final wkBatters = _squad
        .where((tp) => tp.player.role == PlayerRole.wkBatsman)
        .toList();
    final allRounders = _squad
        .where((tp) => tp.player.role == PlayerRole.allRounder)
        .toList();
    final bowlers = _squad
        .where((tp) => tp.player.role == PlayerRole.bowler)
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ElevatedButton.icon(
                onPressed: _openAddPlayerSheet,
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text(
                  'Add Player',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.gold,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              Text(
                'Squad: ${_squad.length}',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _squad.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      'No players in this squad yet.\nTap Add Player above to create one or link by Global ID.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    if (batters.isNotEmpty)
                      _buildRoleSection('Batters', batters),
                    if (wkBatters.isNotEmpty)
                      _buildRoleSection('WK Batters', wkBatters),
                    if (allRounders.isNotEmpty)
                      _buildRoleSection('All-Rounders', allRounders),
                    if (bowlers.isNotEmpty)
                      _buildRoleSection('Bowlers', bowlers),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildRoleSection(String title, List<TeamPlayer> players) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                'M   •   R   •   W',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        ...players.map((tp) {
          final tags = <String>[];
          if (tp.isCaptain) tags.add('C');
          if (tp.isViceCaptain) tags.add('VC');
          if (tp.isWicketKeeper) tags.add('WK');
          final qs =
              _playerQuickStats[tp.player.id] ?? const PlayerQuickStats();

          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => _openPlayerQuickCard(tp),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: Row(
                  children: [
                    PlayerAvatar(
                      photoPath: tp.player.photoPath,
                      jerseyNumber: tp.player.jerseyNumber,
                      size: 42,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  tp.player.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (tags.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '(${tags.join('/')})',
                                  style: const TextStyle(
                                    color: AppColors.gold,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'ID #${tp.player.id} • ${tp.player.battingStyleLabel}',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${qs.matches}   •   ${qs.runs}   •   ${qs.wickets}',
                      style: TextStyle(
                        color: qs.matches > 0
                            ? AppColors.champagne
                            : AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  // ===========================================================================
  // TAB 3: MATCHES (Live & Finalized Match History)
  // ===========================================================================
  Widget _buildSmallLogo(String? logoPath, String shortName) {
    final hasFile = logoPath != null && File(logoPath).existsSync();
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        shape: BoxShape.circle,
        border: hasFile
            ? null
            : Border.all(color: AppColors.goldBorder, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasFile
          ? Image.file(File(logoPath), fit: BoxFit.cover, width: 28, height: 28)
          : Text(
              shortName,
              style: const TextStyle(
                color: AppColors.gold,
                fontSize: 8.5,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }

  Widget _buildMatchesTab() {
    if (_loadingMatches && !_matchesLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_matchHistory.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'No matches played by this team yet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, fontSize: 14),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      itemCount: _matchHistory.length + (_hasMoreMatches ? 1 : 0),
      separatorBuilder: (_, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == _matchHistory.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: OutlinedButton(
                onPressed: _loadingMoreMatches
                    ? null
                    : () => _loadTeamMatches(reset: false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.gold,
                  side: const BorderSide(color: AppColors.gold),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 12,
                  ),
                ),
                child: _loadingMoreMatches
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        'Load More Matches',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          );
        }
        final item = _matchHistory[index];
        final m = item.match;
        final isWin =
            m.status == MatchStatus.completed && m.winnerTeamId == _team.id;
        final isLoss =
            m.status == MatchStatus.completed &&
            m.winnerTeamId != null &&
            m.winnerTeamId != _team.id;

        final badgeText = m.isOngoing
            ? 'LIVE'
            : (isWin
                  ? 'WON'
                  : (isLoss ? 'LOST' : m.status.label.toUpperCase()));
        final badgeColor = m.isOngoing || isWin
            ? AppColors.gold
            : (isLoss ? AppColors.danger : AppColors.textMuted);

        return InkWell(
          onTap: () async {
            if (m.id == null) return;
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => LiveMatchScreen(
                  matchId: m.id!,
                  tournament: item.edition,
                  councilName: item.councilName,
                ),
              ),
            );
            _loadAllTeamData();
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: m.isOngoing ? AppColors.gold : AppColors.goldBorder,
                width: m.isOngoing ? 1.4 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${item.edition.name} • ${m.matchTitle} • ${m.format.label}, ${m.year}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      badgeText,
                      style: TextStyle(
                        color: badgeColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _buildSmallLogo(m.teamALogoPath, m.teamAShortName),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        m.teamAName.toUpperCase(),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: m.teamAId == _team.id
                              ? AppColors.gold
                              : AppColors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      m.teamAScoreSummary ?? 'Yet to bat',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildSmallLogo(m.teamBLogoPath, m.teamBShortName),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        m.teamBName.toUpperCase(),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: m.teamBId == _team.id
                              ? AppColors.gold
                              : AppColors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      m.teamBScoreSummary ?? 'Yet to bat',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  m.resultSummary ??
                      (m.tossSummary.isNotEmpty
                          ? m.tossSummary
                          : m.status.label),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: AppColors.champagne,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ===========================================================================
  // TAB 4: TOURNAMENTS (Editions Entered + Champion Badge & Record)
  // ===========================================================================
  Widget _buildTournamentsTab() {
    if (_loadingTournaments && !_tournamentsLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_tournamentRecords.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'This team has not joined any tournaments yet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, fontSize: 14),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      itemCount: _tournamentRecords.length,
      separatorBuilder: (_, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final rec = _tournamentRecords[index];
        final ed = rec.edition;

        return InkWell(
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => TournamentDetailScreen(
                  tournament: ed,
                  council: rec.council,
                ),
              ),
            );
            _loadAllTeamData();
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: rec.isChampion
                  ? LinearGradient(
                      colors: [
                        AppColors.gold.withValues(alpha: 0.16),
                        AppColors.surface,
                      ],
                    )
                  : null,
              color: rec.isChampion ? null : AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: rec.isChampion ? AppColors.gold : AppColors.goldBorder,
                width: rec.isChampion ? 1.4 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${ed.name} • Season ${ed.seasonNumber}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (rec.isChampion)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.emoji_events,
                              size: 13,
                              color: Colors.black,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'CHAMPION',
                              style: TextStyle(
                                color: Colors.black,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Text(
                        ed.status.label,
                        style: TextStyle(
                          color: ed.isOngoing
                              ? AppColors.gold
                              : AppColors.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Year ${ed.year}  •  M: ${rec.matches}  •  W: ${rec.won}  •  L: ${rec.lost}${rec.noResult > 0 ? '  •  T/NR: ${rec.noResult}' : ''}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
                if (ed.isCompleted &&
                    !rec.isChampion &&
                    ed.winnerTeamName != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Winner: ${ed.winnerTeamName}',
                    style: const TextStyle(
                      color: AppColors.champagne,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  // ===========================================================================
  // TAB 5: STATISTICS (Team-Scoped Side-Scrollable Leaderboards)
  // ===========================================================================
  Widget _buildStatisticsTab() {
    Widget fmtPill(String label, CricketFormat? fmt) {
      final selected = _statsFormat == fmt;
      return GestureDetector(
        onTap: () {
          if (_statsFormat == fmt) return;
          setState(() => _statsFormat = fmt);
          _reloadTeamStats();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.gold : AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppColors.gold : AppColors.goldBorder,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.black : AppColors.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
          child: Row(
            children: [
              fmtPill('All', null),
              const SizedBox(width: 6),
              fmtPill('T20', CricketFormat.t20),
              const SizedBox(width: 6),
              fmtPill('ODI', CricketFormat.odi),
              const SizedBox(width: 6),
              fmtPill('Test', CricketFormat.test),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    value: _statsYear,
                    dropdownColor: AppColors.surface,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.gold,
                      size: 18,
                    ),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('All Time'),
                      ),
                      ..._availableYears.map(
                        (y) =>
                            DropdownMenuItem<int?>(value: y, child: Text('$y')),
                      ),
                    ],
                    onChanged: (val) {
                      if (val == _statsYear) return;
                      setState(() => _statsYear = val);
                      _reloadTeamStats();
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loadingTeamStats
              ? const Center(child: CircularProgressIndicator())
              : SideScrollStatsView(
                  key: ValueKey(
                    'team_stats_${_statsFormat?.name ?? 'all'}_${_statsYear ?? 'all'}',
                  ),
                  leaderboards: _teamStatsBoards,
                  onEntryTap: (entry) async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PlayerProfileScreen(
                          playerId: entry.entityId,
                          initialCouncilId: _team.councilId,
                          initialFormat: _statsFormat,
                        ),
                      ),
                    );
                    _loadAllTeamData();
                  },
                ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 6: COMPARE (Opponent Selector + Overall / H2H + Format Filter)
  // ===========================================================================
  Widget _buildCompareTab() {
    if (_loadingCompare && !_compareLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_councilOpponents.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'Create at least one more team in this council to compare stats.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, fontSize: 14),
          ),
        ),
      );
    }

    Widget fmtPill(String label, CricketFormat? fmt) {
      final selected = _compareFormat == fmt;
      return GestureDetector(
        onTap: () {
          if (_compareFormat == fmt) return;
          setState(() => _compareFormat = fmt);
          _reloadCompare();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.gold : AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppColors.gold : AppColors.goldBorder,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.black : AppColors.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
      children: [
        // Opponent Picker Card
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.goldBorder),
          ),
          child: Row(
            children: [
              const Text(
                'VS',
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: _selectedOpponent?.id,
                    isExpanded: true,
                    dropdownColor: AppColors.surface,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.gold,
                    ),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                    items: _councilOpponents.map((t) {
                      return DropdownMenuItem<int>(
                        value: t.id,
                        child: Text(t.name),
                      );
                    }).toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      final found = _councilOpponents.firstWhere(
                        (t) => t.id == id,
                      );
                      setState(() => _selectedOpponent = found);
                      _reloadCompare();
                    },
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Overall vs Head-to-Head + Format Filter Row
        Row(
          children: [
            _buildSegmentedToggle(
              leftLabel: 'Overall',
              rightLabel: 'Head to Head',
              isLeftSelected: !_compareHeadToHead,
              onChanged: (isOverall) {
                setState(() => _compareHeadToHead = !isOverall);
                _reloadCompare();
              },
            ),
            const Spacer(),
            fmtPill('All', null),
            const SizedBox(width: 5),
            fmtPill('T20', CricketFormat.t20),
            const SizedBox(width: 5),
            fmtPill('ODI', CricketFormat.odi),
            const SizedBox(width: 5),
            fmtPill('Test', CricketFormat.test),
          ],
        ),

        const SizedBox(height: 14),

        if (_loadingCompare)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_compareData != null)
          TeamComparisonWidget(
            data: _compareData!,
            emptyMessage: _compareHeadToHead
                ? '${_team.name} and ${_selectedOpponent?.name ?? ''} have not played each other yet in this format.'
                : 'No finalized matches recorded yet in this format.',
          ),
      ],
    );
  }

  // ===========================================================================
  // SHARED WIDGETS
  // ===========================================================================
  Widget _buildTeamLogo() {
    final hasFile =
        _team.logoPath != null && File(_team.logoPath!).existsSync();

    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        shape: BoxShape.circle,
        border: hasFile ? null : Border.all(color: AppColors.gold, width: 1.8),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasFile
          ? Image.file(
              File(_team.logoPath!),
              fit: BoxFit.cover,
              width: 68,
              height: 68,
            )
          : Text(
              _team.shortName,
              style: const TextStyle(
                color: AppColors.gold,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.0,
              ),
            ),
    );
  }

  Widget _buildPillTabBar() {
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final isSelected = _selectedTabIndex == index;
          return GestureDetector(
            onTap: () {
              setState(() => _selectedTabIndex = index);
              _ensureTabLoaded(index);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.gold : AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? AppColors.gold : AppColors.goldBorder,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                _tabs[index],
                style: TextStyle(
                  color: isSelected ? Colors.black : AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSegmentedToggle({
    required String leftLabel,
    required String rightLabel,
    required bool isLeftSelected,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => onChanged(true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: isLeftSelected ? AppColors.gold : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                leftLabel,
                style: TextStyle(
                  color: isLeftSelected ? Colors.black : AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          GestureDetector(
            onTap: () => onChanged(false),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: !isLeftSelected ? AppColors.gold : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                rightLabel,
                style: TextStyle(
                  color: !isLeftSelected ? Colors.black : AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _team.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          const SizedBox(height: 6),
          _buildPillTabBar(),
          const SizedBox(height: 8),
          Expanded(
            child: switch (_selectedTabIndex) {
              0 => _buildOverviewTab(),
              1 => _buildPlayersTab(),
              2 => _buildMatchesTab(),
              3 => _buildTournamentsTab(),
              4 => _buildStatisticsTab(),
              _ => _buildCompareTab(),
            },
          ),
        ],
      ),
    );
  }
}

class _QuickStatCol extends StatelessWidget {
  final String label;
  final String value;

  const _QuickStatCol({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
