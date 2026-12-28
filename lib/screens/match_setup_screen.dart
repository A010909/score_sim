import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'live_match_screen.dart';
import '../database/database_helper.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../models/tournament.dart';
import '../theme/app_colors.dart';
import 'match_squad_screen.dart';

class MatchSetupScreen extends StatefulWidget {
  final TournamentEdition tournament;
  final List<Team> eligibleTeams;
  final int? groupId;
  final bool countsForPoints;
  final MatchStage matchStage;
  final String matchTitle;
  final CricketMatch? existingFixture;
  final String councilName;

  const MatchSetupScreen({
    super.key,
    required this.tournament,
    required this.eligibleTeams,
    this.groupId,
    required this.countsForPoints,
    required this.matchStage,
    required this.matchTitle,
    this.existingFixture,
    this.councilName = '',
  });

  @override
  State<MatchSetupScreen> createState() => _MatchSetupScreenState();
}

class _MatchSetupScreenState extends State<MatchSetupScreen> {
  Team? _teamA;
  Team? _teamB;

  List<TeamPlayer> _rosterA = [];
  List<TeamPlayer> _rosterB = [];
  SelectedMatchSquad _squadA = const SelectedMatchSquad();
  SelectedMatchSquad _squadB = const SelectedMatchSquad();

  CricketFormat _selectedFormat = CricketFormat.t20;
  final TextEditingController _oversController = TextEditingController(
    text: '20',
  );
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _initExistingFixture();
  }

  @override
  void dispose() {
    _oversController.dispose();
    super.dispose();
  }

  Future<void> _initExistingFixture() async {
    final existing = widget.existingFixture;
    if (existing == null) return;

    _selectedFormat = existing.format;
    _oversController.text =
        existing.oversLimit?.toString() ??
        (existing.format.defaultOvers?.toString() ?? '');

    final foundA = widget.eligibleTeams.where((t) => t.id == existing.teamAId);
    final foundB = widget.eligibleTeams.where((t) => t.id == existing.teamBId);

    if (foundA.isNotEmpty) {
      _teamA = foundA.first;
      if (_teamA?.id != null) {
        _rosterA = await DatabaseHelper.instance.getTeamPlayers(_teamA!.id!);
        if (existing.id != null) {
          _squadA = await DatabaseHelper.instance.getSavedMatchSquad(
            existing.id!,
            _teamA!.id!,
          );
        }
      }
    }

    if (foundB.isNotEmpty) {
      _teamB = foundB.first;
      if (_teamB?.id != null) {
        _rosterB = await DatabaseHelper.instance.getTeamPlayers(_teamB!.id!);
        if (existing.id != null) {
          _squadB = await DatabaseHelper.instance.getSavedMatchSquad(
            existing.id!,
            _teamB!.id!,
          );
        }
      }
    }

    if (mounted) setState(() {});
  }

  Future<void> _pickTeam({required bool isTeamA}) async {
    final otherTeamId = isTeamA ? _teamB?.id : _teamA?.id;
    final choices = widget.eligibleTeams
        .where((t) => t.id != otherTeamId)
        .toList();

    if (choices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Need at least 2 eligible teams. Add teams first!'),
        ),
      );
      return;
    }

    final picked = await showModalBottomSheet<Team>(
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
              Text(
                isTeamA ? 'Select Team A' : 'Select Team B',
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
                  itemCount: choices.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final team = choices[index];
                    return InkWell(
                      onTap: () => Navigator.pop(context, team),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        child: Row(
                          children: [
                            _buildTeamCircle(team, size: 38),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                team.name,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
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

    if (picked == null || picked.id == null) return;
    final roster = await DatabaseHelper.instance.getTeamPlayers(picked.id!);
    if (!mounted) return;

    setState(() {
      if (isTeamA) {
        _teamA = picked;
        _rosterA = roster;
        _squadA = const SelectedMatchSquad();
      } else {
        _teamB = picked;
        _rosterB = roster;
        _squadB = const SelectedMatchSquad();
      }
    });
  }

  Future<void> _openSquadSelector({required bool isTeamA}) async {
    final team = isTeamA ? _teamA : _teamB;
    if (team == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Select ${isTeamA ? 'Team A' : 'Team B'} first.'),
        ),
      );
      return;
    }

    final result = await Navigator.push<SelectedMatchSquad>(
      context,
      MaterialPageRoute(
        builder: (_) => MatchSquadScreen(
          team: team,
          roster: isTeamA ? _rosterA : _rosterB,
          initialSquad: isTeamA ? _squadA : _squadB,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        if (isTeamA) {
          _squadA = result;
        } else {
          _squadB = result;
        }
      });
    }
  }

  int? _resolveOversLimit() {
    if (_selectedFormat == CricketFormat.test) return null;
    final parsed = int.tryParse(_oversController.text.trim());
    if (parsed == null || parsed < 1) return _selectedFormat.defaultOvers;
    return parsed;
  }

  bool _validateTeamsSelected() {
    if (_teamA == null || _teamB == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select both Team A and Team B.')),
      );
      return false;
    }
    return true;
  }

  Future<void> _saveFixture() async {
    if (!_validateTeamsSelected() ||
        widget.tournament.id == null ||
        _teamA?.id == null ||
        _teamB?.id == null) {
      return;
    }

    setState(() => _isSaving = true);

    await DatabaseHelper.instance.saveMatchWithSquads(
      existingMatchId: widget.existingFixture?.id,
      editionId: widget.tournament.id!,
      groupId: widget.groupId,
      countsForPoints: widget.countsForPoints,
      matchStage: widget.matchStage,
      matchTitle: widget.matchTitle,
      format: _selectedFormat,
      oversLimit: _resolveOversLimit(),
      year: widget.tournament.year,
      teamAId: _teamA!.id!,
      teamBId: _teamB!.id!,
      status: MatchStatus.scheduled,
      teamARoster: _rosterA,
      teamASquad: _squadA,
      teamBRoster: _rosterB,
      teamBSquad: _squadB,
    );

    if (mounted) {
      Navigator.pop(context, 'saved');
    }
  }

  Future<void> _handleStartMatch() async {
    if (!_validateTeamsSelected() ||
        widget.tournament.id == null ||
        _teamA?.id == null ||
        _teamB?.id == null) {
      return;
    }

    // STRICT 11-PLAYER RULE ENFORCEMENT
    if (!_squadA.isValidXI || !_squadB.isValidXI) {
      final issues = <String>[];
      if (!_squadA.isValidXI) {
        issues.add(
          '• ${_teamA!.name}: ${_squadA.playingXiIds.length}/11 selected'
          '${_rosterA.length < 11 ? ' (roster has only ${_rosterA.length} players)' : ''}',
        );
      }
      if (!_squadB.isValidXI) {
        issues.add(
          '• ${_teamB!.name}: ${_squadB.playingXiIds.length}/11 selected'
          '${_rosterB.length < 11 ? ' (roster has only ${_rosterB.length} players)' : ''}',
        );
      }

      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(
            'Strict 11-Player Rule',
            style: TextStyle(color: AppColors.gold),
          ),
          content: Text(
            'Both teams must have exactly 11 players in their Playing XI before starting a match:\n\n${issues.join('\n')}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    // OPEN TOSS DIALOG (Who won toss & chose Bat/Bowl)
    int? tossWinnerId = _teamA!.id;
    TossDecision tossDecision = TossDecision.bat;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Widget teamChoiceCard(Team team) {
              final selected = tossWinnerId == team.id;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setDialogState(() => tossWinnerId = team.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.gold.withValues(alpha: 0.18)
                          : AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? AppColors.gold : AppColors.goldBorder,
                        width: selected ? 1.6 : 1.0,
                      ),
                    ),
                    child: Column(
                      children: [
                        _buildTeamCircle(team, size: 42),
                        const SizedBox(height: 6),
                        Text(
                          team.shortName,
                          style: TextStyle(
                            color: selected
                                ? AppColors.gold
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return AlertDialog(
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Toss',
                    style: TextStyle(
                      color: AppColors.gold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      final rng = Random();
                      setDialogState(() {
                        tossWinnerId = rng.nextBool() ? _teamA!.id : _teamB!.id;
                      });
                    },
                    icon: const Icon(Icons.casino_outlined, size: 18),
                    label: const Text('Flip Coin'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.gold,
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Who won the toss?',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      teamChoiceCard(_teamA!),
                      const SizedBox(width: 10),
                      teamChoiceCard(_teamB!),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Elected to:',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: TossDecision.values.map((decision) {
                      final selected = tossDecision == decision;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: decision == TossDecision.bat ? 8 : 0,
                            left: decision == TossDecision.bowl ? 8 : 0,
                          ),
                          child: ChoiceChip(
                            label: Center(
                              child: Text(
                                decision == TossDecision.bat ? 'BAT' : 'BOWL',
                              ),
                            ),
                            selected: selected,
                            selectedColor: AppColors.gold,
                            backgroundColor: AppColors.surfaceElevated,
                            labelStyle: TextStyle(
                              color: selected
                                  ? Colors.black
                                  : AppColors.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                            onSelected: (_) =>
                                setDialogState(() => tossDecision = decision),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text(
                    'Begin Match',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || tossWinnerId == null) return;

    setState(() => _isSaving = true);

    final matchId = await DatabaseHelper.instance.saveMatchWithSquads(
      existingMatchId: widget.existingFixture?.id,
      editionId: widget.tournament.id!,
      groupId: widget.groupId,
      countsForPoints: widget.countsForPoints,
      matchStage: widget.matchStage,
      matchTitle: widget.matchTitle,
      format: _selectedFormat,
      oversLimit: _resolveOversLimit(),
      year: widget.tournament.year,
      teamAId: _teamA!.id!,
      teamBId: _teamB!.id!,
      tossWinnerId: tossWinnerId,
      tossDecision: tossDecision,
      status: MatchStatus.ongoing,
      teamARoster: _rosterA,
      teamASquad: _squadA,
      teamBRoster: _rosterB,
      teamBSquad: _squadB,
    );

    if (mounted) {
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => LiveMatchScreen(
            matchId: matchId,
            tournament: widget.tournament,
            councilName: widget.councilName,
          ),
        ),
      );
    }
  }

  Future<void> _confirmDeleteFixture() async {
    final existingId = widget.existingFixture?.id;
    if (existingId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Fixture?'),
        content: const Text('Remove this scheduled match permanently?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await DatabaseHelper.instance.deleteMatch(existingId);
      if (mounted) Navigator.pop(context, 'deleted');
    }
  }

  Widget _buildTeamCircle(Team? team, {double size = 90}) {
    if (team == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.gold, width: 1.6),
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.add, color: AppColors.gold, size: 34),
      );
    }

    final hasLogo = team.logoPath != null && File(team.logoPath!).existsSync();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        shape: BoxShape.circle,
        border: hasLogo ? null : Border.all(color: AppColors.gold, width: 1.8),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasLogo
          ? Image.file(
              File(team.logoPath!),
              fit: BoxFit.cover,
              width: size,
              height: size,
            )
          : Text(
              team.shortName,
              style: TextStyle(
                color: AppColors.gold,
                fontSize: size * 0.25,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }

  Widget _buildTeamSlot({
    required bool isTeamA,
    required Team? team,
    required SelectedMatchSquad squad,
  }) {
    final xiCount = squad.playingXiIds.length;
    final isReady = xiCount == 11;

    return Expanded(
      child: Column(
        children: [
          GestureDetector(
            onTap: () => _pickTeam(isTeamA: isTeamA),
            child: _buildTeamCircle(team, size: 92),
          ),
          const SizedBox(height: 10),
          Text(
            team?.name ?? (isTeamA ? 'Team A' : 'Team B'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: team == null
                ? null
                : () => _openSquadSelector(isTeamA: isTeamA),
            style: OutlinedButton.styleFrom(
              foregroundColor: isReady ? AppColors.gold : AppColors.textPrimary,
              side: BorderSide(
                color: team == null
                    ? AppColors.goldBorder
                    : (isReady ? AppColors.gold : AppColors.danger),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              team == null ? 'Select Squad' : 'Squad ($xiCount/11)',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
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
          widget.matchTitle,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (widget.existingFixture != null)
            IconButton(
              onPressed: _confirmDeleteFixture,
              icon: const Icon(Icons.delete_outline, color: AppColors.danger),
              tooltip: 'Delete Fixture',
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Match Stage / Points Table Tag
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: Text(
                  widget.countsForPoints
                      ? '${widget.matchStage.label}  •  Counts for Points Table'
                      : '${widget.matchStage.label}  •  Knockout / Other Match',
                  style: const TextStyle(
                    color: AppColors.gold,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Team A vs Team B Circular Selectors + Select Squad
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTeamSlot(isTeamA: true, team: _teamA, squad: _squadA),
                const Padding(
                  padding: EdgeInsets.only(top: 34, left: 6, right: 6),
                  child: Text(
                    'VS',
                    style: TextStyle(
                      color: AppColors.gold,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                _buildTeamSlot(isTeamA: false, team: _teamB, squad: _squadB),
              ],
            ),

            const SizedBox(height: 28),
            Divider(color: AppColors.gold.withValues(alpha: 0.2)),
            const SizedBox(height: 18),

            // Select Format Section
            const Text(
              'Select Format',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: CricketFormat.values.map((fmt) {
                final isLockedFormat = fmt != CricketFormat.t20;
                final selected = _selectedFormat == fmt && !isLockedFormat;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: GestureDetector(
                      onTap: () {
                        if (isLockedFormat) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${fmt.label} format is coming in a future update. T20 is active now!',
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                          return;
                        }
                        setState(() {
                          _selectedFormat = fmt;
                          _oversController.text =
                              fmt.defaultOvers?.toString() ?? '';
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.gold
                              : (isLockedFormat
                                    ? AppColors.surfaceElevated.withValues(
                                        alpha: 0.55,
                                      )
                                    : AppColors.surface),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected
                                ? AppColors.gold
                                : AppColors.goldBorder.withValues(
                                    alpha: isLockedFormat ? 0.35 : 1.0,
                                  ),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (isLockedFormat) ...[
                              const Icon(
                                Icons.lock_outline,
                                size: 13,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              isLockedFormat
                                  ? '${fmt.label} • Soon'
                                  : fmt.label,
                              style: TextStyle(
                                color: selected
                                    ? Colors.black
                                    : (isLockedFormat
                                          ? AppColors.textMuted
                                          : AppColors.textPrimary),
                                fontSize: isLockedFormat ? 11.5 : 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 16),

            if (_selectedFormat != CricketFormat.test)
              TextField(
                controller: _oversController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Overs per Innings',
                  hintText: 'Default: ${_selectedFormat.defaultOvers}',
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: const Text(
                  'Test Format — Unlimited Overs',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

            const SizedBox(height: 20),

            // Engraved Year (Read-Only)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.goldBorder),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Year',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${widget.tournament.year}',
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            // Bottom Split Buttons: SAVE FIXTURE | START MATCH
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isSaving ? null : _saveFixture,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.gold,
                      side: const BorderSide(color: AppColors.gold),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'SAVE FIXTURE',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _handleStartMatch,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'START MATCH',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
