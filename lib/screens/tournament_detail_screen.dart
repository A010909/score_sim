import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../database/database_helper.dart';
import '../models/council.dart';
import '../models/team.dart';
import '../models/tournament.dart';
import '../theme/app_colors.dart';
import 'team_detail_screen.dart';
import 'tournament_settings_screen.dart';

class TournamentDetailScreen extends StatefulWidget {
  final TournamentEdition tournament;
  final Council council;

  const TournamentDetailScreen({
    super.key,
    required this.tournament,
    required this.council,
  });

  @override
  State<TournamentDetailScreen> createState() => _TournamentDetailScreenState();
}

class _TournamentDetailScreenState extends State<TournamentDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late TournamentEdition _tournament;

  int _currentYear = 2025;
  List<EditionTeam> _editionTeams = [];
  List<TournamentGroup> _groups = [];
  bool _isLoading = true;

  // Teams Tab state
  final TextEditingController _teamSearchController = TextEditingController();
  String _searchQuery = '';
  bool _isTeamRemoveMode = false;

  bool get _isLocked =>
      _tournament.isCompleted || _tournament.year < _currentYear;

  @override
  void initState() {
    super.initState();
    _tournament = widget.tournament;
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _teamSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    if (_tournament.id == null) return;
    final currentYear = await DatabaseHelper.instance.getCurrentYear();
    final editionTeams = await DatabaseHelper.instance.getEditionTeams(
      _tournament.id!,
    );
    final groups = await DatabaseHelper.instance.getTournamentGroupsWithTeams(
      _tournament.id!,
    );
    final refreshed = await DatabaseHelper.instance.getTournamentEditionById(
      _tournament.id!,
    );

    if (!mounted) return;
    setState(() {
      _currentYear = currentYear;
      if (refreshed != null) _tournament = refreshed;
      _editionTeams = editionTeams;
      _groups = groups;
      _isLoading = false;
      if (_editionTeams.isEmpty || _isLocked) _isTeamRemoveMode = false;
    });
  }

  Future<void> _openSettings() async {
    final result = await Navigator.push<dynamic>(
      context,
      MaterialPageRoute(
        builder: (_) => TournamentSettingsScreen(
          tournament: _tournament,
          participatingTeams: _editionTeams.map((e) => e.team).toList(),
          isLocked: _isLocked,
        ),
      ),
    );

    if (!mounted) return;
    if (result == 'deleted') {
      Navigator.pop(context, 'deleted');
    } else if (result is TournamentEdition) {
      setState(() => _tournament = result);
      _loadAll();
    }
  }

  void _openTeamDetail(Team team) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TeamDetailScreen(team: team)),
    ).then((_) => _loadAll());
  }

  // ===========================================================================
  // TEAM MANAGEMENT ACTIONS (Edition Level)
  // ===========================================================================
  Future<void> _openAddTeamsToEditionSheet() async {
    if (_isLocked || widget.council.id == null || _tournament.id == null) {
      return;
    }

    final allCouncilTeams = await DatabaseHelper.instance.getTeamsByCouncil(
      widget.council.id!,
    );
    if (!mounted) return;

    final existingIds = _editionTeams.map((e) => e.team.id).toSet();
    final available = allCouncilTeams
        .where((t) => !existingIds.contains(t.id))
        .toList();

    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            allCouncilTeams.isEmpty
                ? 'No teams in ${widget.council.name} yet. Create teams first!'
                : 'All teams from ${widget.council.name} are already in this tournament.',
          ),
        ),
      );
      return;
    }

    final selectedIds = <int>{};

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.65,
              maxChildSize: 0.9,
              minChildSize: 0.4,
              builder: (context, scrollController) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Add Participating Teams',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              setSheetState(() {
                                if (selectedIds.length == available.length) {
                                  selectedIds.clear();
                                } else {
                                  for (final t in available) {
                                    if (t.id != null) selectedIds.add(t.id!);
                                  }
                                }
                              });
                            },
                            child: Text(
                              selectedIds.length == available.length
                                  ? 'Clear All'
                                  : 'Select All',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView.separated(
                          controller: scrollController,
                          itemCount: available.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final team = available[index];
                            final isSelected = selectedIds.contains(team.id);
                            return InkWell(
                              onTap: () {
                                if (team.id == null) return;
                                setSheetState(() {
                                  if (isSelected) {
                                    selectedIds.remove(team.id);
                                  } else {
                                    selectedIds.add(team.id!);
                                  }
                                });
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
                                    color: isSelected
                                        ? AppColors.gold
                                        : AppColors.goldBorder,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    _buildTeamAvatar(team, size: 36),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        team.name,
                                        style: const TextStyle(
                                          color: AppColors.textPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      isSelected
                                          ? Icons.check_circle
                                          : Icons.radio_button_unchecked,
                                      color: isSelected
                                          ? AppColors.gold
                                          : AppColors.textMuted,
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
                        onPressed: selectedIds.isEmpty
                            ? null
                            : () async {
                                await DatabaseHelper.instance.addTeamsToEdition(
                                  _tournament.id!,
                                  selectedIds.toList(),
                                );
                                if (context.mounted) Navigator.pop(context);
                                _loadAll();
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(
                          'Add Selected (${selectedIds.length})',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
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
    );
  }

  Future<void> _confirmRemoveTeamFromEdition(Team team) async {
    if (_isLocked || _tournament.id == null || team.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Team?'),
        content: Text(
          'Remove "${team.name}" from ${_tournament.name}? This will also remove them from any groups in this tournament.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await DatabaseHelper.instance.removeTeamFromEdition(
        _tournament.id!,
        team.id!,
      );
      _loadAll();
    }
  }

  // ===========================================================================
  // GROUP MANAGEMENT ACTIONS (Points Tab)
  // ===========================================================================
  String _suggestedNextGroupName() {
    const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    if (_groups.length < letters.length) {
      return 'GROUP ${letters[_groups.length]}';
    }
    return 'GROUP ${_groups.length + 1}';
  }

  Future<void> _openCreateGroupDialog({bool switchToPointsTab = false}) async {
    if (_isLocked || _tournament.id == null) return;
    final controller = TextEditingController(text: _suggestedNextGroupName());

    final created = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Create Group',
          style: TextStyle(color: AppColors.gold),
        ),
        content: TextField(
          controller: controller,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Group Name',
            hintText: 'e.g. GROUP A, SUPER 8',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isEmpty) return;
              await DatabaseHelper.instance.createTournamentGroup(
                _tournament.id!,
                name,
              );
              if (context.mounted) Navigator.pop(context, true);
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.gold),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (created == true) {
      await _loadAll();
      if (switchToPointsTab && mounted) {
        _tabController.animateTo(3); // POINTS tab
      }
    }
  }

  Future<void> _openAddTeamsToGroupSheet(TournamentGroup group) async {
    if (_isLocked || group.id == null) return;

    if (_editionTeams.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add teams in the TEAMS tab first!')),
      );
      return;
    }

    final existingInGroup = group.teams.map((gt) => gt.team.id).toSet();
    final available = _editionTeams
        .map((et) => et.team)
        .where((t) => !existingInGroup.contains(t.id))
        .toList();

    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('All tournament teams are already in ${group.name}.'),
        ),
      );
      return;
    }

    final selectedIds = <int>{};

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add Teams to ${group.name}',
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.45,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: available.length,
                      separatorBuilder: (_, index) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final team = available[index];
                        final isSelected = selectedIds.contains(team.id);
                        return InkWell(
                          onTap: () {
                            if (team.id == null) return;
                            setSheetState(() {
                              if (isSelected) {
                                selectedIds.remove(team.id);
                              } else {
                                selectedIds.add(team.id!);
                              }
                            });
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
                                color: isSelected
                                    ? AppColors.gold
                                    : AppColors.goldBorder,
                              ),
                            ),
                            child: Row(
                              children: [
                                _buildTeamAvatar(team, size: 32),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    team.name,
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Icon(
                                  isSelected
                                      ? Icons.check_circle
                                      : Icons.radio_button_unchecked,
                                  color: isSelected
                                      ? AppColors.gold
                                      : AppColors.textMuted,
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
                    onPressed: selectedIds.isEmpty
                        ? null
                        : () async {
                            await DatabaseHelper.instance.addTeamsToGroup(
                              group.id!,
                              selectedIds.toList(),
                            );
                            if (context.mounted) Navigator.pop(context);
                            _loadAll();
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(
                      'Add to ${group.name} (${selectedIds.length})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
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

  Future<void> _openManageGroupRemoveSheet(TournamentGroup group) async {
    if (_isLocked || group.id == null) return;

    await showModalBottomSheet(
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
                'Remove from ${group.name}',
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              if (group.teams.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No teams in this group.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.4,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: group.teams.length,
                    separatorBuilder: (_, index) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final gt = group.teams[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        child: Row(
                          children: [
                            _buildTeamAvatar(gt.team, size: 32),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                gt.team.name,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                color: AppColors.danger,
                              ),
                              tooltip: 'Remove from group',
                              onPressed: () async {
                                if (gt.team.id == null) return;
                                await DatabaseHelper.instance
                                    .removeTeamFromGroup(
                                      group.id!,
                                      gt.team.id!,
                                    );
                                if (context.mounted) Navigator.pop(context);
                                _loadAll();
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () async {
                  await DatabaseHelper.instance.deleteTournamentGroup(
                    group.id!,
                  );
                  if (context.mounted) Navigator.pop(context);
                  _loadAll();
                },
                icon: const Icon(Icons.delete_outline),
                label: Text('Delete Entire ${group.name}'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ===========================================================================
  // SHARED WIDGETS
  // ===========================================================================
  Widget _buildTeamAvatar(
    Team team, {
    double size = 48,
    Color borderColor = AppColors.gold,
  }) {
    final hasFile = team.logoPath != null && File(team.logoPath!).existsSync();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasFile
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
                fontSize: size * 0.27,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }

  // ===========================================================================
  // TAB 1: HOME
  // ===========================================================================
  Widget _buildHomeTab() {
    final hasBanner =
        _tournament.imagePath != null &&
        File(_tournament.imagePath!).existsSync();

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Full-width Banner
          SizedBox(
            height: 175,
            child: hasBanner
                ? Image.file(
                    File(_tournament.imagePath!),
                    fit: BoxFit.cover,
                    width: double.infinity,
                  )
                : Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppColors.surface,
                          AppColors.gold.withValues(alpha: 0.18),
                          AppColors.surfaceElevated,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.emoji_events_outlined,
                        size: 58,
                        color: AppColors.gold,
                      ),
                    ),
                  ),
          ),

          // Tournament Identity Block
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_tournament.name} - Season ${_tournament.seasonNumber}',
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${widget.council.name}  •  Year ${_tournament.year}',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tour ID : ${_tournament.tourCode}',
                        style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_tournament.isCompleted) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.gold),
                          ),
                          child: Text(
                            'Champion: ${_tournament.winnerTeamName ?? 'No Winner / Drawn'}',
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ] else if (_isLocked) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Archived (Read-Only)',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Column(
                  children: [
                    GestureDetector(
                      onTap: _openSettings,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.gold, width: 1.2),
                        ),
                        child: const Icon(
                          Icons.more_vert,
                          color: AppColors.gold,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Settings',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Action Split Bar (Hidden if locked / completed)
          if (!_isLocked)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Start / Schedule Match — coming next in Phase 05!',
                            ),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'START / SCHEDULE MATCH',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          _openCreateGroupDialog(switchToPointsTab: true),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.gold,
                        side: const BorderSide(color: AppColors.gold),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'CREATE GROUP',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          Divider(color: AppColors.gold.withValues(alpha: 0.18), height: 1),

          // Participating Teams Horizontal Strip
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Teams',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                GestureDetector(
                  onTap: () => _tabController.animateTo(1),
                  child: Text(
                    'View All (${_editionTeams.length})',
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (_editionTeams.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 20,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: const Text(
                  'No participating teams added yet.\nGo to the TEAMS tab to add teams.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 108,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _editionTeams.length,
                separatorBuilder: (_, index) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final team = _editionTeams[index].team;
                  return GestureDetector(
                    onTap: () => _openTeamDetail(team),
                    child: SizedBox(
                      width: 78,
                      child: Column(
                        children: [
                          _buildTeamAvatar(team, size: 62),
                          const SizedBox(height: 6),
                          Text(
                            team.name.toUpperCase(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

          const SizedBox(height: 18),

          // Top Players Card
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Top Players',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: const Row(
              children: [
                Expanded(
                  child: _HomeHighlightStat(
                    title: 'Most Runs',
                    value: '0',
                    subtitle: 'No matches yet',
                  ),
                ),
                SizedBox(
                  height: 60,
                  child: VerticalDivider(color: AppColors.goldBorder),
                ),
                Expanded(
                  child: _HomeHighlightStat(
                    title: 'Most Wickets',
                    value: '0',
                    subtitle: 'No matches yet',
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Tournament Boundaries Card
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Tournament Boundaries',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: const Row(
              children: [
                Expanded(
                  child: _HomeHighlightStat(title: 'Sixes', value: '0'),
                ),
                SizedBox(
                  height: 46,
                  child: VerticalDivider(color: AppColors.goldBorder),
                ),
                Expanded(
                  child: _HomeHighlightStat(title: 'Fours', value: '0'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 2: TEAMS
  // ===========================================================================
  Widget _buildTeamsTab() {
    final filtered = _editionTeams.where((et) {
      if (_searchQuery.isEmpty) return true;
      return et.team.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          et.team.shortName.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return Column(
      children: [
        // Search Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _teamSearchController,
            onChanged: (val) => setState(() => _searchQuery = val.trim()),
            decoration: InputDecoration(
              hintText: 'Search teams...',
              hintStyle: const TextStyle(color: AppColors.textMuted),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close, color: AppColors.gold),
                      onPressed: () {
                        _teamSearchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : const Icon(Icons.search, color: AppColors.gold),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
        ),

        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      _editionTeams.isEmpty
                          ? (_isLocked
                                ? 'No teams participated in this tournament.'
                                : 'No teams added yet.\nTap ADD TEAM below to pick participating teams.')
                          : 'No teams match "$_searchQuery".',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 20,
                    mainAxisSpacing: 22,
                    childAspectRatio: 0.9,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final team = filtered[index].team;
                    return GestureDetector(
                      onTap: () {
                        if (_isTeamRemoveMode) {
                          _confirmRemoveTeamFromEdition(team);
                        } else {
                          _openTeamDetail(team);
                        }
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              _buildTeamAvatar(
                                team,
                                size: 96,
                                borderColor: _isTeamRemoveMode
                                    ? AppColors.danger
                                    : AppColors.gold,
                              ),
                              if (_isTeamRemoveMode)
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  child: Container(
                                    width: 26,
                                    height: 26,
                                    decoration: const BoxDecoration(
                                      color: AppColors.danger,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            team.name.toUpperCase(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),

        // Bottom Split Bar (Hidden if locked)
        if (!_isLocked)
          SafeArea(
            top: false,
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.gold.withValues(alpha: 0.3)),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isTeamRemoveMode
                          ? null
                          : _openAddTeamsToEditionSheet,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'ADD TEAM',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _editionTeams.isEmpty
                          ? null
                          : () => setState(
                              () => _isTeamRemoveMode = !_isTeamRemoveMode,
                            ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _isTeamRemoveMode
                            ? AppColors.gold
                            : AppColors.danger,
                        side: BorderSide(
                          color: _isTeamRemoveMode
                              ? AppColors.gold
                              : AppColors.danger,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        _isTeamRemoveMode ? 'DONE' : 'REMOVE TEAM',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ===========================================================================
  // TAB 4: POINTS TABLE (Ungrouped OR Multi-Group)
  // ===========================================================================
  Widget _buildStandingsColumnHeaders() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: Row(
        children: [
          Expanded(child: SizedBox()),
          _TableHeaderCell('M', width: 26),
          _TableHeaderCell('W', width: 26),
          _TableHeaderCell('L', width: 26),
          _TableHeaderCell('N', width: 26),
          _TableHeaderCell('P', width: 30),
          _TableHeaderCell('NRR', width: 46),
        ],
      ),
    );
  }

  Widget _buildStandingRow({
    required Team team,
    required QualificationStatus status,
    required int matches,
    required int won,
    required int lost,
    required int noResult,
    required int points,
    required double nrr,
    required VoidCallback? onTap,
  }) {
    final badgeColor = switch (status) {
      QualificationStatus.qualified => AppColors.gold,
      QualificationStatus.eliminated => AppColors.danger,
      QualificationStatus.none => AppColors.textPrimary,
    };

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            _buildTeamAvatar(team, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: RichText(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: team.name.toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (status != QualificationStatus.none)
                      TextSpan(
                        text: status.suffix,
                        style: TextStyle(
                          color: badgeColor,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            _TableValueCell('$matches', width: 26),
            _TableValueCell('$won', width: 26),
            _TableValueCell('$lost', width: 26),
            _TableValueCell('$noResult', width: 26),
            _TableValueCell(
              '$points',
              width: 30,
              isBold: true,
              color: AppColors.gold,
            ),
            _TableValueCell(nrr.toStringAsFixed(2), width: 46),
          ],
        ),
      ),
    );
  }

  Widget _buildSmallGroupPill({
    required String label,
    required VoidCallback onTap,
    bool isDanger = false,
  }) {
    final accent = isDanger ? AppColors.danger : AppColors.gold;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withValues(alpha: 0.6)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: accent,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildPointsTab() {
    final hasGroups = _groups.isNotEmpty;

    return Column(
      children: [
        Expanded(
          child: !hasGroups
              ? _editionTeams.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 32),
                          child: Text(
                            'No teams in the points table yet.\nAdd teams in the TEAMS tab or tap CREATE GROUP below.',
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
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.goldBorder),
                            ),
                            child: Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    12,
                                    14,
                                    4,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'STANDINGS',
                                        style: TextStyle(
                                          color: AppColors.gold,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                      if (!_isLocked)
                                        const Text(
                                          'Tap row for (Q)/(E)',
                                          style: TextStyle(
                                            color: AppColors.textMuted,
                                            fontSize: 10,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                _buildStandingsColumnHeaders(),
                                Divider(
                                  color: AppColors.gold.withValues(alpha: 0.2),
                                  height: 1,
                                ),
                                ..._editionTeams.map((et) {
                                  return _buildStandingRow(
                                    team: et.team,
                                    status: et.qualificationStatus,
                                    matches: et.matches,
                                    won: et.won,
                                    lost: et.lost,
                                    noResult: et.noResult,
                                    points: et.points,
                                    nrr: et.nrr,
                                    onTap:
                                        _isLocked ||
                                            _tournament.id == null ||
                                            et.team.id == null
                                        ? null
                                        : () async {
                                            await DatabaseHelper.instance
                                                .updateEditionTeamQualification(
                                                  editionId: _tournament.id!,
                                                  teamId: et.team.id!,
                                                  status: et
                                                      .qualificationStatus
                                                      .next,
                                                );
                                            _loadAll();
                                          },
                                  );
                                }),
                              ],
                            ),
                          ),
                        ],
                      )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
                  itemCount: _groups.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    final group = _groups[index];
                    return Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.goldBorder),
                      ),
                      child: Column(
                        children: [
                          // Group Header with Add Team & Remove pills (no Share)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 12, 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    group.name.toUpperCase(),
                                    style: const TextStyle(
                                      color: AppColors.gold,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                                if (!_isLocked) ...[
                                  _buildSmallGroupPill(
                                    label: 'Add Team',
                                    onTap: () =>
                                        _openAddTeamsToGroupSheet(group),
                                  ),
                                  const SizedBox(width: 8),
                                  _buildSmallGroupPill(
                                    label: 'Remove',
                                    isDanger: true,
                                    onTap: () =>
                                        _openManageGroupRemoveSheet(group),
                                  ),
                                ],
                              ],
                            ),
                          ),

                          if (group.teams.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: 18,
                                horizontal: 14,
                              ),
                              child: Text(
                                'No teams in this group yet.',
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            )
                          else ...[
                            _buildStandingsColumnHeaders(),
                            Divider(
                              color: AppColors.gold.withValues(alpha: 0.2),
                              height: 1,
                            ),
                            ...group.teams.map((gt) {
                              return _buildStandingRow(
                                team: gt.team,
                                status: gt.qualificationStatus,
                                matches: gt.matches,
                                won: gt.won,
                                lost: gt.lost,
                                noResult: gt.noResult,
                                points: gt.points,
                                nrr: gt.nrr,
                                onTap:
                                    _isLocked ||
                                        group.id == null ||
                                        gt.team.id == null
                                    ? null
                                    : () async {
                                        await DatabaseHelper.instance
                                            .updateGroupTeamQualification(
                                              groupId: group.id!,
                                              teamId: gt.team.id!,
                                              status:
                                                  gt.qualificationStatus.next,
                                            );
                                        _loadAll();
                                      },
                              );
                            }),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),

        // Bottom Pinned CREATE GROUP Button (Hidden if locked)
        if (!_isLocked)
          SafeArea(
            top: false,
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.gold.withValues(alpha: 0.3)),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => _openCreateGroupDialog(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'CREATE GROUP',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ),
            ),
          ),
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
        title: Text(
          _tournament.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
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
            letterSpacing: 0.6,
          ),
          tabs: const [
            Tab(text: 'HOME'),
            Tab(text: 'TEAMS'),
            Tab(text: 'MATCHES'),
            Tab(text: 'POINTS'),
            Tab(text: 'STATISTICS'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildHomeTab(),
                _buildTeamsTab(),
                _buildPlaceholderTab(
                  'Matches',
                  'Match scheduling and live Wheel simulation will be wired here in Phase 05.',
                ),
                _buildPointsTab(),
                _buildPlaceholderTab(
                  'Tournament Statistics',
                  'Side-scrollable leaderboards and Player of the Tournament ratings will populate here in Phase 06.',
                ),
              ],
            ),
    );
  }
}

class _HomeHighlightStat extends StatelessWidget {
  final String title;
  final String value;
  final String? subtitle;

  const _HomeHighlightStat({
    required this.title,
    required this.value,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.gold,
            fontSize: 28,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
        ],
      ],
    );
  }
}

class _TableHeaderCell extends StatelessWidget {
  final String text;
  final double width;

  const _TableHeaderCell(this.text, {required this.width});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _TableValueCell extends StatelessWidget {
  final String text;
  final double width;
  final bool isBold;
  final Color? color;

  const _TableValueCell(
    this.text, {
    required this.width,
    this.isBold = false,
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
          color: color ?? AppColors.textPrimary,
          fontSize: 12,
          fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
        ),
      ),
    );
  }
}
