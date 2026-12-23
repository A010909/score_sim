import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../database/database_helper.dart';
import '../engine/live_match_controller.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/tournament.dart';
import '../theme/app_colors.dart';
import '../wheel/cricket_wheel_widget.dart';
import '../wheel/wheel_engine.dart';
import '../wheel/wheel_models.dart';
import '../wheel/wheel_selector.dart';
import '../widgets/player_avatar.dart';

class LiveMatchScreen extends StatefulWidget {
  final int matchId;
  final TournamentEdition tournament;
  final String councilName;

  const LiveMatchScreen({
    super.key,
    required this.matchId,
    required this.tournament,
    required this.councilName,
  });

  @override
  State<LiveMatchScreen> createState() => _LiveMatchScreenState();
}

class _LiveMatchScreenState extends State<LiveMatchScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final WheelEngine _wheelEngine = WheelEngine();

  CricketMatch? _match;
  List<TeamPlayer> _teamAXI = [];
  List<TeamPlayer> _teamBXI = [];
  LiveMatchController? _controller;
  bool _isLoading = true;
  bool _hasCommittedFinal = false;

  // Sub-tab states
  int _scorecardInningsIdx = 0;
  int _ballsInningsIdx = 0;
  int _infoSubTabIndex = 0; // 0=INFO, 1=SQUAD, 2=COMPARE, 3=HEAD TO HEAD

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _loadMatch();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadMatch() async {
    final match = await DatabaseHelper.instance.getMatchById(widget.matchId);
    if (match == null) {
      if (mounted) Navigator.pop(context);
      return;
    }

    final teamAXI = await DatabaseHelper.instance.getMatchPlayingXI(
      widget.matchId,
      match.teamAId,
    );
    final teamBXI = await DatabaseHelper.instance.getMatchPlayingXI(
      widget.matchId,
      match.teamBId,
    );
    final savedJson = await DatabaseHelper.instance.getMatchLiveState(
      widget.matchId,
    );

    LiveMatchController ctrl;
    if (savedJson != null && savedJson.isNotEmpty) {
      ctrl = LiveMatchController.fromJsonString(savedJson);
    } else {
      ctrl = LiveMatchController.startNew(
        match: match,
        teamAXI: teamAXI,
        teamBXI: teamBXI,
      );
      await DatabaseHelper.instance.saveMatchLiveState(
        widget.matchId,
        ctrl.toJsonString(),
      );
    }

    if (!mounted) return;
    setState(() {
      _match = match;
      _teamAXI = teamAXI;
      _teamBXI = teamBXI;
      _controller = ctrl;
      _hasCommittedFinal = match.isFinished;
      _scorecardInningsIdx = ctrl.activeInningsIndex;
      _ballsInningsIdx = ctrl.activeInningsIndex;
      _isLoading = false;
    });
  }

  Future<void> _persistState() async {
    final ctrl = _controller;
    if (ctrl == null) return;

    final jsonStr = ctrl.toJsonString();
    if ((ctrl.phase == LiveMatchPhase.completed ||
            ctrl.phase == LiveMatchPhase.abandoned) &&
        !_hasCommittedFinal) {
      _hasCommittedFinal = true;
      await DatabaseHelper.instance.finalizeMatch(
        matchId: widget.matchId,
        status: ctrl.phase == LiveMatchPhase.abandoned
            ? MatchStatus.abandoned
            : MatchStatus.completed,
        resultType: ctrl.resultType ?? 'normal',
        winnerTeamId: ctrl.winnerTeamId,
        resultSummary: ctrl.resultSummary ?? '',
        liveStateJson: jsonStr,
        inningsRows: ctrl.buildDbInningsRows(),
        playerStatRows: ctrl.buildDbPlayerStatRows(),
      );
      final refreshed = await DatabaseHelper.instance.getMatchById(
        widget.matchId,
      );
      if (mounted && refreshed != null) {
        setState(() => _match = refreshed);
      }
    } else {
      await DatabaseHelper.instance.saveMatchLiveState(widget.matchId, jsonStr);
    }
  }

  void _onWheelSpinComplete(WheelSegment landed) {
    final ctrl = _controller;
    if (ctrl == null) return;
    setState(() {
      ctrl.applySpinResult(landed);
      _scorecardInningsIdx = ctrl.activeInningsIndex;
      _ballsInningsIdx = ctrl.activeInningsIndex;
    });
    _persistState();
  }

  void _handleUndo() {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.canUndo) return;
    setState(() {
      ctrl.undo();
      _scorecardInningsIdx = ctrl.activeInningsIndex;
      _ballsInningsIdx = ctrl.activeInningsIndex;
    });
    _persistState();
  }

  // ===========================================================================
  // PLAYER PICKERS (Openers, New Batter, Bowler)
  // ===========================================================================
  Future<void> _openSelectOpenersSheet() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    final available = ctrl.availableBatters;
    int? pickedStriker;
    int? pickedNonStriker;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    pickedStriker == null
                        ? 'Select Striker (1/2)'
                        : 'Select Non-Striker (2/2)',
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.5,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: available.length,
                      separatorBuilder: (_, index) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final b = available[index];
                        final isS = pickedStriker == b.playerId;
                        final isNS = pickedNonStriker == b.playerId;
                        return InkWell(
                          onTap: () {
                            setSheetState(() {
                              if (isS) {
                                pickedStriker = null;
                              } else if (isNS) {
                                pickedNonStriker = null;
                              } else if (pickedStriker == null) {
                                pickedStriker = b.playerId;
                              } else {
                                pickedNonStriker = b.playerId;
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: (isS || isNS)
                                  ? AppColors.gold.withValues(alpha: 0.16)
                                  : AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: (isS || isNS)
                                    ? AppColors.gold
                                    : AppColors.goldBorder,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        b.displayNameWithTags,
                                        style: const TextStyle(
                                          color: AppColors.textPrimary,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        b.battingStyle.name.toUpperCase(),
                                        style: const TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isS)
                                  const Text(
                                    'STRIKER',
                                    style: TextStyle(
                                      color: AppColors.gold,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                else if (isNS)
                                  const Text(
                                    'NON-STRIKER',
                                    style: TextStyle(
                                      color: AppColors.champagne,
                                      fontSize: 11,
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
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed:
                        (pickedStriker == null || pickedNonStriker == null)
                        ? null
                        : () {
                            Navigator.pop(sheetCtx);
                            setState(() {
                              ctrl.selectOpeners(
                                pickedStriker!,
                                pickedNonStriker!,
                              );
                            });
                            _persistState();
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text(
                      'Confirm Openers',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openSelectNewBatterSheet() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    final available = ctrl.availableBatters;

    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Select Next Batter',
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.5,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: available.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final b = available[index];
                    return InkWell(
                      onTap: () => Navigator.pop(context, b.playerId),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  b.displayNameWithTags,
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  b.battingStyle.name.toUpperCase(),
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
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

    if (picked != null && mounted) {
      setState(() => ctrl.selectNewBatter(picked));
      _persistState();
    }
  }

  Future<void> _openSelectBowlerSheet() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    final available = ctrl.availableBowlers;
    final maxOvers = ctrl.currentInnings.maxOversPerBowler;

    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Select Bowler',
                    style: TextStyle(
                      color: AppColors.gold,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (maxOvers != null)
                    Text(
                      'Max $maxOvers ov',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.5,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: available.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final bw = available[index];
                    return InkWell(
                      onTap: () => Navigator.pop(context, bw.playerId),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              bw.name,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${bw.oversText} - ${bw.maidens} - ${bw.runsConceded} - ${bw.wickets}',
                              style: const TextStyle(
                                color: AppColors.gold,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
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
          ),
        );
      },
    );

    if (picked != null && mounted) {
      setState(() => ctrl.selectBowler(picked));
      _persistState();
    }
  }

  // ===========================================================================
  // WHEEL AREA SIDE MENU (Abandon Match, Swap Strike, Change Bowler, Declare)
  // ===========================================================================
  void _openMatchActionsSheet() {
    final ctrl = _controller;
    if (ctrl == null) return;
    final isLive =
        ctrl.phase != LiveMatchPhase.completed &&
        ctrl.phase != LiveMatchPhase.abandoned;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Match Controls',
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              if (isLive && ctrl.phase == LiveMatchPhase.playing) ...[
                ListTile(
                  leading: const Icon(Icons.swap_horiz, color: AppColors.gold),
                  title: const Text('Swap Strike'),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    setState(() => ctrl.swapStrike());
                    _persistState();
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.sports_baseball_outlined,
                    color: AppColors.gold,
                  ),
                  title: const Text('Change Bowler'),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _openSelectBowlerSheet();
                  },
                ),
                if (ctrl.format == CricketFormat.test)
                  ListTile(
                    leading: const Icon(
                      Icons.flag_outlined,
                      color: AppColors.champagne,
                    ),
                    title: const Text('Declare Innings'),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      setState(() => ctrl.declareInnings());
                      _persistState();
                    },
                  ),
              ],
              if (isLive) ...[
                Divider(color: AppColors.danger.withValues(alpha: 0.3)),
                ListTile(
                  leading: const Icon(
                    Icons.cancel_outlined,
                    color: AppColors.danger,
                  ),
                  title: const Text(
                    'Abandon Match (No Result)',
                    style: TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: const Text(
                    'Records all runs/wickets played so far and locks the match.',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                  ),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    await _confirmAbandonMatch();
                  },
                ),
              ] else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'This match is finished and locked.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmAbandonMatch() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Abandon Match?',
          style: TextStyle(color: AppColors.danger),
        ),
        content: const Text(
          'This will end the match as Abandoned (No Result). Player runs, wickets, and balls recorded so far will be saved to stats, and the match will be locked permanently.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Abandon & Lock'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => ctrl.markAbandoned());
      await _persistState();
    }
  }

  // ===========================================================================
  // TAB 1: SCORING (Scoreboard + Crease + Black & Gold Wheel Area)
  // ===========================================================================
  Widget _buildBallBubble(BallEvent b) {
    Color bg = AppColors.surfaceElevated;
    Color fg = AppColors.textPrimary;
    Color border = AppColors.goldBorder;

    if (b.isWicket) {
      bg = AppColors.danger;
      fg = Colors.white;
      border = AppColors.danger;
    } else if (b.label == '6' || b.label == '4') {
      bg = AppColors.gold;
      fg = Colors.black;
      border = AppColors.gold;
    } else if (!b.isLegal) {
      bg = AppColors.champagne.withValues(alpha: 0.22);
      fg = AppColors.champagne;
      border = AppColors.champagne;
    }

    return Container(
      width: 28,
      height: 28,
      margin: const EdgeInsets.only(right: 6),
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: border),
      ),
      alignment: Alignment.center,
      child: Text(
        b.label,
        style: TextStyle(
          color: fg,
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildScoringTab() {
    final ctrl = _controller!;
    final inn = ctrl.currentInnings;
    final striker = inn.striker;
    final nonStriker = inn.nonStriker;
    final bowler = inn.currentBowler;
    final activePart = inn.activePartnership;
    final wheelSelection = ctrl.activeWheelSelection;
    final overLimitStr = inn.oversLimit != null ? '/${inn.oversLimit}' : '';

    String? chaseBanner;
    if (inn.target != null && ctrl.phase == LiveMatchPhase.playing) {
      final need = (inn.target! - inn.runs).clamp(0, 9999);
      if (inn.oversLimit != null) {
        final ballsLeft = (inn.oversLimit! * 6 - inn.legalBalls).clamp(0, 9999);
        final rrr = ballsLeft == 0 ? 0.0 : (need * 6.0) / ballsLeft;
        chaseBanner =
            'Target ${inn.target}  •  Need $need off $ballsLeft balls  •  RRR ${rrr.toStringAsFixed(1)}';
      } else {
        chaseBanner = 'Target ${inn.target}  •  Need $need runs to win';
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Scoreboard Card
          Container(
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          inn.battingTeamName.toUpperCase(),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          inn.titleLabel,
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${inn.runs}-${inn.wickets}',
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Overs ${inn.oversText}$overLimitStr   •   CRR ${inn.crr.toStringAsFixed(1)}',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Extras - ${inn.extras}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      'Partnership - ${activePart?.totalRuns ?? 0}(${activePart?.totalBalls ?? 0})',
                      style: const TextStyle(
                        color: AppColors.champagne,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (chaseBanner != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      chaseBanner,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 10),

          // 2. Active Crease (Batters & Bowler) Card
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Column(
              children: [
                // Batting Header
                const Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Batsman',
                        style: TextStyle(
                          color: AppColors.gold,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    _MiniCol('R', width: 28, isHeader: true),
                    _MiniCol('B', width: 28, isHeader: true),
                    _MiniCol('4s', width: 24, isHeader: true),
                    _MiniCol('6s', width: 24, isHeader: true),
                    _MiniCol('SR', width: 42, isHeader: true),
                  ],
                ),
                const SizedBox(height: 6),
                if (striker != null)
                  _buildLiveBatterRow(striker, isStriker: true),
                if (nonStriker != null)
                  _buildLiveBatterRow(nonStriker, isStriker: false),
                if (striker == null && nonStriker == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      'No batters at the crease yet',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ),

                Divider(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  height: 18,
                ),

                // Bowling Header
                const Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Bowler',
                        style: TextStyle(
                          color: AppColors.gold,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    _MiniCol('O', width: 32, isHeader: true),
                    _MiniCol('M', width: 24, isHeader: true),
                    _MiniCol('R', width: 28, isHeader: true),
                    _MiniCol('W', width: 24, isHeader: true),
                    _MiniCol('Eco', width: 38, isHeader: true),
                  ],
                ),
                const SizedBox(height: 6),
                if (bowler != null)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          bowler.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      _MiniCol(bowler.oversText, width: 32),
                      _MiniCol('${bowler.maidens}', width: 24),
                      _MiniCol('${bowler.runsConceded}', width: 28),
                      _MiniCol(
                        '${bowler.wickets}',
                        width: 24,
                        color: AppColors.gold,
                      ),
                      _MiniCol(bowler.economy.toStringAsFixed(1), width: 38),
                    ],
                  )
                else
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'Select bowler to bowl this over',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ),

                // Current Over Ball Bubbles
                if (inn.currentOverBalls.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 30,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: inn.currentOverBalls
                          .map(_buildBallBubble)
                          .toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 3. WHEEL AREA (Replaces manual keypad — houses Active Wheel Status, Undo, Side Menu & Wheel)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: ctrl.isFreeHit || ctrl.wheelPhase != WheelPhase.delivery
                    ? AppColors.gold
                    : AppColors.goldBorder,
                width: 1.3,
              ),
            ),
            child: Column(
              children: [
                // Top Control Row: Active Wheel Status Pill + Undo + Side Menu Button
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              ctrl.isFreeHit
                                  ? Icons.bolt
                                  : Icons.track_changes_rounded,
                              size: 15,
                              color: AppColors.gold,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    wheelSelection.preset.name.toUpperCase(),
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.gold,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    wheelSelection.reason,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: ctrl.canUndo ? _handleUndo : null,
                      icon: const Icon(Icons.undo_rounded),
                      color: AppColors.gold,
                      disabledColor: AppColors.textMuted.withValues(
                        alpha: 0.35,
                      ),
                      tooltip: 'Undo Last Ball',
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.surfaceElevated,
                        side: const BorderSide(color: AppColors.goldBorder),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: _openMatchActionsSheet,
                      icon: const Icon(Icons.tune_rounded),
                      color: AppColors.gold,
                      tooltip: 'Match Controls & Abandon',
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.surfaceElevated,
                        side: const BorderSide(color: AppColors.goldBorder),
                      ),
                    ),
                  ],
                ),

                // Last Spin Status Strip
                if (ctrl.lastSpinSummary.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    ctrl.lastSpinSummary,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.champagne,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // Dynamic Wheel Area Body
                _buildWheelAreaBody(ctrl, wheelSelection),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWheelAreaBody(
    LiveMatchController ctrl,
    WheelSelection wheelSelection,
  ) {
    final inn = ctrl.currentInnings;

    // A. Completed or Abandoned Banner
    if (ctrl.phase == LiveMatchPhase.completed ||
        ctrl.phase == LiveMatchPhase.abandoned) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.gold),
        ),
        child: Column(
          children: [
            Icon(
              ctrl.phase == LiveMatchPhase.abandoned
                  ? Icons.cancel_outlined
                  : Icons.emoji_events_outlined,
              color: ctrl.phase == LiveMatchPhase.abandoned
                  ? AppColors.danger
                  : AppColors.gold,
              size: 42,
            ),
            const SizedBox(height: 10),
            Text(
              ctrl.resultSummary ?? 'Match Finished',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.gold,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Stats saved and match locked. Check Scorecard & Balls tabs.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      );
    }

    // B. Innings Break
    if (ctrl.phase == LiveMatchPhase.inningsBreak) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Text(
              '${inn.titleLabel} Complete',
              style: const TextStyle(
                color: AppColors.gold,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${inn.battingTeamName}: ${inn.runs}-${inn.wickets} (${inn.oversText})',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                setState(() {
                  ctrl.startNextInnings(teamAXI: _teamAXI, teamBXI: _teamBXI);
                  _scorecardInningsIdx = ctrl.activeInningsIndex;
                  _ballsInningsIdx = ctrl.activeInningsIndex;
                });
                _persistState();
              },
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(
                inn.isSuperOver
                    ? 'Start Super Over Chase'
                    : 'Start 2nd Innings',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // C. Tie Decision (Keep as Tie vs Super Over)
    if (ctrl.phase == LiveMatchPhase.tieDecision) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.gold),
        ),
        child: Column(
          children: [
            const Icon(Icons.balance_rounded, color: AppColors.gold, size: 36),
            const SizedBox(height: 8),
            const Text(
              'SCORES LEVEL — MATCH TIED!',
              style: TextStyle(
                color: AppColors.gold,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Play a 1-over Super Over (2 wickets max) or end as a Tie.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() => ctrl.finalizeAsTie());
                      _persistState();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.champagne,
                      side: const BorderSide(color: AppColors.goldBorder),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    child: const Text(
                      'Keep as Tie',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        ctrl.startSuperOver(
                          teamAXI: _teamAXI,
                          teamBXI: _teamBXI,
                        );
                        _scorecardInningsIdx = ctrl.activeInningsIndex;
                        _ballsInningsIdx = ctrl.activeInningsIndex;
                      });
                      _persistState();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    child: const Text(
                      'Super Over',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // D. Player Selection Required before spinning delivery wheel
    if (ctrl.wheelPhase == WheelPhase.delivery &&
        (ctrl.needsStriker || ctrl.needsNonStriker || ctrl.needsBowler)) {
      final needsBothOpeners = ctrl.needsStriker && ctrl.needsNonStriker;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            const Text(
              'Select Players to Continue',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            if (needsBothOpeners)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _openSelectOpenersSheet,
                  icon: const Icon(Icons.sports_cricket),
                  label: const Text(
                    'Select Opening Batters',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              )
            else if (ctrl.needsStriker || ctrl.needsNonStriker)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _openSelectNewBatterSheet,
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text(
                    'Select Next Batter',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            if (ctrl.needsBowler) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _openSelectBowlerSheet,
                  icon: const Icon(Icons.sports_baseball_outlined),
                  label: const Text(
                    'Select Bowler',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.gold,
                    side: const BorderSide(color: AppColors.gold),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    // E. Active Black & Gold Wheel
    return Column(
      children: [
        CricketWheelWidget(
          preset: wheelSelection.preset,
          engine: _wheelEngine,
          onSpinComplete: _onWheelSpinComplete,
          size: 268,
          enabled: ctrl.isReadyToSpin,
        ),
        // Show 1-11 Fielder Legend when PCO Wheel is active
        if (ctrl.wheelPhase == WheelPhase.pcoFielder) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 4,
              children: inn.bowlers.asMap().entries.map((e) {
                return Text(
                  '${e.key + 1}. ${e.value.name}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildLiveBatterRow(BatterLine b, {required bool isStriker}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              isStriker ? '${b.name} *' : b.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isStriker ? AppColors.gold : AppColors.textPrimary,
                fontSize: 12.5,
                fontWeight: isStriker ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
          _MiniCol(
            '${b.runs}',
            width: 28,
            color: isStriker ? AppColors.gold : null,
          ),
          _MiniCol('${b.balls}', width: 28),
          _MiniCol('${b.fours}', width: 24),
          _MiniCol('${b.sixes}', width: 24),
          _MiniCol(b.strikeRate.toStringAsFixed(1), width: 42),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 2: SCORECARD
  // ===========================================================================
  Widget _buildScorecardTab() {
    final ctrl = _controller!;
    final safeIdx = _scorecardInningsIdx.clamp(0, ctrl.innings.length - 1);
    final inn = ctrl.innings[safeIdx];

    final batted = inn.batters.where((b) => b.didBat).toList()
      ..sort((a, b) => a.battingOrder.compareTo(b.battingOrder));
    final yetToBat = inn.batters.where((b) => !b.didBat).toList();
    final bowled = inn.bowlers
        .where((b) => b.balls > 0 || b.runsConceded > 0)
        .toList();

    return Column(
      children: [
        // Innings Switcher Strip
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            itemCount: ctrl.innings.length,
            separatorBuilder: (_, index) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final item = ctrl.innings[index];
              final selected = index == safeIdx;
              return ChoiceChip(
                label: Text(
                  item.isSuperOver
                      ? '${item.battingTeamShort} (SO${item.superOverNumber})'
                      : item.battingTeamShort,
                ),
                selected: selected,
                selectedColor: AppColors.gold,
                backgroundColor: AppColors.surface,
                labelStyle: TextStyle(
                  color: selected ? Colors.black : AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _scorecardInningsIdx = index),
              );
            },
          ),
        ),

        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            children: [
              // Batting Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Batsman',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        _MiniCol('R', width: 28, isHeader: true),
                        _MiniCol('B', width: 28, isHeader: true),
                        _MiniCol('4s', width: 24, isHeader: true),
                        _MiniCol('6s', width: 24, isHeader: true),
                        _MiniCol('SR', width: 42, isHeader: true),
                      ],
                    ),
                    Divider(color: AppColors.gold.withValues(alpha: 0.2)),
                    if (batted.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'No batting data yet.',
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      )
                    else
                      ...batted.map((b) {
                        final isNotOut = !b.isOut;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      b.displayNameWithTags,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      isNotOut
                                          ? (inn.isCompleted
                                                ? 'not out'
                                                : 'batting')
                                          : (b.dismissalText ?? 'out'),
                                      style: TextStyle(
                                        color: isNotOut
                                            ? AppColors.gold
                                            : AppColors.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _MiniCol(
                                '${b.runs}',
                                width: 28,
                                color: AppColors.textPrimary,
                              ),
                              _MiniCol('${b.balls}', width: 28),
                              _MiniCol('${b.fours}', width: 24),
                              _MiniCol('${b.sixes}', width: 24),
                              _MiniCol(
                                b.strikeRate.toStringAsFixed(1),
                                width: 42,
                              ),
                            ],
                          ),
                        );
                      }),
                    Divider(color: AppColors.gold.withValues(alpha: 0.2)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Extras: ${inn.extras} (wd ${inn.wides}, nb ${inn.noBalls})',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          'Overs: ${inn.oversText}',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total: ${inn.runs}/${inn.wickets}',
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Run Rate: ${inn.crr.toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: AppColors.champagne,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    if (yetToBat.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Yet To Bat: ${yetToBat.map((b) => b.name).join(', ')}',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Bowling Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: Column(
                  children: [
                    const Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Bowler',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        _MiniCol('O', width: 32, isHeader: true),
                        _MiniCol('M', width: 24, isHeader: true),
                        _MiniCol('R', width: 28, isHeader: true),
                        _MiniCol('W', width: 24, isHeader: true),
                        _MiniCol('Eco', width: 40, isHeader: true),
                      ],
                    ),
                    Divider(color: AppColors.gold.withValues(alpha: 0.2)),
                    if (bowled.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'No overs bowled yet.',
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      )
                    else
                      ...bowled.map(
                        (bw) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  bw.name,
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              _MiniCol(bw.oversText, width: 32),
                              _MiniCol('${bw.maidens}', width: 24),
                              _MiniCol('${bw.runsConceded}', width: 28),
                              _MiniCol(
                                '${bw.wickets}',
                                width: 24,
                                color: AppColors.gold,
                              ),
                              _MiniCol(
                                bw.economy.toStringAsFixed(1),
                                width: 40,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Partnerships Card
              if (inn.partnerships.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.goldBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Partnerships',
                        style: TextStyle(
                          color: AppColors.gold,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Divider(color: AppColors.gold.withValues(alpha: 0.2)),
                      ...inn.partnerships.map(
                        (p) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.batter1Name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      '${p.batter1Runs}(${p.batter1Balls})',
                                      style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                children: [
                                  Text(
                                    '${p.totalRuns}',
                                    style: const TextStyle(
                                      color: AppColors.gold,
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    '${p.totalBalls} Balls',
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      p.batter2Name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      '${p.batter2Runs}(${p.batter2Balls})',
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
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 5: BALLS (Over-by-Over Commentary Feed)
  // ===========================================================================
  Widget _buildBallsTab() {
    final ctrl = _controller!;
    final safeIdx = _ballsInningsIdx.clamp(0, ctrl.innings.length - 1);
    final inn = ctrl.innings[safeIdx];

    // Group balls by overNumber descending
    final Map<int, List<BallEvent>> byOver = {};
    for (final b in inn.ballsLog) {
      byOver.putIfAbsent(b.overNumber, () => []).add(b);
    }
    final overNums = byOver.keys.toList()..sort((a, b) => b.compareTo(a));

    return Column(
      children: [
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            itemCount: ctrl.innings.length,
            separatorBuilder: (_, index) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final item = ctrl.innings[index];
              final selected = index == safeIdx;
              return ChoiceChip(
                label: Text(item.titleLabel),
                selected: selected,
                selectedColor: AppColors.gold,
                backgroundColor: AppColors.surface,
                labelStyle: TextStyle(
                  color: selected ? Colors.black : AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _ballsInningsIdx = index),
              );
            },
          ),
        ),
        Expanded(
          child: overNums.isEmpty
              ? const Center(
                  child: Text(
                    'No deliveries bowled in this innings yet.',
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                  itemCount: overNums.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final ov = overNums[index];
                    final balls = byOver[ov]!;
                    final overTotal = balls.fold<int>(
                      0,
                      (s, b) => s + b.runsAdded,
                    );
                    final lastBall = balls.last;

                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.goldBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Over Header Summary
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'OVER $ov  •  $overTotal Runs',
                                style: const TextStyle(
                                  color: AppColors.gold,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Score ${lastBall.scoreAfter}-${lastBall.wicketsAfter}',
                                style: const TextStyle(
                                  color: AppColors.champagne,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 28,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: balls.map(_buildBallBubble).toList(),
                            ),
                          ),
                          Divider(
                            color: AppColors.gold.withValues(alpha: 0.2),
                            height: 18,
                          ),
                          // Reverse chronological deliveries inside the over
                          ...balls.reversed.map(
                            (b) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 30,
                                    child: Text(
                                      b.ballNotation,
                                      style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  _buildBallBubble(b),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${b.bowlerName} to ${b.batterName}',
                                          style: const TextStyle(
                                            color: AppColors.textPrimary,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          b.commentary,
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
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 6: INFO (INFO / SQUAD live + COMPARE / HEAD TO HEAD Phase 06 shells)
  // ===========================================================================
  Widget _buildInfoTab() {
    final match = _match!;
    const subTabs = ['INFO', 'SQUAD', 'COMPARE', 'HEAD TO HEAD'];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: List.generate(subTabs.length, (i) {
              final selected = _infoSubTabIndex == i;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _infoSubTabIndex = i),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.gold : AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected ? AppColors.gold : AppColors.goldBorder,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      subTabs[i],
                      style: TextStyle(
                        color: selected ? Colors.black : AppColors.textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        Expanded(
          child: switch (_infoSubTabIndex) {
            0 => _buildMatchInfoSubTab(match),
            1 => _buildMatchSquadSubTab(match),
            2 => _buildPlaceholderTab(
              'Team Comparison',
              'Overall stats comparison between ${match.teamAName} and ${match.teamBName} unlocks in Phase 06 (Stats).',
            ),
            _ => _buildPlaceholderTab(
              'Head to Head',
              'Direct Head-to-Head history between ${match.teamAName} and ${match.teamBName} unlocks in Phase 06 (Stats).',
            ),
          },
        ),
      ],
    );
  }

  Widget _buildTeamBadge(String? logoPath, String shortName) {
    final hasFile = logoPath != null && File(logoPath).existsSync();
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.gold, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasFile
          ? Image.file(File(logoPath), fit: BoxFit.cover, width: 58, height: 58)
          : Text(
              shortName,
              style: const TextStyle(
                color: AppColors.gold,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMatchInfoSubTab(CricketMatch match) {
    final tossWinner = match.tossWinnerId == match.teamAId
        ? match.teamAName
        : (match.tossWinnerId == match.teamBId ? match.teamBName : '-');

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        // Teams Header
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.goldBorder),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    _buildTeamBadge(match.teamALogoPath, match.teamAShortName),
                    const SizedBox(height: 8),
                    Text(
                      match.teamAName.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const Text(
                'VS',
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    _buildTeamBadge(match.teamBLogoPath, match.teamBShortName),
                    const SizedBox(height: 8),
                    Text(
                      match.teamBName.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.goldBorder),
          ),
          child: Column(
            children: [
              _buildInfoRow(
                'Tournament',
                '${widget.tournament.name} (Season ${widget.tournament.seasonNumber})',
              ),
              Divider(color: AppColors.gold.withValues(alpha: 0.12), height: 1),
              _buildInfoRow('Council', widget.councilName),
              Divider(color: AppColors.gold.withValues(alpha: 0.12), height: 1),
              _buildInfoRow('Match Title', match.matchTitle),
              Divider(color: AppColors.gold.withValues(alpha: 0.12), height: 1),
              _buildInfoRow('Format', match.format.label),
              Divider(color: AppColors.gold.withValues(alpha: 0.12), height: 1),
              _buildInfoRow('Year', '${match.year}'),
              Divider(color: AppColors.gold.withValues(alpha: 0.12), height: 1),
              _buildInfoRow('Playing', '11 Per Side'),
              Divider(color: AppColors.gold.withValues(alpha: 0.12), height: 1),
              _buildInfoRow(
                'Overs',
                match.oversLimit != null ? '${match.oversLimit}' : 'Unlimited',
              ),
              Divider(color: AppColors.gold.withValues(alpha: 0.12), height: 1),
              _buildInfoRow('Toss Won By', tossWinner),
              Divider(color: AppColors.gold.withValues(alpha: 0.12), height: 1),
              _buildInfoRow('Decided To', match.tossDecision?.label ?? '-'),
              Divider(color: AppColors.gold.withValues(alpha: 0.12), height: 1),
              _buildInfoRow('Match ID', 'sim#${match.id ?? 0}'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSquadCard(String teamName, List<TeamPlayer> xi) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${teamName.toUpperCase()} — PLAYING XI',
            style: const TextStyle(
              color: AppColors.gold,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.6,
            ),
          ),
          Divider(color: AppColors.gold.withValues(alpha: 0.2)),
          ...xi.map((tp) {
            final tags = <String>[];
            if (tp.isCaptain) tags.add('C');
            if (tp.isWicketKeeper) tags.add('WK');
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  PlayerAvatar(
                    photoPath: tp.player.photoPath,
                    jerseyNumber: tp.player.jerseyNumber,
                    size: 32,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tags.isEmpty
                          ? tp.player.name
                          : '${tp.player.name} (${tags.join('/')})',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    tp.player.battingStyleLabel,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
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

  Widget _buildMatchSquadSubTab(CricketMatch match) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        _buildSquadCard(match.teamAName, _teamAXI),
        const SizedBox(height: 14),
        _buildSquadCard(match.teamBName, _teamBXI),
      ],
    );
  }

  Widget _buildPlaceholderTab(String title, String subtitle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: AppColors.gold,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Match Centre',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: AppColors.gold,
          indicatorWeight: 2.5,
          labelColor: AppColors.gold,
          unselectedLabelColor: AppColors.textMuted,
          dividerColor: AppColors.goldBorder,
          labelStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.4,
          ),
          tabs: const [
            Tab(text: 'Scoring'),
            Tab(text: 'Scorecard'),
            Tab(text: 'Stats'),
            Tab(text: 'Super Stars'),
            Tab(text: 'Balls'),
            Tab(text: 'Info'),
          ],
        ),
      ),
      body: _isLoading || _controller == null
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildScoringTab(),
                _buildScorecardTab(),
                _buildPlaceholderTab(
                  'Match Charts',
                  'Over Comparison (Manhattan) & Run Comparison (Worm) charts arrive next in P5-T3.',
                ),
                _buildPlaceholderTab(
                  'Super Stars',
                  'Live Match Rating leaderboard & Player of the Match (POTM) crown arrive next in P5-T3.',
                ),
                _buildBallsTab(),
                _buildInfoTab(),
              ],
            ),
    );
  }
}

class _MiniCol extends StatelessWidget {
  final String text;
  final double width;
  final bool isHeader;
  final Color? color;

  const _MiniCol(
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
          fontSize: isHeader ? 11 : 12,
          fontWeight: isHeader ? FontWeight.bold : FontWeight.w500,
        ),
      ),
    );
  }
}
