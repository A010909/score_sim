import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'council_stats_screen.dart';
import '../models/council.dart';
import '../theme/app_colors.dart';
import 'council_settings_screen.dart';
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

  @override
  void initState() {
    super.initState();
    _council = widget.council;
  }

  void _showComingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$feature — coming next!'),
        duration: const Duration(seconds: 1),
      ),
    );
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

  Widget _buildCouncilLogo() {
    final hasFile =
        _council.logoPath != null && File(_council.logoPath!).existsSync();

    return Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold, width: 1.2),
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
                    child: Text(
                      _council.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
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
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TournamentsScreen(council: _council),
                      ),
                    );
                  },
                ),
                _buildNavCircle(
                  icon: Icons.groups_outlined,
                  label: 'Teams',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TeamsScreen(council: _council),
                      ),
                    );
                  },
                ),
                _buildNavCircle(
                  icon: Icons.bar_chart,
                  label: 'Stats',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CouncilStatsScreen(council: _council),
                      ),
                    );
                  },
                ),
                _buildNavCircle(
                  icon: Icons.info_outline,
                  label: 'Info',
                  onTap: () => _showComingSoon('Info'),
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
                  onPressed: () => _showComingSoon('Hall of Fame Full Page'),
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

            // Hall of Fame Empty State Placeholder
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.goldBorder),
              ),
              child: const Text(
                'No Hall of Fame awards yet.\nStatic awards will appear here once awarded.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
