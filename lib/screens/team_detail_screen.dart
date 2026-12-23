import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../models/match.dart';
import '../database/database_helper.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../theme/app_colors.dart';
import '../wheel/wheel_selector.dart';
import '../widgets/player_avatar.dart';
import 'edit_player_screen.dart';
import 'team_settings_screen.dart';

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
  List<TeamPlayer> _squad = [];
  List<CricketMatch> _scheduledMatches = [];

  // Toggle states for Overview cards
  bool _winLossRecent20 = true;
  bool _topPerfRecent5 = true;

  @override
  void initState() {
    super.initState();
    _team = widget.team;
    _loadSquad();
  }

  Future<void> _loadSquad() async {
    if (_team.id == null) return;
    final squad = await DatabaseHelper.instance.getTeamPlayers(_team.id!);
    final scheduled = await DatabaseHelper.instance.getScheduledMatchesByTeam(
      _team.id!,
    );
    if (mounted) {
      setState(() {
        _squad = squad;
        _scheduledMatches = scheduled;
      });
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
                      // Optional Photo Picker
                      Center(
                        child: GestureDetector(
                          onTap: () async {
                            final picker = ImagePicker();
                            final image = await picker.pickImage(
                              source: ImageSource.gallery,
                            );
                            if (image != null) {
                              setSheetState(() => pickedPhotoPath = image.path);
                            }
                          },
                          child: Container(
                            width: 78,
                            height: 78,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceElevated,
                              shape: BoxShape.circle,
                              border: Border.all(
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
                          _loadSquad();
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
                      // ADD BY GLOBAL PLAYER ID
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
                          _loadSquad();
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
    );
  }

  // ===========================================================================
  // PLAYER QUICK-ACTION CARD (Popup on same page)
  // ===========================================================================
  void _openPlayerQuickCard(TeamPlayer tp) {
    bool isC = tp.isCaptain;
    bool isVC = tp.isViceCaptain;
    bool isWK = tp.isWicketKeeper;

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
                  _loadSquad();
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
                    // Top Row: Avatar + Name + Edit + Remove from Team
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
                            _loadSquad();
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
                              _loadSquad();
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

                    // Basic Stats Row (Matches / Runs / Wickets)
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _QuickStatCol(label: 'Matches', value: '0'),
                        _QuickStatCol(label: 'Runs', value: '0'),
                        _QuickStatCol(label: 'Wickets', value: '0'),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // Bottom Row: C / VC / WK Toggles + View Profile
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
                          onPressed: () {
                            Navigator.pop(dialogContext);
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  '${tp.player.name} — Career Profile coming next!',
                                ),
                                duration: const Duration(seconds: 1),
                              ),
                            );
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
  // PLAYERS TAB UI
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
        // Top Action Bar: Add Player + Squad Count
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
                    const Text(
                      '0   •   0   •   0',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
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
  // TEAM OVERVIEW TAB & SHARED WIDGETS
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
        border: Border.all(color: AppColors.gold, width: 1.8),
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
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final isSelected = _selectedTabIndex == index;
          return GestureDetector(
            onTap: () => setState(() => _selectedTabIndex = index),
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

  Widget _buildOverviewTab() {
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

          // 2. Win / Loss Ratio Section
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
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Won - 0.0%',
                      style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Loss - 0.0%',
                      style: TextStyle(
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
                  child: Container(
                    height: 14,
                    width: double.infinity,
                    color: AppColors.surfaceElevated,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Matches - 0   •   Won - 0   •   Lost - 0',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 3. Top Performers Section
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
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: const Text(
              'No top performers yet.\nPlay matches to generate player ratings.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ),

          const SizedBox(height: 20),

          // 4. Scheduled Matches Section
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

  Widget _buildPlaceholderTab(String title) {
    return Center(
      child: Text(
        '$title — coming next!',
        style: const TextStyle(color: AppColors.textMuted, fontSize: 15),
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
              _ => _buildPlaceholderTab(_tabs[_selectedTabIndex]),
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
