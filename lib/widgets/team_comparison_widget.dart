import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../engine/stats_repository.dart';
import '../theme/app_colors.dart';

class TeamComparisonWidget extends StatelessWidget {
  final TeamComparisonData data;
  final String emptyMessage;

  const TeamComparisonWidget({
    super.key,
    required this.data,
    this.emptyMessage = 'No finalized matches available for comparison yet.',
  });

  Widget _buildOpposingBarRow({
    required String label,
    required String leftText,
    required String rightText,
    required double leftVal,
    required double rightVal,
  }) {
    final maxVal = math.max(math.max(leftVal, rightVal), 1.0);
    final leftFrac = (leftVal / maxVal).clamp(0.0, 1.0);
    final rightFrac = (rightVal / maxVal).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          // Left Bar + Pill (Team A — Gold)
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: leftVal > 0 ? math.max(0.10, leftFrac) : 0.0,
                      child: Container(
                        height: 18,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppColors.gold.withValues(alpha: 0.45),
                              AppColors.gold,
                            ],
                          ),
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(9),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  constraints: const BoxConstraints(minWidth: 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: leftVal >= rightVal && leftVal > 0
                          ? AppColors.gold
                          : AppColors.goldBorder,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    leftText,
                    style: TextStyle(
                      color: leftVal >= rightVal && leftVal > 0
                          ? AppColors.gold
                          : AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Center Stat Label
          SizedBox(
            width: 82,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),

          // Right Pill + Bar (Team B — Silver)
          Expanded(
            child: Row(
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: rightVal >= leftVal && rightVal > 0
                          ? AppColors.silver
                          : AppColors.goldBorder,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    rightText,
                    style: TextStyle(
                      color: rightVal >= leftVal && rightVal > 0
                          ? AppColors.silver
                          : AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: rightVal > 0
                          ? math.max(0.10, rightFrac)
                          : 0.0,
                      child: Container(
                        height: 18,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppColors.silver,
                              AppColors.silver.withValues(alpha: 0.45),
                            ],
                          ),
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(9),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaderSection({
    required String title,
    required String leftPlayer,
    required int leftVal,
    required String rightPlayer,
    required int rightVal,
  }) {
    final maxVal = math.max(math.max(leftVal, rightVal), 1);
    final leftFrac = (leftVal / maxVal).clamp(0.0, 1.0);
    final rightFrac = (rightVal / maxVal).clamp(0.0, 1.0);

    return Column(
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppColors.gold,
            fontSize: 13.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FractionallySizedBox(
                        widthFactor: leftVal > 0
                            ? math.max(0.12, leftFrac)
                            : 0.0,
                        child: Container(
                          height: 16,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.gold.withValues(alpha: 0.4),
                                AppColors.gold,
                              ],
                            ),
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    constraints: const BoxConstraints(minWidth: 46),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.gold),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$leftVal',
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Row(
                children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 46),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.silver),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$rightVal',
                      style: const TextStyle(
                        color: AppColors.silver,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: rightVal > 0
                            ? math.max(0.12, rightFrac)
                            : 0.0,
                        child: Container(
                          height: 16,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.silver,
                                AppColors.silver.withValues(alpha: 0.4),
                              ],
                            ),
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                alignment: Alignment.center,
                child: Text(
                  leftPlayer,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                alignment: Alignment.center,
                child: Text(
                  rightPlayer,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.goldBorder),
        ),
        child: Text(
          emptyMessage,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 13,
            height: 1.5,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Team Names Header
          Row(
            children: [
              Expanded(
                child: Text(
                  data.teamAName.toUpperCase(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.gold,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  data.teamBName.toUpperCase(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: AppColors.silver,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: AppColors.gold.withValues(alpha: 0.2), height: 1),
          const SizedBox(height: 10),

          // Core Comparison Bars
          _buildOpposingBarRow(
            label: 'Matches',
            leftText: '${data.matchesA}',
            rightText: '${data.matchesB}',
            leftVal: data.matchesA.toDouble(),
            rightVal: data.matchesB.toDouble(),
          ),
          _buildOpposingBarRow(
            label: 'Won',
            leftText: '${data.wonA}',
            rightText: '${data.wonB}',
            leftVal: data.wonA.toDouble(),
            rightVal: data.wonB.toDouble(),
          ),
          _buildOpposingBarRow(
            label: 'Lost',
            leftText: '${data.lostA}',
            rightText: '${data.lostB}',
            leftVal: data.lostA.toDouble(),
            rightVal: data.lostB.toDouble(),
          ),
          _buildOpposingBarRow(
            label: 'Win %',
            leftText: data.winPctA.toStringAsFixed(1),
            rightText: data.winPctB.toStringAsFixed(1),
            leftVal: data.winPctA,
            rightVal: data.winPctB,
          ),
          _buildOpposingBarRow(
            label: 'High Score',
            leftText: '${data.highScoreA}',
            rightText: '${data.highScoreB}',
            leftVal: data.highScoreA.toDouble(),
            rightVal: data.highScoreB.toDouble(),
          ),
          _buildOpposingBarRow(
            label: 'Low Score',
            leftText: '${data.lowScoreA}',
            rightText: '${data.lowScoreB}',
            leftVal: data.lowScoreA.toDouble(),
            rightVal: data.lowScoreB.toDouble(),
          ),

          const SizedBox(height: 14),
          Divider(color: AppColors.gold.withValues(alpha: 0.2), height: 1),
          const SizedBox(height: 16),

          // Individual Headliners
          _buildLeaderSection(
            title: 'Most Runs',
            leftPlayer: data.mostRunsPlayerA,
            leftVal: data.mostRunsA,
            rightPlayer: data.mostRunsPlayerB,
            rightVal: data.mostRunsB,
          ),
          const SizedBox(height: 18),
          _buildLeaderSection(
            title: 'Most Wickets',
            leftPlayer: data.mostWktsPlayerA,
            leftVal: data.mostWktsA,
            rightPlayer: data.mostWktsPlayerB,
            rightVal: data.mostWktsB,
          ),
        ],
      ),
    );
  }
}
