import 'package:material_ui/material_ui.dart';

import '../models/match.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../theme/app_colors.dart';
import '../widgets/player_avatar.dart';

class MatchSquadScreen extends StatefulWidget {
  final Team team;
  final List<TeamPlayer> roster;
  final SelectedMatchSquad initialSquad;

  const MatchSquadScreen({
    super.key,
    required this.team,
    required this.roster,
    required this.initialSquad,
  });

  @override
  State<MatchSquadScreen> createState() => _MatchSquadScreenState();
}

class _MatchSquadScreenState extends State<MatchSquadScreen> {
  late Set<int> _playingXiIds;
  int? _captainId;
  int? _vcId;
  int? _wkId;

  @override
  void initState() {
    super.initState();
    _playingXiIds = Set<int>.from(widget.initialSquad.playingXiIds);
    _captainId = widget.initialSquad.captainId;
    _vcId = widget.initialSquad.viceCaptainId;
    _wkId = widget.initialSquad.wkId;

    // Seed default C / VC / WK from team roster if not already chosen
    for (final tp in widget.roster) {
      final pid = tp.player.id;
      if (pid == null) continue;
      if (_captainId == null && tp.isCaptain) _captainId = pid;
      if (_vcId == null && tp.isViceCaptain) _vcId = pid;
      if (_wkId == null && tp.isWicketKeeper) _wkId = pid;
    }
  }

  void _togglePlayer(TeamPlayer tp) {
    final pid = tp.player.id;
    if (pid == null) return;

    setState(() {
      if (_playingXiIds.contains(pid)) {
        _playingXiIds.remove(pid);
        if (_captainId == pid) _captainId = null;
        if (_vcId == pid) _vcId = null;
        if (_wkId == pid) _wkId = null;
      } else {
        if (_playingXiIds.length >= 11) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Playing XI is already full (11/11). Move a player to Bench first.',
              ),
              duration: Duration(seconds: 2),
            ),
          );
          return;
        }
        _playingXiIds.add(pid);
        if (_captainId == null && tp.isCaptain) _captainId = pid;
        if (_vcId == null && tp.isViceCaptain) _vcId = pid;
        if (_wkId == null && tp.isWicketKeeper) _wkId = pid;
      }
    });
  }

  void _autoPickEleven() {
    if (widget.roster.isEmpty) return;
    setState(() {
      _playingXiIds.clear();
      for (final tp in widget.roster.take(11)) {
        final pid = tp.player.id;
        if (pid != null) _playingXiIds.add(pid);
      }
      // Re-sync default C/VC/WK if they made the XI
      _captainId = null;
      _vcId = null;
      _wkId = null;
      for (final tp in widget.roster) {
        final pid = tp.player.id;
        if (pid == null || !_playingXiIds.contains(pid)) continue;
        if (tp.isCaptain) _captainId = pid;
        if (tp.isViceCaptain) _vcId = pid;
        if (tp.isWicketKeeper) _wkId = pid;
      }
    });
  }

  void _confirm() {
    Navigator.pop(
      context,
      SelectedMatchSquad(
        playingXiIds: _playingXiIds,
        captainId: _playingXiIds.contains(_captainId) ? _captainId : null,
        viceCaptainId: _playingXiIds.contains(_vcId) ? _vcId : null,
        wkId: _playingXiIds.contains(_wkId) ? _wkId : null,
      ),
    );
  }

  Widget _buildRolePill({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: active ? AppColors.gold : AppColors.surfaceElevated,
          shape: BoxShape.circle,
          border: Border.all(
            color: active ? AppColors.gold : AppColors.goldBorder,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.black : AppColors.textMuted,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildPlayerTile(TeamPlayer tp, {required bool isPlaying}) {
    final pid = tp.player.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => _togglePlayer(tp),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isPlaying ? AppColors.gold : AppColors.goldBorder,
              width: isPlaying ? 1.2 : 1.0,
            ),
          ),
          child: Row(
            children: [
              PlayerAvatar(
                photoPath: tp.player.photoPath,
                jerseyNumber: tp.player.jerseyNumber,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tp.player.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${tp.player.role.label} • ${tp.player.battingStyleLabel}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (isPlaying && pid != null) ...[
                _buildRolePill(
                  label: 'C',
                  active: _captainId == pid,
                  onTap: () => setState(
                    () => _captainId = _captainId == pid ? null : pid,
                  ),
                ),
                const SizedBox(width: 6),
                _buildRolePill(
                  label: 'WK',
                  active: _wkId == pid,
                  onTap: () =>
                      setState(() => _wkId = _wkId == pid ? null : pid),
                ),
                const SizedBox(width: 10),
              ],
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isPlaying
                      ? AppColors.danger.withValues(alpha: 0.14)
                      : AppColors.gold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isPlaying ? AppColors.danger : AppColors.gold,
                  ),
                ),
                child: Text(
                  isPlaying ? 'Bench' : '+ XI',
                  style: TextStyle(
                    color: isPlaying ? AppColors.danger : AppColors.gold,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playingList = widget.roster
        .where((tp) => _playingXiIds.contains(tp.player.id))
        .toList();
    final benchList = widget.roster
        .where((tp) => !_playingXiIds.contains(tp.player.id))
        .toList();
    final isExact11 = playingList.length == 11;
    final hasEnoughTotal = widget.roster.length >= 11;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.team.name} Squad',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          // Top Status Banner
          Container(
            margin: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isExact11 ? AppColors.gold : AppColors.danger,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PLAYING XI : ${playingList.length} / 11',
                      style: TextStyle(
                        color: isExact11 ? AppColors.gold : AppColors.danger,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasEnoughTotal
                          ? 'Strict 11 players required to start match'
                          : 'Roster only has ${widget.roster.length} players (need 11+)',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                if (hasEnoughTotal && !isExact11)
                  TextButton(
                    onPressed: _autoPickEleven,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.gold,
                    ),
                    child: const Text(
                      'Auto-Pick 11',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ),
          ),

          Expanded(
            child: widget.roster.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        'No players in this team yet.\nAdd at least 11 players in the Team page before starting a match.',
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
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                    children: [
                      // Playing XI Section
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 8),
                        child: Text(
                          'PLAYING XI (${playingList.length})',
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      if (playingList.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.goldBorder),
                          ),
                          child: const Text(
                            'Tap players from Bench below to add them to Playing XI.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        )
                      else
                        ...playingList.map(
                          (tp) => _buildPlayerTile(tp, isPlaying: true),
                        ),

                      const SizedBox(height: 12),

                      // Bench Section
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'BENCH (${benchList.length})',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      if (benchList.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            'No players on the bench.',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        )
                      else
                        ...benchList.map(
                          (tp) => _buildPlayerTile(tp, isPlaying: false),
                        ),
                    ],
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _confirm,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'Confirm Squad (${playingList.length} / 11)',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
