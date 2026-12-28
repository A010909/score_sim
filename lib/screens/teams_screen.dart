import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/media_storage.dart';
import '../database/database_helper.dart';
import '../models/council.dart';
import '../models/team.dart';
import '../theme/app_colors.dart';
import 'team_detail_screen.dart';

class TeamsScreen extends StatefulWidget {
  final Council council;

  const TeamsScreen({super.key, required this.council});

  @override
  State<TeamsScreen> createState() => _TeamsScreenState();
}

class _TeamsScreenState extends State<TeamsScreen> {
  List<Team> _teams = [];
  bool _isLoading = true;
  bool _isRemoveMode = false;

  @override
  void initState() {
    super.initState();
    _loadTeams();
  }

  Future<void> _loadTeams() async {
    if (widget.council.id == null) return;
    final teams = await DatabaseHelper.instance.getTeamsByCouncil(
      widget.council.id!,
    );
    if (!mounted) return;
    setState(() {
      _teams = teams;
      _isLoading = false;
      if (_teams.isEmpty) _isRemoveMode = false;
    });
  }

  void _openCreateTeamSheet() {
    final nameController = TextEditingController();
    final shortNameController = TextEditingController();
    String? pickedLogoPath;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Create Team',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppColors.gold,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Optional Circular Team Logo Picker
                  Center(
                    child: GestureDetector(
                      onTap: () async {
                        final picker = ImagePicker();
                        final image = await picker.pickImage(
                          source: ImageSource.gallery,
                        );
                        if (image != null) {
                          final saved = await MediaStorage.persistPickedImage(
                            image.path,
                            prefix: 'team',
                          );
                          if (saved != null) {
                            setSheetState(() => pickedLogoPath = saved);
                          }
                        }
                      },
                      child: Container(
                        width: 86,
                        height: 86,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          shape: BoxShape.circle,
                          border: pickedLogoPath != null
                              ? null
                              : Border.all(color: AppColors.gold, width: 1.5),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: pickedLogoPath != null
                            ? Image.file(
                                File(pickedLogoPath!),
                                fit: BoxFit.cover,
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 26,
                                    color: AppColors.gold,
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Logo',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.gold,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Team Name',
                      hintText: 'e.g. Royal Strikers',
                    ),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: shortNameController,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 4,
                    decoration: const InputDecoration(
                      labelText: 'Short Name (e.g. IND)',
                      hintText: 'Auto-generated if left blank',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 20),

                  ElevatedButton(
                    onPressed: () async {
                      final name = nameController.text.trim();
                      if (name.isEmpty || widget.council.id == null) return;

                      final rawShort = shortNameController.text
                          .trim()
                          .toUpperCase();
                      final shortName = rawShort.isNotEmpty
                          ? rawShort
                          : (name.length >= 3
                                ? name.substring(0, 3).toUpperCase()
                                : name.toUpperCase());

                      await DatabaseHelper.instance.createTeam(
                        Team(
                          councilId: widget.council.id!,
                          name: name,
                          shortName: shortName,
                          logoPath: pickedLogoPath,
                          createdAt: DateTime.now(),
                        ),
                      );

                      if (context.mounted) Navigator.pop(context);
                      _loadTeams();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text(
                      'Create',
                      style: TextStyle(
                        fontSize: 16,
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
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        nameController.dispose();
        shortNameController.dispose();
      });
    });
  }

  Future<void> _confirmDeleteTeam(Team team) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Team?'),
        content: Text(
          'Remove "${team.name}" from ${widget.council.name}? Global players will not be deleted.',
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

    if (confirmed == true && team.id != null) {
      await DatabaseHelper.instance.deleteTeam(team.id!);
      _loadTeams();
    }
  }

  Future<void> _onTeamTap(Team team) async {
    if (_isRemoveMode) {
      _confirmDeleteTeam(team);
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TeamDetailScreen(team: team)),
    );
    _loadTeams();
  }

  Widget _buildTeamCircle(Team team) {
    final hasFile = team.logoPath != null && File(team.logoPath!).existsSync();

    return GestureDetector(
      onTap: () => _onTeamTap(team),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  shape: BoxShape.circle,
                  border: _isRemoveMode
                      ? Border.all(color: AppColors.danger, width: 1.8)
                      : (hasFile
                            ? null
                            : Border.all(color: AppColors.gold, width: 1.8)),
                ),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: hasFile
                    ? Image.file(
                        File(team.logoPath!),
                        fit: BoxFit.cover,
                        width: 80,
                        height: 80,
                      )
                    : Text(
                        team.shortName,
                        style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0,
                        ),
                      ),
              ),
              if (_isRemoveMode)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(
                      color: AppColors.danger,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close,
                      size: 15,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            team.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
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
        title: const Text(
          'Teams',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _teams.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'No teams in this council yet.\nTap Create Team below to add one.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 16,
                mainAxisSpacing: 20,
                childAspectRatio: 0.78,
              ),
              itemCount: _teams.length,
              itemBuilder: (context, index) {
                return _buildTeamCircle(_teams[index]);
              },
            ),
      bottomNavigationBar: SafeArea(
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
                child: ElevatedButton.icon(
                  onPressed: _isRemoveMode ? null : _openCreateTeamSheet,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text(
                    'Create Team',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _teams.isEmpty
                      ? null
                      : () => setState(() => _isRemoveMode = !_isRemoveMode),
                  icon: Icon(
                    _isRemoveMode ? Icons.check : Icons.delete_outline,
                    size: 18,
                  ),
                  label: Text(
                    _isRemoveMode ? 'Done' : 'Remove Team',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _isRemoveMode
                        ? AppColors.gold
                        : AppColors.danger,
                    side: BorderSide(
                      color: _isRemoveMode ? AppColors.gold : AppColors.danger,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
