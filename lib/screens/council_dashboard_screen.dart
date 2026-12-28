import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../database/database_helper.dart';
import '../models/award.dart';
import '../models/council.dart';
import '../theme/app_colors.dart';
import '../widgets/award_plaque_card.dart';
import 'council_settings_screen.dart';
import 'council_info_screen.dart';
import 'council_stats_screen.dart';
import 'hall_of_fame_screen.dart';
import 'teams_screen.dart';
import 'tournaments_screen.dart';

class CouncilDashboardScreen extends StatefulWidget {
  final Council council;

  const CouncilDashboardScreen({super.key, required this.council});

  @override
  State<CouncilDashboardScreen> createState() => _CouncilDashboardScreenState();
}

class _CouncilDashboardScreenState extends State<CouncilDashboardScreen> {
  late Council _council;
  List<AwardRecord> _hofAwards = [];
  bool _loadingHof = true;
  final PageController _hofPreviewController = PageController(
    viewportFraction: 0.88,
  );

  @override
  void initState() {
    super.initState();
    _council = widget.council;
    _loadHallOfFamePreview();
  }

  @override
  void dispose() {
    _hofPreviewController.dispose();
    super.dispose();
  }

  Future<void> _loadHallOfFamePreview() async {
    if (_council.id == null) {
      if (mounted) setState(() => _loadingHof = false);
      return;
    }
    try {
      final awards = await DatabaseHelper.instance.getAwardsByCouncil(
        _council.id!,
      );
      if (!mounted) return;
      setState(() {
        _hofAwards = awards;
        _loadingHof = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingHof = false);
    }
  }

  Future<void> _openSettings() async {
    final result = await Navigator.push<dynamic>(
      context,
      MaterialPageRoute(
        builder: (_) => CouncilSettingsScreen(council: _council),
      ),
    );

    if (!mounted) return;

    if (result == 'deleted') {
      Navigator.pop(context);
    } else if (result is Council) {
      setState(() => _council = result);
    }
  }

  Future<void> _openHallOfFame() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => HallOfFameScreen(council: _council)),
    );
    _loadHallOfFamePreview();
  }

  Widget _buildCouncilLogo() {
    final hasFile =
        _council.logoPath != null && File(_council.logoPath!).existsSync();

    return Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: hasFile ? null : Border.all(color: AppColors.gold, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasFile
          ? Image.file(
              File(_council.logoPath!),
              fit: BoxFit.cover,
              width: 76,
              height: 76,
            )
          : Text(
              _council.name.isNotEmpty ? _council.name[0].toUpperCase() : 'C',
              style: const TextStyle(
                color: AppColors.gold,
                fontSize: 32,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }

  Widget _buildNavCircle({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.gold, width: 1.5),
            ),
            child: Icon(icon, color: AppColors.gold, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final previewItems = _hofAwards.take(10).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _council.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Council Logo + Name + Settings Icon
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.goldBorder),
              ),
              child: Row(
                children: [
                  _buildCouncilLogo(),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _council.name,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Est. ${_council.foundedYear}  •  ${_hofAwards.length} Hall of Fame Honor${_hofAwards.length == 1 ? '' : 's'}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _openSettings,
                    icon: const Icon(Icons.settings, size: 26),
                    color: AppColors.gold,
                    tooltip: 'Council Settings',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // 4 Circular Navigation Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildNavCircle(
                  icon: Icons.emoji_events_outlined,
                  label: 'Tournaments',
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TournamentsScreen(council: _council),
                      ),
                    );
                    _loadHallOfFamePreview();
                  },
                ),
                _buildNavCircle(
                  icon: Icons.groups_outlined,
                  label: 'Teams',
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TeamsScreen(council: _council),
                      ),
                    );
                    _loadHallOfFamePreview();
                  },
                ),
                _buildNavCircle(
                  icon: Icons.bar_chart,
                  label: 'Stats',
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CouncilStatsScreen(council: _council),
                      ),
                    );
                    _loadHallOfFamePreview();
                  },
                ),
                _buildNavCircle(
                  icon: Icons.info_outline,
                  label: 'Info',
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CouncilInfoScreen(council: _council),
                      ),
                    );
                    _loadHallOfFamePreview();
                  },
                ),
              ],
            ),

            const SizedBox(height: 28),

            // Hall of Fame Section Header + >>>
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.workspace_premium,
                      color: AppColors.gold,
                      size: 24,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Hall of Fame',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: _openHallOfFame,
                  child: const Text(
                    '>>>',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.gold,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Live Ceremonial Hall of Fame Carousel
            if (_loadingHof)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (previewItems.isEmpty)
              InkWell(
                onTap: _openHallOfFame,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 28,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.goldBorder),
                  ),
                  child: const Text(
                    'No Hall of Fame honors yet.\nFinish a tournament or complete a year to launch your first Awards Ceremony.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ),
              )
            else ...[
              SizedBox(
                height: 192,
                child: PageView.builder(
                  controller: _hofPreviewController,
                  padEnds: false,
                  itemCount: previewItems.length,
                  itemBuilder: (context, index) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: AwardMiniPlaqueCard(
                        award: previewItems[index],
                        onTap: _openHallOfFame,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: OutlinedButton.icon(
                  onPressed: _openHallOfFame,
                  icon: const Icon(Icons.auto_awesome, size: 16),
                  label: Text(
                    'Enter Hall of Fame (${_hofAwards.length} Honors)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.gold,
                    side: const BorderSide(color: AppColors.gold),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
