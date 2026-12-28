import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../engine/media_storage.dart';
import '../database/database_helper.dart';
import '../models/player.dart';
import '../theme/app_colors.dart';
import '../wheel/wheel_selector.dart';

class EditPlayerScreen extends StatefulWidget {
  final Player player;

  const EditPlayerScreen({super.key, required this.player});

  @override
  State<EditPlayerScreen> createState() => _EditPlayerScreenState();
}

class _EditPlayerScreenState extends State<EditPlayerScreen> {
  late TextEditingController _nameController;
  late TextEditingController _jerseyController;
  late PlayerRole _selectedRole;
  late BatterRole _selectedStyle;
  String? _photoPath;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.player.name);
    _jerseyController = TextEditingController(
      text: widget.player.jerseyNumber.toString(),
    );
    _selectedRole = widget.player.role;
    _selectedStyle = widget.player.battingStyle;
    _photoPath = widget.player.photoPath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _jerseyController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final saved = await MediaStorage.persistPickedImage(
        image.path,
        prefix: 'player',
      );
      if (saved != null && mounted) {
        setState(() => _photoPath = saved);
      }
    }
  }

  void _onRoleChanged(PlayerRole role) {
    setState(() {
      _selectedRole = role;
      if (role == PlayerRole.bowler) {
        _selectedStyle = BatterRole.bowler;
      } else if (_selectedStyle == BatterRole.bowler) {
        _selectedStyle = BatterRole.balanced;
      }
    });
  }

  Future<void> _saveChanges() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final jersey = int.tryParse(_jerseyController.text.trim()) ?? 0;

    final updated = widget.player.copyWith(
      name: name,
      role: _selectedRole,
      battingStyle: _selectedStyle,
      jerseyNumber: jersey,
      photoPath: _photoPath,
      clearPhoto: _photoPath == null,
    );

    await DatabaseHelper.instance.updatePlayer(updated);
    if (mounted) Navigator.pop(context, updated);
  }

  Future<void> _confirmPermanentDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Player Permanently?'),
        content: Text(
          'This will permanently wipe "${widget.player.name}" (ID #${widget.player.id}) from ALL teams, councils, and career records. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Delete Forever'),
          ),
        ],
      ),
    );

    if (confirmed == true && widget.player.id != null) {
      await DatabaseHelper.instance.deletePlayerPermanently(widget.player.id!);
      if (mounted) Navigator.pop(context, 'deleted');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasFile = _photoPath != null && File(_photoPath!).existsSync();
    final isPureBowler = _selectedRole == PlayerRole.bowler;

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Player')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: GestureDetector(
                onTap: _pickPhoto,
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
                      ? Image.file(File(_photoPath!), fit: BoxFit.cover)
                      : const Icon(
                          Icons.add_a_photo_outlined,
                          size: 34,
                          color: AppColors.gold,
                        ),
                ),
              ),
            ),
            if (hasFile)
              TextButton(
                onPressed: () => setState(() => _photoPath = null),
                child: const Text('Remove Photo'),
              ),
            const SizedBox(height: 16),

            Center(
              child: Text(
                'Global Player ID: #${widget.player.id ?? '-'}',
                style: const TextStyle(
                  color: AppColors.gold,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Player Name'),
            ),
            const SizedBox(height: 14),

            TextField(
              controller: _jerseyController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Jersey Number'),
            ),
            const SizedBox(height: 18),

            const Text(
              'Playing Role',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: PlayerRole.values.map((role) {
                final selected = _selectedRole == role;
                return ChoiceChip(
                  label: Text(role.label),
                  selected: selected,
                  selectedColor: AppColors.gold,
                  backgroundColor: AppColors.surfaceElevated,
                  labelStyle: TextStyle(
                    color: selected ? Colors.black : AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (_) => _onRoleChanged(role),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),

            const Text(
              'Batting Style',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (isPureBowler)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: const Text(
                  'Bowlers doesnt have batting style',
                  style: TextStyle(color: AppColors.gold, fontSize: 13),
                ),
              )
            else
              Wrap(
                spacing: 8,
                children: [BatterRole.balanced, BatterRole.finisher].map((
                  style,
                ) {
                  final selected = _selectedStyle == style;
                  final label = style == BatterRole.balanced
                      ? 'Balanced'
                      : 'Finisher';
                  return ChoiceChip(
                    label: Text(label),
                    selected: selected,
                    selectedColor: AppColors.gold,
                    backgroundColor: AppColors.surfaceElevated,
                    labelStyle: TextStyle(
                      color: selected ? Colors.black : AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                    onSelected: (_) => setState(() => _selectedStyle = style),
                  );
                }).toList(),
              ),

            const SizedBox(height: 28),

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

            const SizedBox(height: 36),
            Divider(color: AppColors.danger.withValues(alpha: 0.3)),
            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: _confirmPermanentDelete,
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Delete Player Permanently'),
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
