import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/award.dart';
import '../theme/app_colors.dart';
import 'player_avatar.dart';

IconData awardIconForType(String awardType) => switch (awardType) {
  'champion' || 'team_of_year' => Icons.emoji_events,
  'pott' || 'cricketer_of_year' => Icons.workspace_premium,
  'golden_bat' ||
  'batter_of_year' ||
  'year_top_scorer' ||
  'best_knock' => Icons.sports_cricket,
  'golden_ball' ||
  'bowler_of_year' ||
  'year_top_wicket_taker' ||
  'best_spell' => Icons.sports_baseball,
  'allrounder_of_year' => Icons.auto_awesome,
  'super_striker' ||
  'six_machine' ||
  'year_super_striker' => Icons.local_fire_department,
  'best_economy' => Icons.shield_outlined,
  'golden_gloves' || 'year_golden_hands' => Icons.pan_tool_alt_outlined,
  'year_clutch_king' => Icons.bolt,
  _ => Icons.military_tech,
};

Color awardAccentForType(String awardType) => switch (awardType) {
  'champion' ||
  'pott' ||
  'cricketer_of_year' ||
  'team_of_year' ||
  'golden_bat' ||
  'golden_ball' => AppColors.gold,
  'batter_of_year' ||
  'bowler_of_year' ||
  'allrounder_of_year' ||
  'year_clutch_king' => AppColors.champagne,
  'best_economy' || 'golden_gloves' || 'year_golden_hands' => AppColors.silver,
  _ => AppColors.bronze,
};

/// Monumental standalone ceremony plaque card designed to stand on its own stage.
class AwardPlaqueCard extends StatelessWidget {
  final AwardRecord award;
  final VoidCallback? onActionTap;
  final String? actionLabel;

  const AwardPlaqueCard({
    super.key,
    required this.award,
    this.onActionTap,
    this.actionLabel,
  });

  Widget _buildRecipientEmblem(Color accent) {
    if (!award.isTeamAward) {
      return Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: accent, width: 2.0),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.28),
              blurRadius: 18,
              spreadRadius: 2,
            ),
          ],
        ),
        child: PlayerAvatar(
          photoPath: award.recipientImage,
          jerseyNumber: award.recipientJersey,
          size: 86,
        ),
      );
    }

    final hasLogo =
        award.recipientImage != null &&
        File(award.recipientImage!).existsSync();
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: accent, width: 2.0),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.28),
            blurRadius: 18,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Container(
        width: 86,
        height: 86,
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          shape: BoxShape.circle,
          border: hasLogo
              ? null
              : Border.all(color: accent.withValues(alpha: 0.6), width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        child: hasLogo
            ? Image.file(
                File(award.recipientImage!),
                fit: BoxFit.cover,
                width: 86,
                height: 86,
              )
            : Text(
                award.recipientSub.isNotEmpty
                    ? award.recipientSub
                    : (award.recipientName.length >= 3
                          ? award.recipientName.substring(0, 3).toUpperCase()
                          : award.recipientName.toUpperCase()),
                style: TextStyle(
                  color: accent,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = awardAccentForType(award.awardType);
    final icon = awardIconForType(award.awardType);

    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0.0, -0.78),
          radius: 1.15,
          colors: [
            accent.withValues(alpha: 0.24),
            AppColors.surface,
            const Color(0xFF0C0C0C),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: accent.withValues(alpha: 0.85), width: 1.6),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.16),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
          const BoxShadow(
            color: Colors.black87,
            blurRadius: 16,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Container(
        margin: const EdgeInsets.all(6),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: 0.28), width: 0.9),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // 1. Top Ceremony Tag Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accent.withValues(alpha: 0.55)),
              ),
              child: Text(
                award.ceremonyBanner,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: accent,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
            ),

            if (award.councilName.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                award.councilName.toUpperCase(),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                ),
              ),
            ],

            const SizedBox(height: 14),

            // 2. Crest Icon & Ornate Wing Lines
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Container(
                    height: 1,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          accent.withValues(alpha: 0.7),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.4),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                  child: Icon(icon, color: Colors.black, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    height: 1,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          accent.withValues(alpha: 0.7),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // 3. Award Title
            Text(
              award.awardTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: accent,
                fontSize: 15,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.3,
              ),
            ),

            const SizedBox(height: 18),

            // 4. Giant Glowing Recipient Avatar / Logo
            _buildRecipientEmblem(accent),

            const SizedBox(height: 14),

            // 5. Winner Name & Subtitle
            Text(
              award.recipientName,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w900,
                height: 1.15,
              ),
            ),
            if (award.recipientSub.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                award.isTeamAward
                    ? '${award.recipientSub}  •  ${award.year}'
                    : '${award.recipientSub}  •  ${award.formatLabel}',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                ),
              ),
            ],

            const SizedBox(height: 16),

            // 6. Engraved Stat Headline Plaque
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withValues(alpha: 0.5)),
              ),
              child: Column(
                children: [
                  Text(
                    award.statHeadline,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: accent,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    award.statDetails,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.champagne,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),

            // 7. Direct Inspect Action
            if (onActionTap != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: onActionTap,
                icon: Icon(
                  award.isTeamAward
                      ? Icons.groups_outlined
                      : Icons.person_outline,
                  size: 16,
                ),
                label: Text(
                  actionLabel ??
                      (award.isTeamAward
                          ? 'Open Team Page'
                          : 'View Player Profile'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  side: BorderSide(color: accent.withValues(alpha: 0.7)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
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

/// Compact standalone ceremony trophy card for Council Dashboard & Player Trophy Cabinet.
class AwardMiniPlaqueCard extends StatelessWidget {
  final AwardRecord award;
  final VoidCallback? onTap;

  const AwardMiniPlaqueCard({super.key, required this.award, this.onTap});

  @override
  Widget build(BuildContext context) {
    final accent = awardAccentForType(award.awardType);
    final icon = awardIconForType(award.awardType);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.0, -0.85),
            radius: 1.2,
            colors: [
              accent.withValues(alpha: 0.22),
              AppColors.surface,
              const Color(0xFF0E0E0E),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: 0.78), width: 1.3),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              award.ceremonyBanner,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accent,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: Colors.black, size: 18),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        award.awardTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        award.recipientName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: accent.withValues(alpha: 0.4)),
              ),
              child: Column(
                children: [
                  Text(
                    award.statHeadline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: accent,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    award.statDetails,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive Full-Screen Black & Gold Ceremony Modal for Tournament Finish & End Year.
Future<void> showAwardsCeremonyDialog({
  required BuildContext context,
  required String ceremonyTitle,
  required String ceremonySubtitle,
  required List<AwardRecord> awards,
}) async {
  if (awards.isEmpty) return;

  final pageController = PageController(viewportFraction: 0.90);
  int activePage = 0;

  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 20,
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(0, 18, 0, 16),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.gold, width: 1.4),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.workspace_premium,
                          color: AppColors.gold,
                          size: 32,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          ceremonyTitle.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          ceremonySubtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 410,
                    child: PageView.builder(
                      controller: pageController,
                      itemCount: awards.length,
                      onPageChanged: (i) => setModalState(() => activePage = i),
                      itemBuilder: (context, index) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Center(
                            child: SingleChildScrollView(
                              child: AwardPlaqueCard(award: awards[index]),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Honor ${activePage + 1} of ${awards.length}  •  Swipe →',
                          style: const TextStyle(
                            color: AppColors.champagne,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.gold,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'Continue',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  pageController.dispose();
}
