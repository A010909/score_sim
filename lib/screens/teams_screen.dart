import 'dart:io';

import '../theme/app_colors.dart';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../database/database_helper.dart';
import '../models/council.dart';
import '../models/team.dart';

class TeamsScreen extends StatefulWidget {
  final Council council;

  const TeamsScreen({super.key, required this.council});

  @override
  State<TeamsScreen> createState() => _TeamsScreenState();
}

class _TeamsScreenState extends State<TeamsScreen> {
  static const Color _gold = AppColors.gold;
  static const Color _cardBlack = AppColors.surface;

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
                      color: _gold,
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
                          setSheetState(() => pickedLogoPath = image.path);
                        }
                      },
                      child: Container(
                        width: 86,
                        height: 86,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F1F1F),
                          shape: BoxShape.circle,
                          border: Border.all(color: _gold, width: 1.5),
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
                                    color: _gold,
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Logo',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: _gold,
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
                      backgroundColor: _gold,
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
    );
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
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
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

  void _onTeamTap(Team team) {
    if (_isRemoveMode) {
      _confirmDeleteTeam(team);
      return;
    }

    // Placeholder until we build the Team Detail / Players page next
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${team.name} — Players page coming next!'),
        duration: const Duration(seconds: 1),
      ),
    );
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
                  color: _cardBlack,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _isRemoveMode ? Colors.redAccent : _gold,
                    width: 1.8,
                  ),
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
                          color: _gold,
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
                      color: Colors.redAccent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close,
                      size: 15,
                      color: Colors.white,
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
              color: Colors.white,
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
                    color: Color(0xFFA1A1AA),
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
              top: BorderSide(color: _gold.withValues(alpha: 0.3)),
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
                    backgroundColor: _gold,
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
                    foregroundColor: _isRemoveMode ? _gold : Colors.redAccent,
                    side: BorderSide(
                      color: _isRemoveMode ? _gold : Colors.redAccent,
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
