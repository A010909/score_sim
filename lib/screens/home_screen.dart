import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/media_storage.dart';
import '../database/database_helper.dart';
import '../engine/backup_service.dart';
import '../models/council.dart';
import '../theme/app_colors.dart';
import '../widgets/award_plaque_card.dart';
import 'app_guide_screen.dart';
import 'council_dashboard_screen.dart';
import '../app_info.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Council> _councils = [];
  int _currentYear = 2025;
  bool _isLoading = true;
  bool _isBackupBusy = false;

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

  void _openRulebook() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AppGuideScreen()),
    );
  }

  // ===========================================================================
  // SINGLE-FILE OFFLINE BACKUP & RESTORE SHEET
  // ===========================================================================
  void _openBackupSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.backup_outlined, color: AppColors.gold, size: 24),
                  SizedBox(width: 10),
                  Text(
                    'Complete Backup',
                    style: TextStyle(
                      color: AppColors.gold,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                '100% offline single-file (.scoresim) backup containing your entire database, every ball-by-ball log, ongoing live matches, ratings, Hall of Fame honors, and all custom logos, photos & banners.',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _isBackupBusy
                    ? null
                    : () {
                        Navigator.pop(sheetCtx);
                        _runExportBackup();
                      },
                icon: const Icon(Icons.upload_file_rounded),
                label: const Text(
                  'Export Complete Backup (.scoresim)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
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
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _isBackupBusy
                    ? null
                    : () {
                        Navigator.pop(sheetCtx);
                        _confirmAndImportBackup();
                      },
                icon: const Icon(Icons.download_for_offline_outlined),
                label: const Text(
                  'Import / Restore Backup (.scoresim)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.gold,
                  side: const BorderSide(color: AppColors.gold),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _runExportBackup() async {
    setState(() => _isBackupBusy = true);
    try {
      final result = await BackupService.exportFullBackup();
      if (!mounted) return;
      if (result.cancelled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup export cancelled.')),
        );
        return;
      }

      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(
            'Backup Saved Successfully',
            style: TextStyle(color: AppColors.gold),
          ),
          content: Text(
            'File: ${result.fileName}\n'
            'Size: ${result.sizeLabel}\n\n'
            '• Active Year: ${result.activeYear}\n'
            '• Councils: ${result.councilsCount}\n'
            '• Global Players: ${result.playersCount}\n'
            '• Matches: ${result.matchesCount}\n'
            '• Embedded Logos & Photos: ${result.mediaCount}',
            style: const TextStyle(height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(foregroundColor: AppColors.gold),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Backup export failed: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBackupBusy = false);
    }
  }

  Future<void> _confirmAndImportBackup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Restore Full Backup?',
          style: TextStyle(color: AppColors.gold),
        ),
        content: const Text(
          'Importing a .scoresim backup will replace ALL current data in the app with the selected backup.\n\nTip: Export a backup of your current universe first if you want to keep it.',
          style: TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.gold),
            child: const Text('Choose Backup File'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isBackupBusy = true);
    try {
      final result = await BackupService.importFullBackup();
      if (!mounted) return;
      if (result.cancelled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup import cancelled.')),
        );
        return;
      }

      await _loadData();
      if (!mounted) return;

      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(
            'Universe Restored!',
            style: TextStyle(color: AppColors.gold),
          ),
          content: Text(
            'Everything has been restored cleanly:\n\n'
            '• Active Year: ${result.activeYear}\n'
            '• Councils: ${result.councilsCount}\n'
            '• Teams: ${result.teamsCount}\n'
            '• Global Players: ${result.playersCount}\n'
            '• Matches: ${result.matchesCount}\n'
            '• Hall of Fame Honors: ${result.awardsCount}\n'
            '• Logos & Photos Relinked: ${result.mediaRestoredCount}',
            style: const TextStyle(height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(foregroundColor: AppColors.gold),
              child: const Text('Awesome'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Restore failed: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBackupBusy = false);
    }
  }

  Future<void> _handleEndYear() async {
    final ongoingCount = await DatabaseHelper.instance
        .countOngoingTournaments();
    if (!mounted) return;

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
            child: const Text('Hold Ceremony & Advance'),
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
                          final saved = await MediaStorage.persistPickedImage(
                            image.path,
                            prefix: 'council',
                          );
                          if (saved != null) {
                            setSheetState(() => pickedLogoPath = saved);
                          }
                        }
                      },
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(16),
                          border: pickedLogoPath != null
                              ? null
                              : Border.all(color: AppColors.gold),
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
    ).whenComplete(() {
      Future<void>.delayed(
        const Duration(milliseconds: 350),
        nameController.dispose,
      );
    });
  }

  Widget _buildYearBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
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

  Widget _buildCommandRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: _openRulebook,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.menu_book_rounded,
                      color: AppColors.gold,
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Rulebook & Guide',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: _isBackupBusy ? null : _openBackupSheet,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_isBackupBusy)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      const Icon(
                        Icons.backup_outlined,
                        color: AppColors.gold,
                        size: 18,
                      ),
                    const SizedBox(width: 8),
                    const Flexible(
                      child: Text(
                        'Backup & Restore',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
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
        border: hasFile ? null : Border.all(color: AppColors.gold, width: 1.2),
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
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: const Text(
                  AppInfo.versionTag,
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildYearBar(),
                _buildCommandRow(),
                Expanded(
                  child: _councils.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 32),
                            child: Text(
                              'No councils yet.\nCreate a council below or restore a .scoresim backup above.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15.5,
                                color: AppColors.textMuted,
                                height: 1.5,
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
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
