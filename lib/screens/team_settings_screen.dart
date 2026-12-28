import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../engine/media_storage.dart';
import '../database/database_helper.dart';
import '../models/team.dart';
import '../theme/app_colors.dart';

class TeamSettingsScreen extends StatefulWidget {
  final Team team;

  const TeamSettingsScreen({super.key, required this.team});

  @override
  State<TeamSettingsScreen> createState() => _TeamSettingsScreenState();
}

class _TeamSettingsScreenState extends State<TeamSettingsScreen> {
  late TextEditingController _nameController;
  late TextEditingController _shortNameController;
  String? _logoPath;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.team.name);
    _shortNameController = TextEditingController(text: widget.team.shortName);
    _logoPath = widget.team.logoPath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _shortNameController.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final saved = await MediaStorage.persistPickedImage(
        image.path,
        prefix: 'team',
      );
      if (saved != null && mounted) {
        setState(() => _logoPath = saved);
      }
    }
  }

  Future<void> _saveChanges() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final rawShort = _shortNameController.text.trim().toUpperCase();
    final shortName = rawShort.isNotEmpty
        ? rawShort
        : (name.length >= 3
              ? name.substring(0, 3).toUpperCase()
              : name.toUpperCase());

    final updated = widget.team.copyWith(
      name: name,
      shortName: shortName,
      logoPath: _logoPath,
      clearLogo: _logoPath == null,
    );

    await DatabaseHelper.instance.updateTeam(updated);
    if (mounted) Navigator.pop(context, updated);
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Team?'),
        content: Text(
          'Delete "${widget.team.name}" permanently? Global players will not be deleted.',
        ),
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

    if (confirmed == true && widget.team.id != null) {
      await DatabaseHelper.instance.deleteTeam(widget.team.id!);
      if (mounted) Navigator.pop(context, 'deleted');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasFile = _logoPath != null && File(_logoPath!).existsSync();

    return Scaffold(
      appBar: AppBar(title: const Text('Team Settings')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: GestureDetector(
                onTap: _pickLogo,
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    shape: BoxShape.circle,
                    border: hasFile
                        ? null
                        : Border.all(color: AppColors.gold, width: 1.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: hasFile
                      ? Image.file(File(_logoPath!), fit: BoxFit.cover)
                      : const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 36,
                          color: AppColors.gold,
                        ),
                ),
              ),
            ),
            if (hasFile)
              TextButton(
                onPressed: () => setState(() => _logoPath = null),
                child: const Text('Remove Logo'),
              ),
            const SizedBox(height: 20),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Team Name'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _shortNameController,
              textCapitalization: TextCapitalization.characters,
              maxLength: 4,
              decoration: const InputDecoration(
                labelText: 'Short Name (e.g. IND)',
                counterText: '',
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _saveChanges,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text(
                'Save Changes',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: _confirmDelete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete Team'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: AppColors.danger),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
