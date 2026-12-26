import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database_helper.dart';
import '../models/council.dart';
import '../theme/app_colors.dart';
import '../widgets/award_plaque_card.dart';
import 'council_dashboard_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Council> _councils = [];
  int _currentYear = 2025;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final councils = await DatabaseHelper.instance.getAllCouncils();
    final year = await DatabaseHelper.instance.getCurrentYear();
    if (!mounted) return;
    setState(() {
      _councils = councils;
      _currentYear = year;
      _isLoading = false;
    });
  }

  Future<void> _handleEndYear() async {
    final ongoingCount = await DatabaseHelper.instance
        .countOngoingTournaments();
    if (!mounted) return;

    // Strict Gate: block advancing if any tournament in any council is ongoing
    if (ongoingCount > 0) {
      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            'Cannot End Year $_currentYear',
            style: const TextStyle(color: AppColors.gold),
          ),
          content: Text(
            'There ${ongoingCount == 1 ? 'is 1 ongoing tournament' : 'are $ongoingCount ongoing tournaments'} across your councils.\n\nFinish (or delete) all ongoing tournaments before advancing to ${_currentYear + 1}.',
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

    final closingYear = _currentYear;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'End Year $closingYear?',
          style: const TextStyle(color: AppColors.gold),
        ),
        content: Text(
          'This will lock $closingYear as read-only across ALL councils, freeze Annual Ceremony awards (T20 / ODI / Test) into each council\'s Hall of Fame, and advance the app calendar to ${closingYear + 1}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.gold),
            child: Text('Hold Ceremony & Advance'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final frozenAwards = await DatabaseHelper.instance.endYearWithAwards(
        closingYear,
      );
      final newYear = await DatabaseHelper.instance.getCurrentYear();
      if (!mounted) return;
      setState(() => _currentYear = newYear);

      if (frozenAwards.isNotEmpty) {
        await showAwardsCeremonyDialog(
          context: context,
          ceremonyTitle: '$closingYear Annual Awards Ceremony',
          ceremonySubtitle:
              '${frozenAwards.length} Official Honors Frozen into the Hall of Fame',
          awards: frozenAwards,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Welcome to Year $newYear!'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _openCreateCouncilSheet() {
    final nameController = TextEditingController();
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
                    'Create Council',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppColors.gold,
                    ),
                  ),
                  const SizedBox(height: 16),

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
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.gold),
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
                                    size: 28,
                                    color: AppColors.gold,
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Logo',
                                    style: TextStyle(
                                      fontSize: 12,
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
                      labelText: 'Council Name',
                      hintText: 'e.g. International Cricket Council',
                    ),
                  ),
                  const SizedBox(height: 20),

                  ElevatedButton(
                    onPressed: () async {
                      final name = nameController.text.trim();
                      if (name.isEmpty) return;

                      await DatabaseHelper.instance.createCouncil(
                        Council(
                          name: name,
                          logoPath: pickedLogoPath,
                          foundedYear: _currentYear,
                          createdAt: DateTime.now(),
                        ),
                      );

                      if (context.mounted) Navigator.pop(context);
                      _loadData();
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
    );
  }

  Widget _buildYearBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                color: AppColors.gold,
                size: 18,
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ACTIVE YEAR',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                  Text(
                    '$_currentYear',
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: _handleEndYear,
            icon: const Icon(Icons.fast_forward_rounded, size: 18),
            label: const Text(
              'End Year',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.gold,
              side: const BorderSide(color: AppColors.gold),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogo(Council council, {double size = 56}) {
    final hasFile =
        council.logoPath != null && File(council.logoPath!).existsSync();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        border: Border.all(color: AppColors.gold, width: 1.2),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasFile
          ? Image.file(
              File(council.logoPath!),
              fit: BoxFit.cover,
              width: size,
              height: size,
            )
          : Text(
              council.name.isNotEmpty ? council.name[0].toUpperCase() : 'C',
              style: TextStyle(
                color: AppColors.gold,
                fontSize: size * 0.42,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Score Sim',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildYearBar(),
                Expanded(
                  child: _councils.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 32),
                            child: Text(
                              'No councils yet.\nCreate a council using the button below to get started.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                color: AppColors.textMuted,
                                height: 1.5,
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _councils.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final council = _councils[index];
                            return InkWell(
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => CouncilDashboardScreen(
                                      council: council,
                                    ),
                                  ),
                                );
                                _loadData();
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AppColors.goldBorder,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    _buildLogo(council),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            council.name,
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Est. ${council.foundedYear}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right,
                                      color: AppColors.gold,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _openCreateCouncilSheet,
              icon: const Icon(Icons.add),
              label: const Text(
                'Create Council',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
