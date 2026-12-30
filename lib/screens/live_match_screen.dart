import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'dart:math' as math;

import '../engine/stats_repository.dart';
import '../widgets/team_comparison_widget.dart';
import '../engine/rating_engine.dart';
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
import '../widgets/player_arrival_dialog.dart';
import 'player_profile_screen.dart';
import '../engine/match_pdf_exporter.dart';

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

  Future<void> _persistChain = Future.value();
  bool _isFinalizing = false;

  bool _isExportingPdf = false;

  Future<void> _exportMatchReportPdf() async {
    final ctrl = _controller;
    final match = _match;
    if (ctrl == null || match == null || _isExportingPdf) return;
    if (ctrl.phase != LiveMatchPhase.completed &&
        ctrl.phase != LiveMatchPhase.abandoned) {
      return;
    }

    setState(() => _isExportingPdf = true);
    try {
      final result = await MatchPdfExporter.exportAndSave(
        match: match,
        tournament: widget.tournament,
        councilName: widget.councilName,
        controller: ctrl,
        teamAXI: _teamAXI,
        teamBXI: _teamBXI,
      );
      if (!mounted) return;
      if (result.cancelled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Match report export cancelled.')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved ${result.fileName} (${result.sizeLabel})'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to export PDF: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  // Sub-tab states
  int _scorecardInningsIdx = 0;
  int _ballsInningsIdx = 0;
  int _infoSubTabIndex = 0; // 0=INFO, 1=SQUAD, 2=COMPARE, 3=HEAD TO HEAD
  int _superStarsFilterIdx = 0; // 0 = All Players, 1 = Team A, 2 = Team B
  bool _compareAllFormats = false;
  TeamComparisonData? _overallCompare;
  TeamComparisonData? _h2hCompare;
  bool _loadingCompare = false;

  bool _showArrivalCards = true;

  Future<void> _triggerOpenersArrival(int strikerId, int nonStrikerId) async {
    final ctrl = _controller;
    final match = _match;
    if (!_showArrivalCards || ctrl == null || match == null || !mounted) return;
    final inn = ctrl.currentInnings;
    await showOpenersArrivalDialog(
      context: context,
      strikerId: strikerId,
      nonStrikerId: nonStrikerId,
      councilId: widget.tournament.councilId,
      editionId: match.editionId,
      format: match.format,
      matchStage: match.matchStage,
      matchTitle: match.matchTitle,
      opponentTeamId: inn.bowlingTeamId,
      opponentShort: inn.bowlingTeamShort,
      teamShort: inn.battingTeamShort,
      isSuperOver: inn.isSuperOver,
    );
  }

  Future<void> _triggerBatterArrival(
    int batterId, {
    bool forceShow = false,
  }) async {
    final ctrl = _controller;
    final match = _match;
    if ((!_showArrivalCards && !forceShow) ||
        ctrl == null ||
        match == null ||
        !mounted) {
      return;
    }
    final inn = ctrl.currentInnings;
    await showPlayerArrivalDialog(
      context: context,
      playerId: batterId,
      councilId: widget.tournament.councilId,
      editionId: match.editionId,
      format: match.format,
      matchStage: match.matchStage,
      matchTitle: match.matchTitle,
      opponentTeamId: inn.bowlingTeamId,
      opponentShort: inn.bowlingTeamShort,
      teamShort: inn.battingTeamShort,
      isBowlingMode: false,
      isSuperOver: inn.isSuperOver,
      customBanner: forceShow ? 'BATTER AT THE CREASE' : null,
    );
  }

  Future<void> _triggerBowlerArrival(
    int bowlerId, {
    bool forceShow = false,
  }) async {
    final ctrl = _controller;
    final match = _match;
    if ((!_showArrivalCards && !forceShow) ||
        ctrl == null ||
        match == null ||
        !mounted) {
      return;
    }
    final inn = ctrl.currentInnings;
    await showPlayerArrivalDialog(
      context: context,
      playerId: bowlerId,
      councilId: widget.tournament.councilId,
      editionId: match.editionId,
      format: match.format,
      matchStage: match.matchStage,
      matchTitle: match.matchTitle,
      opponentTeamId: inn.battingTeamId,
      opponentShort: inn.battingTeamShort,
      teamShort: inn.bowlingTeamShort,
      isBowlingMode: true,
      isSuperOver: inn.isSuperOver,
      customBanner: forceShow ? 'CURRENT BOWLER' : null,
    );
  }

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
      ctrl.syncBowlerRoles(teamAXI: teamAXI, teamBXI: teamBXI);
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
    _loadCompareData(match);
  }

  Future<void> _persistState() {
    final ctrl = _controller;
    if (ctrl == null) return Future.value();

    final jsonStr = ctrl.toJsonString();
    final isEnding =
        (ctrl.phase == LiveMatchPhase.completed ||
            ctrl.phase == LiveMatchPhase.abandoned) &&
        !_hasCommittedFinal;

    if (isEnding) {
      _hasCommittedFinal = true;
      if (mounted) setState(() => _isFinalizing = true);
      final status = ctrl.phase == LiveMatchPhase.abandoned
          ? MatchStatus.abandoned
          : MatchStatus.completed;
      final resultType = ctrl.resultType ?? 'normal';
      final winnerTeamId = ctrl.winnerTeamId;
      final resultSummary = ctrl.resultSummary ?? '';
      final inningsRows = ctrl.buildDbInningsRows();
      final playerStatRows = ctrl.buildDbPlayerStatRows();
      final potmPlayerId = ctrl.computePotmPlayerId();

      _persistChain = _persistChain.then((_) async {
        try {
          await DatabaseHelper.instance.finalizeMatch(
            matchId: widget.matchId,
            status: status,
            resultType: resultType,
            winnerTeamId: winnerTeamId,
            resultSummary: resultSummary,
            liveStateJson: jsonStr,
            inningsRows: inningsRows,
            playerStatRows: playerStatRows,
            potmPlayerId: potmPlayerId,
          );
          final refreshed = await DatabaseHelper.instance.getMatchById(
            widget.matchId,
          );
          if (mounted && refreshed != null) {
            setState(() => _match = refreshed);
            _loadCompareData(refreshed);
          }
        } finally {
          if (mounted) setState(() => _isFinalizing = false);
        }
      });
    } else {
      _persistChain = _persistChain.then((_) async {
        await DatabaseHelper.instance.saveMatchLiveState(
          widget.matchId,
          jsonStr,
        );
      });
    }

    return _persistChain;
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
                            final sId = pickedStriker!;
                            final nsId = pickedNonStriker!;
                            Navigator.pop(sheetCtx);
                            setState(() {
                              ctrl.selectOpeners(sId, nsId);
                            });
                            _persistState();
                            _triggerOpenersArrival(sId, nsId);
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
      await _triggerBatterArrival(picked);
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
      final isFirstSpellInInnings = ctrl.currentInnings.bowlers
          .where((b) => b.playerId == picked)
          .every((b) => b.balls == 0 && b.runsConceded == 0);
      setState(() => ctrl.selectBowler(picked));
      _persistState();
      if (isFirstSpellInInnings) {
        await _triggerBowlerArrival(picked);
      }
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
    final canEditLiveState =
        isLive &&
        ctrl.phase == LiveMatchPhase.playing &&
        ctrl.wheelPhase == WheelPhase.delivery;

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
              if (canEditLiveState) ...[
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
              ] else if (isLive &&
                  ctrl.phase == LiveMatchPhase.playing &&
                  ctrl.wheelPhase != WheelPhase.delivery) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.goldBorder),
                  ),
                  child: const Text(
                    'Finish the active wicket spin before swapping strike or changing bowler.',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                activeThumbColor: AppColors.gold,
                secondary: const Icon(Icons.tv_rounded, color: AppColors.gold),
                title: const Text(
                  'Broadcast Arrival Cards',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Show player stats & rankings when batters/bowlers arrive',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                ),
                value: _showArrivalCards,
                onChanged: (val) {
                  Navigator.pop(sheetCtx);
                  setState(() => _showArrivalCards = val);
                },
              ),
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
    if (ctrl.phase == LiveMatchPhase.completed ||
        ctrl.phase == LiveMatchPhase.abandoned) {
      return _buildPostMatchSummaryTab(ctrl);
    }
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
                  InkWell(
                    onTap: () =>
                        _triggerBowlerArrival(bowler.playerId, forceShow: true),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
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
                          _MiniCol(
                            bowler.economy.toStringAsFixed(1),
                            width: 38,
                          ),
                        ],
                      ),
                    ),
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

  Widget _buildPostMatchSummaryTab(LiveMatchController ctrl) {
    final match = _match!;
    final mainInnings = ctrl.innings.where((i) => !i.isSuperOver).toList();
    final soInnings = ctrl.innings.where((i) => i.isSuperOver).toList();
    final isAbandoned = ctrl.phase == LiveMatchPhase.abandoned;

    final stars = ctrl.phase == LiveMatchPhase.completed
        ? ctrl.buildSuperStars()
        : <MatchSuperStar>[];
    final potm = stars.isNotEmpty ? stars.first : null;

    TeamPlayer? potmTeamPlayer;
    if (potm != null) {
      final matches = [
        ..._teamAXI,
        ..._teamBXI,
      ].where((tp) => tp.player.id == potm.playerId);
      if (matches.isNotEmpty) potmTeamPlayer = matches.first;
    }

    final winnerId = match.winnerTeamId ?? ctrl.winnerTeamId;
    final hasWinnerTeam = !isAbandoned && winnerId != null;
    final winnerIsA = winnerId == match.teamAId;
    final winnerLogo = hasWinnerTeam
        ? (winnerIsA ? match.teamALogoPath : match.teamBLogoPath)
        : null;
    final winnerShort = hasWinnerTeam
        ? (winnerIsA ? match.teamAShortName : match.teamBShortName)
        : '';

    Widget buildInningsBlock(InningsState inn, {required bool showDivider}) {
      final wonToss = match.tossWinnerId == inn.battingTeamId;
      final topBat = inn.topBatters(limit: 3);
      final topBowl = inn.topBowlers(limit: 3);
      final rowCount = math.max(topBat.length, topBowl.length);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Team Name (left) + Toss Badge  |  Score (flush right)
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        inn.battingTeamName.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    if (wonToss) ...[
                      const SizedBox(width: 6),
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'T',
                          style: TextStyle(
                            color: AppColors.gold,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${inn.runs}-${inn.wickets} (${inn.oversText})',
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (rowCount == 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'No deliveries recorded in this innings.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            )
          else
            ...List.generate(rowCount, (idx) {
              final bat = idx < topBat.length ? topBat[idx] : null;
              final bowl = idx < topBowl.length ? topBowl[idx] : null;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    // Left Half: Batter Name (left) | Runs(Balls) (right)
                    Expanded(
                      child: bat == null
                          ? const SizedBox()
                          : Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    bat.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${bat.runs}${bat.isOut ? '' : '*'}(${bat.balls})',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    color: AppColors.champagne,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                    ),
                    // Clean visual divider between Batters & Bowlers columns
                    Container(
                      width: 0.8,
                      height: 16,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: AppColors.goldBorder.withValues(alpha: 0.45),
                    ),
                    // Right Half: Bowler Name (left) | W-R (right)
                    Expanded(
                      child: bowl == null
                          ? const SizedBox()
                          : Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    bowl.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${bowl.wickets}-${bowl.runsConceded}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    color: AppColors.champagne,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              );
            }),
          if (showDivider)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Divider(
                color: AppColors.gold.withValues(alpha: 0.18),
                height: 1,
              ),
            )
          else
            const SizedBox(height: 14),
        ],
      );
    }

    // Group Super Overs by superOverNumber
    final Map<int, List<InningsState>> superOvers = {};
    for (final s in soInnings) {
      superOvers.putIfAbsent(s.superOverNumber, () => []).add(s);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Main Innings Summary Card
          Container(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 2),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (mainInnings.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 14),
                    child: Text(
                      'No main innings recorded.',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  )
                else
                  ...mainInnings.asMap().entries.map(
                    (e) => buildInningsBlock(
                      e.value,
                      showDivider: e.key < mainInnings.length - 1,
                    ),
                  ),
              ],
            ),
          ),

          // 2. Super Over Summary Strip (only if played)
          if (superOvers.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.goldBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: superOvers.entries.map((e) {
                  final summary = e.value
                      .map(
                        (s) =>
                            '${s.battingTeamShort} ${s.runs}-${s.wickets} (${s.oversText})',
                      )
                      .join('  vs  ');
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      'Super Over${superOvers.length > 1 ? ' #${e.key}' : ''}:  $summary',
                      style: const TextStyle(
                        color: AppColors.champagne,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],

          const SizedBox(height: 16),

          // 3. Result / Winner & Player Of The Match Card
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isAbandoned
                    ? AppColors.danger.withValues(alpha: 0.55)
                    : AppColors.goldBorder,
              ),
            ),
            child: Column(
              children: [
                // Winner / Result Row
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      if (hasWinnerTeam)
                        _buildTeamBadge(winnerLogo, winnerShort)
                      else
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceElevated,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isAbandoned
                                  ? AppColors.danger
                                  : AppColors.gold,
                              width: 1.5,
                            ),
                          ),
                          child: Icon(
                            isAbandoned
                                ? Icons.cancel_outlined
                                : Icons.balance_rounded,
                            color: isAbandoned
                                ? AppColors.danger
                                : AppColors.gold,
                            size: 28,
                          ),
                        ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hasWinnerTeam ? 'Winner' : 'Result',
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ctrl.resultSummary ??
                                  match.resultSummary ??
                                  'Match Finished',
                              style: TextStyle(
                                color: isAbandoned
                                    ? AppColors.danger
                                    : AppColors.textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Player Of The Match Row (only for completed matches)
                if (potm != null) ...[
                  Divider(
                    color: AppColors.gold.withValues(alpha: 0.18),
                    height: 1,
                  ),
                  InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PlayerProfileScreen(
                            playerId: potm.playerId,
                            initialCouncilId: widget.tournament.councilId,
                            initialFormat: match.format,
                          ),
                        ),
                      );
                    },
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          PlayerAvatar(
                            photoPath: potmTeamPlayer?.player.photoPath,
                            jerseyNumber:
                                potmTeamPlayer?.player.jerseyNumber ?? 0,
                            size: 58,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Player Of The Match',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  potm.playerName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${_formatStarContribution(potm)}  •  ${potm.totalPoints.toStringAsFixed(0)} pts',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.champagne,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: AppColors.gold,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _isExportingPdf ? null : _exportMatchReportPdf,
              icon: _isExportingPdf
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: Text(
                _isExportingPdf
                    ? 'Generating PDF...'
                    : 'Save Match Report (PDF)',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.gold,
                side: const BorderSide(color: AppColors.gold),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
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
            if (ctrl.phase == LiveMatchPhase.completed) ...[
              Builder(
                builder: (_) {
                  final stars = ctrl.buildSuperStars();
                  if (stars.isEmpty) return const SizedBox.shrink();
                  final potm = stars.first;
                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.goldBorder),
                      ),
                      child: Text(
                        'Player of the Match: ${potm.playerName} (${potm.totalPoints.toStringAsFixed(0)} pts)',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.champagne,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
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
    return InkWell(
      onTap: () => _triggerBatterArrival(b.playerId, forceShow: true),
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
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

    final fowList = inn.buildFallOfWickets();
    final isInningsDone =
        inn.isCompleted ||
        ctrl.phase == LiveMatchPhase.completed ||
        ctrl.phase == LiveMatchPhase.abandoned;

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
                        '${isInningsDone ? 'Did Not Bat' : 'Yet To Bat'}: ${yetToBat.map((b) => b.name).join(', ')}',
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

              if (fowList.isNotEmpty) ...[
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
                      const Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Fall Of Wickets',
                              style: TextStyle(
                                color: AppColors.gold,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          _MiniCol('Score', width: 48, isHeader: true),
                          _MiniCol('Over', width: 40, isHeader: true),
                        ],
                      ),
                      Divider(color: AppColors.gold.withValues(alpha: 0.2)),
                      ...fowList.asMap().entries.map((entry) {
                        final f = entry.value;
                        final isLast = entry.key == fowList.length - 1;
                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            border: isLast
                                ? null
                                : Border(
                                    bottom: BorderSide(
                                      color: AppColors.gold.withValues(
                                        alpha: 0.10,
                                      ),
                                      width: 0.7,
                                    ),
                                  ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  f.batterName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              _MiniCol(
                                '${f.score}-${f.wicketNumber}',
                                width: 48,
                                color: AppColors.gold,
                              ),
                              _MiniCol(
                                f.overNotation,
                                width: 40,
                                color: AppColors.textMuted,
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],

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
                        _MiniCol('O', width: 26, isHeader: true),
                        _MiniCol('M', width: 18, isHeader: true),
                        _MiniCol('R', width: 24, isHeader: true),
                        _MiniCol('W', width: 19, isHeader: true),
                        _MiniCol('Eco', width: 33, isHeader: true),
                        _MiniCol('0s', width: 21, isHeader: true),
                        _MiniCol('WD', width: 22, isHeader: true),
                        _MiniCol('NB', width: 22, isHeader: true),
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
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              _MiniCol(bw.oversText, width: 26),
                              _MiniCol('${bw.maidens}', width: 18),
                              _MiniCol('${bw.runsConceded}', width: 24),
                              _MiniCol(
                                '${bw.wickets}',
                                width: 19,
                                color: AppColors.gold,
                              ),
                              _MiniCol(
                                bw.economy.toStringAsFixed(1),
                                width: 33,
                              ),
                              _MiniCol('${bw.dotBalls}', width: 21),
                              _MiniCol('${bw.wides}', width: 22),
                              _MiniCol('${bw.noBalls}', width: 22),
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
  // TAB 3: STATS (Over Comparison Manhattan + Run Comparison Worm)
  // ===========================================================================
  Widget _buildStatsTab() {
    final ctrl = _controller!;
    final mainInnings = ctrl.innings.where((i) => !i.isSuperOver).toList();
    if (mainInnings.isEmpty) {
      return _buildPlaceholderTab(
        'Match Charts',
        'Start bowling deliveries to populate Over & Run Comparison charts.',
      );
    }

    final inn1 = mainInnings[0];
    final inn2 = mainInnings.length > 1 ? mainInnings[1] : null;
    final totalOversPlayed = math.max(
      inn1.overRuns.length,
      inn2?.overRuns.length ?? 0,
    );

    if (totalOversPlayed == 0) {
      return _buildPlaceholderTab(
        'Match Charts',
        'Bowl the first ball to generate Over Comparison and Run Comparison graphs.',
      );
    }

    int maxOverRun = 6;
    for (final r in inn1.overRuns) {
      if (r > maxOverRun) maxOverRun = r;
    }
    if (inn2 != null) {
      for (final r in inn2.overRuns) {
        if (r > maxOverRun) maxOverRun = r;
      }
    }
    final yMaxOver = ((maxOverRun / 4).ceil() * 4).clamp(8, 60);

    // Build cumulative worm series + wicket over markers
    List<int> buildCumulative(InningsState inn) {
      final list = <int>[0];
      int sum = 0;
      for (final r in inn.overRuns) {
        sum += r;
        list.add(sum);
      }
      return list;
    }

    Set<int> buildWicketOvers(InningsState inn) {
      final set = <int>{};
      for (final b in inn.ballsLog) {
        if (b.isWicket) set.add(b.overNumber);
      }
      return set;
    }

    final cum1 = buildCumulative(inn1);
    final cum2 = inn2 != null ? buildCumulative(inn2) : <int>[];
    final wkt1 = buildWicketOvers(inn1);
    final wkt2 = inn2 != null ? buildWicketOvers(inn2) : <int>{};

    final xMaxOvers = math.max(
      inn1.oversLimit ?? totalOversPlayed,
      totalOversPlayed,
    );

    // Milestone checkpoints (e.g. 4, 8, 12, 16, 20 for T20)
    final checkpoints = <int>[];
    if (xMaxOvers <= 5) {
      for (int i = 1; i <= xMaxOvers; i++) {
        checkpoints.add(i);
      }
    } else {
      for (int k = 1; k <= 5; k++) {
        final ov = ((xMaxOvers * k) / 5).round();
        if (ov > 0 && !checkpoints.contains(ov)) checkpoints.add(ov);
      }
    }

    String checkpointScore(InningsState? inn, int ov) {
      if (inn == null) return '-';
      final completedOvers = inn.legalBalls ~/ 6;
      if (completedOvers < ov && !inn.isCompleted) return '-';
      if (inn.overRuns.length < ov) return '-';
      int runsAt = 0;
      for (int i = 0; i < ov; i++) {
        runsAt += inn.overRuns[i];
      }
      final wktsAt = inn.ballsLog
          .where((b) => b.overNumber <= ov && b.isWicket)
          .length;
      return '$runsAt/$wktsAt';
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        // Team Legend
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.goldBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildChartLegendDot(inn1.battingTeamName, AppColors.gold),
              if (inn2 != null) ...[
                const SizedBox(width: 20),
                _buildChartLegendDot(inn2.battingTeamName, AppColors.silver),
              ],
            ],
          ),
        ),

        const SizedBox(height: 14),

        // 1. Over Comparison (Manhattan Bar Chart)
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.goldBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                color: AppColors.surfaceElevated,
                child: const Text(
                  'Over Comparison',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(totalOversPlayed, (idx) {
                      final ovNum = idx + 1;
                      final r1 = idx < inn1.overRuns.length
                          ? inn1.overRuns[idx]
                          : null;
                      final r2 = (inn2 != null && idx < inn2.overRuns.length)
                          ? inn2.overRuns[idx]
                          : null;
                      final hasW1 = wkt1.contains(ovNum);
                      final hasW2 = wkt2.contains(ovNum);

                      Widget bar(int? runs, Color color, bool hasWicket) {
                        if (runs == null) return const SizedBox(width: 14);
                        final h = ((runs / yMaxOver) * 120.0).clamp(6.0, 120.0);
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (hasWicket)
                              Container(
                                width: 7,
                                height: 7,
                                margin: const EdgeInsets.only(bottom: 3),
                                decoration: const BoxDecoration(
                                  color: AppColors.danger,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            Text(
                              '$runs',
                              style: TextStyle(
                                color: color,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Container(
                              width: inn2 == null ? 22 : 13,
                              height: h,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    color,
                                    color.withValues(alpha: 0.45),
                                  ],
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                ),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(5),
                                ),
                              ),
                            ),
                          ],
                        );
                      }

                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            SizedBox(
                              height: 150,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  bar(r1, AppColors.gold, hasW1),
                                  if (inn2 != null) ...[
                                    const SizedBox(width: 3),
                                    bar(r2, AppColors.silver, hasW2),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.goldBorder),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '$ovNum',
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 2. Run Comparison (Worm Line Chart + Milestone Strip)
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.goldBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                color: AppColors.surfaceElevated,
                child: const Text(
                  'Run Comparison',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 16, 12),
                child: SizedBox(
                  height: 210,
                  child: CustomPaint(
                    size: const Size(double.infinity, 210),
                    painter: _WormChartPainter(
                      series1: cum1,
                      series2: cum2,
                      wicketOvers1: wkt1,
                      wicketOvers2: wkt2,
                      maxOvers: xMaxOvers,
                    ),
                  ),
                ),
              ),
              // Milestone Comparison Table
              Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const SizedBox(
                          width: 44,
                          child: Text(
                            'Ov',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        ...checkpoints.map(
                          (ov) => Expanded(
                            child: Text(
                              '$ov',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.gold,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          width: 44,
                          child: Text(
                            inn1.battingTeamShort,
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        ...checkpoints.map(
                          (ov) => Expanded(
                            child: Text(
                              checkpointScore(inn1, ov),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (inn2 != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          SizedBox(
                            width: 44,
                            child: Text(
                              inn2.battingTeamShort,
                              style: const TextStyle(
                                color: AppColors.silver,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          ...checkpoints.map(
                            (ov) => Expanded(
                              child: Text(
                                checkpointScore(inn2, ov),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildChartLegendDot(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 4: SUPER STARS (Live Match Impact Rating & POTM)
  // ===========================================================================
  Widget _buildSuperStarsTab() {
    final ctrl = _controller!;
    final match = _match!;
    final allStars = ctrl.buildSuperStars();

    final filtered = switch (_superStarsFilterIdx) {
      1 => allStars.where((s) => s.teamId == match.teamAId).toList(),
      2 => allStars.where((s) => s.teamId == match.teamBId).toList(),
      _ => allStars,
    };

    final filters = ['All Players', match.teamAShortName, match.teamBShortName];
    final leader = allStars.isNotEmpty ? allStars.first : null;

    return Column(
      children: [
        // Filter Bar: All Players | Team A | Team B
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: List.generate(filters.length, (i) {
              final selected = _superStarsFilterIdx == i;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _superStarsFilterIdx = i),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.gold : AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected ? AppColors.gold : AppColors.goldBorder,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      filters[i],
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? Colors.black : AppColors.textPrimary,
                        fontSize: 12,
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
          child: filtered.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      'No player impact ratings yet.\nSpin deliveries to watch Super Stars climb!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                  children: [
                    // Highlighted POTM / Live MVP Leader Card
                    if (leader != null && _superStarsFilterIdx == 0)
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppColors.gold.withValues(alpha: 0.22),
                              AppColors.surface,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.gold, width: 1.5),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: const BoxDecoration(
                                color: AppColors.gold,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.workspace_premium,
                                color: Colors.black,
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ctrl.phase == LiveMatchPhase.completed
                                        ? 'PLAYER OF THE MATCH'
                                        : 'LIVE MVP LEADER',
                                    style: const TextStyle(
                                      color: AppColors.gold,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${leader.playerName} (${leader.teamShort})',
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    _formatStarContribution(leader),
                                    style: const TextStyle(
                                      color: AppColors.champagne,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  leader.totalPoints.toStringAsFixed(0),
                                  style: const TextStyle(
                                    color: AppColors.gold,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const Text(
                                  'PTS',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                    // Ranked Super Stars List
                    ...filtered.asMap().entries.map((entry) {
                      final rank = entry.key + 1;
                      final star = entry.value;
                      final accent = switch (rank) {
                        1 => AppColors.gold,
                        2 => AppColors.silver,
                        3 => AppColors.bronze,
                        _ => AppColors.goldBorder,
                      };

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: rank <= 3
                                ? accent.withValues(alpha: 0.7)
                                : AppColors.goldBorder,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: rank <= 3
                                    ? accent.withValues(alpha: 0.2)
                                    : AppColors.surfaceElevated,
                                shape: BoxShape.circle,
                                border: Border.all(color: accent),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '$rank',
                                style: TextStyle(
                                  color: rank <= 3
                                      ? accent
                                      : AppColors.textMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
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
                                          star.playerName,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: AppColors.textPrimary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        star.teamShort,
                                        style: const TextStyle(
                                          color: AppColors.gold,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    _formatStarContribution(star),
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${star.totalPoints.toStringAsFixed(0)} pts',
                              style: TextStyle(
                                color: rank <= 3
                                    ? accent
                                    : AppColors.textPrimary,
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
        ),
      ],
    );
  }

  String _formatStarContribution(MatchSuperStar star) {
    final parts = <String>[];
    if (star.battingSummary != null) parts.add('Bat ${star.battingSummary}');
    if (star.bowlingSummary != null) parts.add('Bowl ${star.bowlingSummary}');
    if (star.fieldingSummary != null) {
      parts.add('Field ${star.fieldingSummary}');
    }
    return parts.isEmpty ? 'Participated' : parts.join('  •  ');
  }

  // ===========================================================================
  // TAB 5: BALLS (Over-by-Over Commentary Feed)
  // ===========================================================================
  Widget _buildBallsTab() {
    final ctrl = _controller!;
    final safeIdx = _ballsInningsIdx.clamp(0, ctrl.innings.length - 1);
    final inn = ctrl.innings[safeIdx];
    final overSummaries = inn.buildOverSummaries().reversed.toList();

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
          child: overSummaries.isEmpty
              ? const Center(
                  child: Text(
                    'No deliveries bowled in this innings yet.',
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                  itemCount: overSummaries.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final ov = overSummaries[index];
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
                                'OVER ${ov.overNumber}  •  ${ov.overRuns} Runs',
                                style: const TextStyle(
                                  color: AppColors.gold,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Score ${ov.scoreAfter}-${ov.wicketsAfter}',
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
                              children: ov.balls.map(_buildBallBubble).toList(),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Over-End Bowler & Active Crease Batters Snapshot
                          // Over-End Active Batters & Bowler Snapshot
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppColors.goldBorder.withValues(
                                  alpha: 0.55,
                                ),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // Left: Batters (Name left, R(B) flush right)
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: ov.battersAtCrease
                                        .asMap()
                                        .entries
                                        .map((entry) {
                                          final bt = entry.value;
                                          return Padding(
                                            padding: EdgeInsets.only(
                                              top: entry.key == 0 ? 0 : 4,
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    bt.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color:
                                                          AppColors.textPrimary,
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  bt.formatted,
                                                  textAlign: TextAlign.right,
                                                  style: const TextStyle(
                                                    color: AppColors.champagne,
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        })
                                        .toList(),
                                  ),
                                ),
                                // Vertical Divider
                                Container(
                                  width: 0.8,
                                  height: ov.battersAtCrease.length > 1
                                      ? 34
                                      : 20,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  color: AppColors.goldBorder.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                                // Right: Bowler Name & Figures
                                Expanded(
                                  flex: 2,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        ov.bowlerName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(
                                          color: AppColors.textPrimary,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        ov.bowlerFigures,
                                        style: const TextStyle(
                                          color: AppColors.gold,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Divider(
                            color: AppColors.gold.withValues(alpha: 0.2),
                            height: 18,
                          ),
                          // Reverse chronological deliveries inside the over
                          ...ov.balls.reversed.map(
                            (b) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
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
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${inn.bowlerNameById(b.bowlerId)} to ${inn.batterNameById(b.batterId)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${b.scoreAfter}-${b.wicketsAfter}',
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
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
            2 => _buildCompareSubTab(match, isHeadToHead: false),
            _ => _buildCompareSubTab(match, isHeadToHead: true),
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
        border: hasFile ? null : Border.all(color: AppColors.gold, width: 1.5),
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

  Future<void> _loadCompareData(CricketMatch match) async {
    setState(() => _loadingCompare = true);
    try {
      final fmt = _compareAllFormats ? null : match.format;
      final overall = await StatsRepository.loadTeamComparison(
        teamAId: match.teamAId,
        teamAName: match.teamAName,
        teamAShort: match.teamAShortName,
        teamBId: match.teamBId,
        teamBName: match.teamBName,
        teamBShort: match.teamBShortName,
        headToHeadOnly: false,
        format: fmt,
      );
      final h2h = await StatsRepository.loadTeamComparison(
        teamAId: match.teamAId,
        teamAName: match.teamAName,
        teamAShort: match.teamAShortName,
        teamBId: match.teamBId,
        teamBName: match.teamBName,
        teamBShort: match.teamBShortName,
        headToHeadOnly: true,
        format: fmt,
      );
      if (!mounted) return;
      setState(() {
        _overallCompare = overall;
        _h2hCompare = h2h;
      });
    } finally {
      if (mounted) setState(() => _loadingCompare = false);
    }
  }

  Widget _buildCompareSubTab(CricketMatch match, {required bool isHeadToHead}) {
    final data = isHeadToHead ? _h2hCompare : _overallCompare;
    final formatOnlyLabel = '${match.format.label} Only';

    Widget scopePill(String label, bool allFormats) {
      final selected = _compareAllFormats == allFormats;
      return GestureDetector(
        onTap: () {
          if (_compareAllFormats == allFormats) return;
          setState(() => _compareAllFormats = allFormats);
          _loadCompareData(match);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.gold : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            scopePill(formatOnlyLabel, false),
            const SizedBox(width: 10),
            scopePill('All Formats', true),
          ],
        ),
        const SizedBox(height: 12),
        if (_loadingCompare || data == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          TeamComparisonWidget(
            data: data,
            emptyMessage: isHeadToHead
                ? '${match.teamAName} and ${match.teamBName} have no completed ${_compareAllFormats ? '' : '${match.format.label} '}head-to-head matches yet.'
                : 'No completed ${_compareAllFormats ? '' : '${match.format.label} '}matches recorded yet for these teams.',
          ),
      ],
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
    return PopScope(
      canPop: !_isFinalizing,
      child: Scaffold(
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
                  _buildStatsTab(),
                  _buildSuperStarsTab(),
                  _buildBallsTab(),
                  _buildInfoTab(),
                ],
              ),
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
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          color:
              color ?? (isHeader ? AppColors.textMuted : AppColors.textPrimary),
          fontSize: isHeader ? 10.5 : 11.5,
          fontWeight: isHeader ? FontWeight.bold : FontWeight.w500,
        ),
      ),
    );
  }
}

class _WormChartPainter extends CustomPainter {
  final List<int> series1;
  final List<int> series2;
  final Set<int> wicketOvers1;
  final Set<int> wicketOvers2;
  final int maxOvers;

  _WormChartPainter({
    required this.series1,
    required this.series2,
    required this.wicketOvers1,
    required this.wicketOvers2,
    required this.maxOvers,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 36.0;
    const rightPad = 10.0;
    const topPad = 12.0;
    const bottomPad = 24.0;

    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;
    if (chartW <= 0 || chartH <= 0) return;

    int maxRuns = 20;
    for (final v in series1) {
      if (v > maxRuns) maxRuns = v;
    }
    for (final v in series2) {
      if (v > maxRuns) maxRuns = v;
    }
    final yMax = ((maxRuns / 20).ceil() * 20).clamp(20, 1000);
    final xMax = math.max(maxOvers, 1);

    final gridPaint = Paint()
      ..color = AppColors.gold.withValues(alpha: 0.14)
      ..strokeWidth = 1.0;

    // Horizontal grid lines + Y labels (5 steps)
    for (int i = 0; i <= 4; i++) {
      final frac = i / 4.0;
      final y = topPad + chartH - (frac * chartH);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + chartW, y),
        gridPaint,
      );

      final val = (yMax * frac).round();
      final tp = TextPainter(
        text: TextSpan(
          text: '$val',
          style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    // X-axis over labels
    final xTicks = xMax <= 5 ? xMax : 5;
    for (int i = 0; i <= xTicks; i++) {
      final ov = ((xMax * i) / xTicks).round();
      final x = leftPad + (ov / xMax) * chartW;
      final tp = TextPainter(
        text: TextSpan(
          text: '$ov',
          style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, topPad + chartH + 6));
    }

    void drawSeries(List<int> data, Set<int> wktOvers, Color color) {
      if (data.length < 2) return;
      final linePaint = Paint()
        ..color = color
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final path = Path();
      for (int i = 0; i < data.length; i++) {
        final x = leftPad + (i / xMax) * chartW;
        final y = topPad + chartH - ((data[i] / yMax) * chartH);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, linePaint);

      // Draw wicket markers along the worm line
      final dotFill = Paint()..color = AppColors.danger;
      final dotBorder = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;

      for (final ov in wktOvers) {
        if (ov >= 0 && ov < data.length) {
          final x = leftPad + (ov / xMax) * chartW;
          final y = topPad + chartH - ((data[ov] / yMax) * chartH);
          canvas.drawCircle(Offset(x, y), 4.2, dotFill);
          canvas.drawCircle(Offset(x, y), 4.2, dotBorder);
        }
      }
    }

    drawSeries(series1, wicketOvers1, AppColors.gold);
    drawSeries(series2, wicketOvers2, AppColors.silver);
  }

  @override
  bool shouldRepaint(covariant _WormChartPainter oldDelegate) {
    return oldDelegate.maxOvers != maxOvers ||
        oldDelegate.series1.length != series1.length ||
        oldDelegate.series2.length != series2.length ||
        oldDelegate.wicketOvers1.length != wicketOvers1.length ||
        oldDelegate.wicketOvers2.length != wicketOvers2.length ||
        (series1.isNotEmpty && oldDelegate.series1.last != series1.last) ||
        (series2.isNotEmpty && oldDelegate.series2.last != series2.last);
  }
}
