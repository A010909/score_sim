import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/media_storage.dart';
import '../database/database_helper.dart';
import '../models/council.dart';
import '../theme/app_colors.dart';

class CouncilSettingsScreen extends StatefulWidget {
  final Council council;

  const CouncilSettingsScreen({super.key, required this.council});

  @override
  State<CouncilSettingsScreen> createState() => _CouncilSettingsScreenState();
}

class _CouncilSettingsScreenState extends State<CouncilSettingsScreen> {
  late TextEditingController _nameController;
  String? _logoPath;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.council.name);
    _logoPath = widget.council.logoPath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final saved = await MediaStorage.persistPickedImage(
        image.path,
        prefix: 'council',
      );
      if (saved != null && mounted) {
        setState(() => _logoPath = saved);
      }
    }
  }

  Future<void> _saveChanges() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final updated = widget.council.copyWith(
      name: name,
      logoPath: _logoPath,
      clearLogo: _logoPath == null,
    );

    await DatabaseHelper.instance.updateCouncil(updated);
    if (mounted) Navigator.pop(context, updated);
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Council?'),
        content: Text(
          'This will permanently delete "${widget.council.name}" and all of its teams, tournaments, and matches. Global players will not be deleted.',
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

    if (confirmed == true && widget.council.id != null) {
      await DatabaseHelper.instance.deleteCouncil(widget.council.id!);
      if (mounted) Navigator.pop(context, 'deleted');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasFile = _logoPath != null && File(_logoPath!).existsSync();

    return Scaffold(
      appBar: AppBar(title: const Text('Council Settings')),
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
                    borderRadius: BorderRadius.circular(18),
                    border: hasFile ? null : Border.all(color: AppColors.gold),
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
              decoration: const InputDecoration(labelText: 'Council Name'),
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
              label: const Text('Delete Council'),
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
