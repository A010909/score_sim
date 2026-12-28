import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../engine/media_storage.dart';
import 'tournament_detail_screen.dart';
import '../database/database_helper.dart';
import '../models/council.dart';
import '../models/tournament.dart';
import '../theme/app_colors.dart';

class TournamentsScreen extends StatefulWidget {
  final Council council;

  const TournamentsScreen({super.key, required this.council});

  @override
  State<TournamentsScreen> createState() => _TournamentsScreenState();
}

class _TournamentsScreenState extends State<TournamentsScreen> {
  int _currentYear = 2025;
  int _selectedYear = 2025;
  List<int> _availableYears = [2025];
  List<TournamentEdition> _tournaments = [];
  List<Competition> _competitions = [];
  bool _isLoading = true;

  bool get _isReadOnly => _selectedYear < _currentYear;

  @override
  void initState() {
    super.initState();
    _initScreen();
  }

  Future<void> _initScreen() async {
    final currentYear = await DatabaseHelper.instance.getCurrentYear();
    final startYear = widget.council.foundedYear <= currentYear
        ? widget.council.foundedYear
        : currentYear;

    final years = <int>[];
    for (int y = currentYear; y >= startYear; y--) {
      years.add(y);
    }

    _currentYear = currentYear;
    _selectedYear = currentYear;
    _availableYears = years;

    await _loadTournaments();
  }

  Future<void> _loadTournaments() async {
    if (widget.council.id == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }
    try {
      final tournaments = await DatabaseHelper.instance
          .getTournamentsByCouncilAndYear(widget.council.id!, _selectedYear);
      final competitions = await DatabaseHelper.instance
          .getCompetitionsByCouncil(widget.council.id!);

      if (!mounted) return;
      setState(() {
        _tournaments = tournaments;
        _competitions = competitions;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load tournaments: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openCreateTournamentSheet() {
    if (_isReadOnly) return;

    final nameController = TextEditingController();
    final seasonController = TextEditingController(text: '1');
    String? pickedImagePath;
    String? errorMsg;
    bool isSheetOpen = true;
    int seasonLookupSeq = 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<void> suggestSeasonForName(String rawName) async {
              if (widget.council.id == null) return;
              final seq = ++seasonLookupSeq;
              final nextSeason = await DatabaseHelper.instance
                  .getNextSeasonNumber(widget.council.id!, rawName);
              if (!isSheetOpen || seq != seasonLookupSeq) return;
              seasonController.text = nextSeason.toString();
            }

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
                          'Create Tournament',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppColors.gold,
                          ),
                        ),
                        // Engraved Year (read-only)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.gold),
                          ),
                          child: Text(
                            'Year $_currentYear',
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Optional Banner Image Picker
                    GestureDetector(
                      onTap: () async {
                        final picker = ImagePicker();
                        final image = await picker.pickImage(
                          source: ImageSource.gallery,
                        );
                        if (image != null) {
                          final saved = await MediaStorage.persistPickedImage(
                            image.path,
                            prefix: 'tournament',
                          );
                          if (saved != null) {
                            setSheetState(() => pickedImagePath = saved);
                          }
                        }
                      },
                      child: Container(
                        height: 110,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: pickedImagePath != null
                              ? null
                              : Border.all(color: AppColors.goldBorder),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: pickedImagePath != null
                            ? Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.file(
                                    File(pickedImagePath!),
                                    fit: BoxFit.cover,
                                  ),
                                  Positioned(
                                    top: 6,
                                    right: 6,
                                    child: GestureDetector(
                                      onTap: () => setSheetState(
                                        () => pickedImagePath = null,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          color: Colors.black87,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.close,
                                          size: 16,
                                          color: AppColors.gold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 30,
                                    color: AppColors.gold,
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Add Tournament Banner (Optional)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Quick-pick existing competitions to continue their seasons
                    if (_competitions.isNotEmpty) ...[
                      const Text(
                        'Continue Existing Tournament',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _competitions.map((comp) {
                          return ActionChip(
                            label: Text(comp.name),
                            backgroundColor: AppColors.surfaceElevated,
                            side: const BorderSide(color: AppColors.goldBorder),
                            labelStyle: const TextStyle(
                              color: AppColors.gold,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                            onPressed: () async {
                              nameController.text = comp.name;
                              await suggestSeasonForName(comp.name);
                              setSheetState(() => errorMsg = null);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                    ],

                    TextField(
                      controller: nameController,
                      textCapitalization: TextCapitalization.words,
                      onChanged: (val) {
                        suggestSeasonForName(val);
                      },
                      decoration: const InputDecoration(
                        labelText: 'Tournament Name',
                        hintText: 'e.g. APL, World Cup',
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: seasonController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Season Number',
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
                        final name = nameController.text.trim();
                        final season = int.tryParse(
                          seasonController.text.trim(),
                        );

                        if (name.isEmpty) {
                          setSheetState(
                            () => errorMsg = 'Enter a tournament name.',
                          );
                          return;
                        }
                        if (season == null || season < 1) {
                          setSheetState(
                            () => errorMsg = 'Season must be 1 or higher.',
                          );
                          return;
                        }
                        if (widget.council.id == null) return;

                        await DatabaseHelper.instance.createTournament(
                          councilId: widget.council.id!,
                          name: name,
                          year: _currentYear,
                          seasonNumber: season,
                          imagePath: pickedImagePath,
                        );

                        if (context.mounted) Navigator.pop(context);
                        _loadTournaments();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text(
                        'Create Tournament',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      isSheetOpen = false;
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        nameController.dispose();
        seasonController.dispose();
      });
    });
  }

  Widget _buildYearDropdownBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: _selectedYear,
                dropdownColor: AppColors.surface,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.gold,
                ),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
                items: _availableYears.map((year) {
                  final label = year == _currentYear
                      ? 'Current Year - $year'
                      : 'Year - $year';
                  return DropdownMenuItem<int>(value: year, child: Text(label));
                }).toList(),
                onChanged: (value) {
                  if (value == null || value == _selectedYear) return;
                  setState(() {
                    _selectedYear = value;
                    _isLoading = true;
                  });
                  _loadTournaments();
                },
              ),
            ),
          ),
          if (_isReadOnly)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.goldBorder),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Read-Only',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTournamentCard(TournamentEdition tournament) {
    final hasImage =
        tournament.imagePath != null &&
        File(tournament.imagePath!).existsSync();

    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TournamentDetailScreen(
              tournament: tournament,
              council: widget.council,
            ),
          ),
        );
        _loadTournaments();
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.goldBorder, width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Banner Image or Styled Fallback
            SizedBox(
              height: 130,
              child: hasImage
                  ? Image.file(
                      File(tournament.imagePath!),
                      fit: BoxFit.cover,
                      width: double.infinity,
                    )
                  : Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.surfaceElevated,
                            AppColors.gold.withValues(alpha: 0.14),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.emoji_events_outlined,
                          size: 46,
                          color: AppColors.gold,
                        ),
                      ),
                    ),
            ),

            // Tournament Title, Season & Winner / Status
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tournament.name,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        child: Text(
                          'Season ${tournament.seasonNumber}',
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tournament.isCompleted
                            ? 'Winner - ${tournament.winnerTeamName ?? 'Completed'}'
                            : 'Status - Ongoing',
                        style: TextStyle(
                          color: tournament.isCompleted
                              ? AppColors.champagne
                              : AppColors.textMuted,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        color: AppColors.gold,
                        size: 20,
                      ),
                    ],
                  ),
                ],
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
        title: const Text(
          'Tournaments',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildYearDropdownBar(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _tournaments.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        _isReadOnly
                            ? 'No tournaments were played in $_selectedYear.'
                            : 'No tournaments in $_selectedYear yet.\nTap + Create Tournament below to start one.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 15,
                          height: 1.5,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: _tournaments.length,
                    separatorBuilder: (_, index) => const SizedBox(height: 16),
                    itemBuilder: (context, index) {
                      return _buildTournamentCard(_tournaments[index]);
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: AppColors.gold.withValues(alpha: 0.3)),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: _isReadOnly
              ? SizedBox(
                  height: 50,
                  width: double.infinity,
                  child: Center(
                    child: Text(
                      'Viewing $_selectedYear (Read-Only)',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                )
              : SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: _openCreateTournamentSheet,
                    icon: const Icon(Icons.add),
                    label: const Text(
                      'Create Tournament',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
