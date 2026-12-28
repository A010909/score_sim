import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/media_storage.dart';
import '../database/database_helper.dart';
import '../models/team.dart';
import '../models/tournament.dart';
import '../theme/app_colors.dart';
import '../widgets/award_plaque_card.dart';

class TournamentSettingsScreen extends StatefulWidget {
  final TournamentEdition tournament;
  final List<Team> participatingTeams;
  final bool isLocked;

  const TournamentSettingsScreen({
    super.key,
    required this.tournament,
    required this.participatingTeams,
    required this.isLocked,
  });

  @override
  State<TournamentSettingsScreen> createState() =>
      _TournamentSettingsScreenState();
}

class _TournamentSettingsScreenState extends State<TournamentSettingsScreen> {
  late TextEditingController _seasonController;
  String? _imagePath;

  @override
  void initState() {
    super.initState();
    _seasonController = TextEditingController(
      text: widget.tournament.seasonNumber.toString(),
    );
    _imagePath = widget.tournament.imagePath;
  }

  @override
  void dispose() {
    _seasonController.dispose();
    super.dispose();
  }

  Future<void> _pickBanner() async {
    if (widget.isLocked) return;
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final saved = await MediaStorage.persistPickedImage(
        image.path,
        prefix: 'tournament',
      );
      if (saved != null && mounted) {
        setState(() => _imagePath = saved);
      }
    }
  }

  Future<void> _saveChanges() async {
    if (widget.isLocked || widget.tournament.id == null) return;
    final season = int.tryParse(_seasonController.text.trim());
    if (season == null || season < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Season number must be 1 or higher.')),
      );
      return;
    }

    await DatabaseHelper.instance.updateTournamentEdition(
      editionId: widget.tournament.id!,
      seasonNumber: season,
      imagePath: _imagePath,
    );

    final refreshed = await DatabaseHelper.instance.getTournamentEditionById(
      widget.tournament.id!,
    );
    if (mounted) {
      Navigator.pop(context, refreshed ?? widget.tournament);
    }
  }

  Future<void> _openFinishTournamentDialog() async {
    if (widget.isLocked || widget.tournament.id == null) return;

    final ongoingMatches = await DatabaseHelper.instance
        .countOngoingMatchesInEdition(widget.tournament.id!);
    if (!mounted) return;
    if (ongoingMatches > 0) {
      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(
            'Ongoing Match Active',
            style: TextStyle(color: AppColors.gold),
          ),
          content: Text(
            'There ${ongoingMatches == 1 ? 'is 1 ongoing match' : 'are $ongoingMatches ongoing matches'} inside this tournament. Finish or delete all live matches before completing the tournament.',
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

    int? selectedWinnerId = widget.participatingTeams.isNotEmpty
        ? widget.participatingTeams.first.id
        : null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                'Finish Tournament?',
                style: TextStyle(color: AppColors.gold),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Once finished, this tournament becomes permanently locked and all Tournament Honors (Champion, POTT, Golden Bat/Ball & more) will be frozen into the Hall of Fame:',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int?>(
                    initialValue: selectedWinnerId,
                    dropdownColor: AppColors.surface,
                    decoration: const InputDecoration(labelText: 'Winner Team'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('No Winner / Drawn'),
                      ),
                      ...widget.participatingTeams.map((team) {
                        return DropdownMenuItem<int?>(
                          value: team.id,
                          child: Text(team.name),
                        );
                      }),
                    ],
                    onChanged: (val) =>
                        setDialogState(() => selectedWinnerId = val),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: TextButton.styleFrom(foregroundColor: AppColors.gold),
                  child: const Text('Finish & Award'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true) {
      await DatabaseHelper.instance.completeTournamentEdition(
        editionId: widget.tournament.id!,
        winnerTeamId: selectedWinnerId,
      );
      final frozenAwards = await DatabaseHelper.instance.getAwardsByEdition(
        widget.tournament.id!,
      );
      final refreshed = await DatabaseHelper.instance.getTournamentEditionById(
        widget.tournament.id!,
      );

      if (!mounted) return;
      if (frozenAwards.isNotEmpty) {
        await showAwardsCeremonyDialog(
          context: context,
          ceremonyTitle: '${widget.tournament.name} Honors',
          ceremonySubtitle:
              'Season ${widget.tournament.seasonNumber}  •  ${frozenAwards.length} Official Awards Frozen',
          awards: frozenAwards,
        );
      }

      if (mounted) {
        Navigator.pop(context, refreshed);
      }
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Tournament?'),
        content: Text(
          'Permanently delete "${widget.tournament.name} (Season ${widget.tournament.seasonNumber})"? All groups, matches, and tournament awards inside this season will be removed. Teams and global players will stay safe.',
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

    if (confirmed == true && widget.tournament.id != null) {
      await DatabaseHelper.instance.deleteTournamentEdition(
        widget.tournament.id!,
      );
      if (mounted) Navigator.pop(context, 'deleted');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = _imagePath != null && File(_imagePath!).existsSync();

    return Scaffold(
      appBar: AppBar(title: const Text('Tournament Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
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
                    widget.tournament.name,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Year ${widget.tournament.year}  •  Tour ID: ${widget.tournament.tourCode}',
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (widget.tournament.isCompleted) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Winner: ${widget.tournament.winnerTeamName ?? 'No Winner / Drawn'}',
                      style: const TextStyle(
                        color: AppColors.champagne,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),

            if (widget.isLocked) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.lock_outline, color: AppColors.gold, size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'This tournament is locked (read-only). Finished or past-year tournaments cannot be edited—only deleted.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              GestureDetector(
                onTap: _pickBanner,
                child: Container(
                  height: 130,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: hasImage ? null : Border.all(color: AppColors.gold),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: hasImage
                      ? Image.file(File(_imagePath!), fit: BoxFit.cover)
                      : const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 32,
                              color: AppColors.gold,
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Change Banner Image',
                              style: TextStyle(
                                color: AppColors.gold,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              if (hasImage)
                TextButton(
                  onPressed: () => setState(() => _imagePath = null),
                  child: const Text('Remove Banner'),
                ),
              const SizedBox(height: 16),

              TextField(
                controller: _seasonController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Season Number'),
              ),
              const SizedBox(height: 18),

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

              const SizedBox(height: 14),

              OutlinedButton.icon(
                onPressed: _openFinishTournamentDialog,
                icon: const Icon(Icons.emoji_events_outlined),
                label: const Text(
                  'Finish Tournament',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.gold,
                  side: const BorderSide(color: AppColors.gold),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],

            const SizedBox(height: 36),
            Divider(color: AppColors.danger.withValues(alpha: 0.3)),
            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: _confirmDelete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete Tournament'),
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
