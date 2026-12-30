import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/match.dart';
import '../models/player.dart';
import '../models/tournament.dart';
import 'live_match_controller.dart';
import 'pdf_theme.dart';
import 'rating_engine.dart';

class MatchPdfExportResult {
  final bool cancelled;
  final String fileName;
  final int totalBytes;

  const MatchPdfExportResult({
    this.cancelled = false,
    this.fileName = '',
    this.totalBytes = 0,
  });

  String get sizeLabel {
    if (totalBytes < 1024) return '$totalBytes B';
    return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
  }
}

class MatchPdfExporter {
  /// Builds & saves a dark-theme Match Report PDF (offline via native Save dialog).
  /// Mirrors only sections visible on the live Match Centre screen.
  static Future<MatchPdfExportResult> exportAndSave({
    required CricketMatch match,
    required TournamentEdition tournament,
    required String councilName,
    required LiveMatchController controller,
    required List<TeamPlayer> teamAXI,
    required List<TeamPlayer> teamBXI,
  }) async {
    final pdfBytes = await buildPdfBytes(
      match: match,
      tournament: tournament,
      councilName: councilName,
      controller: controller,
      teamAXI: teamAXI,
      teamBXI: teamBXI,
    );

    final safeA = _sanitize(match.teamAShortName);
    final safeB = _sanitize(match.teamBShortName);
    final fileName =
        'ScoreSim_${safeA}_vs_${safeB}_Y${match.year}_M${match.id ?? 0}.pdf';

    final savedUri = await FilePicker.saveFile(
      dialogTitle: 'Save Match Report PDF',
      fileName: fileName,
      bytes: pdfBytes,
    );

    if (savedUri == null) {
      return const MatchPdfExportResult(cancelled: true);
    }

    return MatchPdfExportResult(
      cancelled: false,
      fileName: fileName,
      totalBytes: pdfBytes.length,
    );
  }

  static Future<Uint8List> buildPdfBytes({
    required CricketMatch match,
    required TournamentEdition tournament,
    required String councilName,
    required LiveMatchController controller,
    required List<TeamPlayer> teamAXI,
    required List<TeamPlayer> teamBXI,
  }) async {
    final doc = pw.Document(
      title: '${match.teamAName} vs ${match.teamBName} - Match Report',
      author: 'Score Sim',
    );
    final pageTheme = AppPdfTheme.buildPageTheme();
    final footerText =
        'Score Sim Match Report  |  Match ID: sim#${match.id ?? 0}';

    final mainInnings = controller.innings
        .where((i) => !i.isSuperOver)
        .toList();
    final superOverInnings = controller.innings
        .where((i) => i.isSuperOver)
        .toList();

    final isAbandoned = controller.phase == LiveMatchPhase.abandoned;
    final stars = controller.phase == LiveMatchPhase.completed
        ? controller.buildSuperStars()
        : <MatchSuperStar>[];
    final potm = stars.isNotEmpty ? stars.first : null;

    final Map<int, TeamPlayer> squadById = {
      for (final tp in [...teamAXI, ...teamBXI])
        if (tp.player.id != null) tp.player.id!: tp,
    };

    // -------------------------------------------------------------------------
    // PAGE 1: MATCH REPORT (Header, Result, POTM, Match Info, Match Summary)
    // -------------------------------------------------------------------------
    doc.addPage(
      pw.MultiPage(
        pageTheme: pageTheme,
        footer: (ctx) => AppPdfTheme.buildFooter(ctx, leftLabel: footerText),
        build: (_) => [
          _buildCoverHeader(match, mainInnings),
          pw.SizedBox(height: 12),
          _buildResultAndPotmCards(
            match: match,
            controller: controller,
            isAbandoned: isAbandoned,
            potm: potm,
            potmPlayer: potm != null ? squadById[potm.playerId] : null,
          ),
          pw.SizedBox(height: 14),
          _buildMatchInfoCard(
            match: match,
            tournament: tournament,
            councilName: councilName,
          ),
          pw.SizedBox(height: 14),
          _buildMatchSummaryCard(
            match: match,
            mainInnings: mainInnings,
            superOverInnings: superOverInnings,
          ),
        ],
      ),
    );

    // -------------------------------------------------------------------------
    // PAGES 2-3+: FULL INNINGS SCORECARDS (Main Innings)
    // -------------------------------------------------------------------------
    for (int i = 0; i < mainInnings.length; i++) {
      final inn = mainInnings[i];
      doc.addPage(
        pw.MultiPage(
          pageTheme: pageTheme,
          footer: (ctx) => AppPdfTheme.buildFooter(ctx, leftLabel: footerText),
          build: (_) => _buildInningsScorecardWidgets(inn, isSuperOver: false),
        ),
      );
    }

    // Optional compact Super Over Scorecard page (only if Super Over was played)
    if (superOverInnings.isNotEmpty) {
      doc.addPage(
        pw.MultiPage(
          pageTheme: pageTheme,
          footer: (ctx) => AppPdfTheme.buildFooter(ctx, leftLabel: footerText),
          build: (_) {
            final widgets = <pw.Widget>[
              AppPdfTheme.sectionHeader('SUPER OVER SCORECARD'),
              pw.SizedBox(height: 10),
            ];
            for (final so in superOverInnings) {
              widgets.addAll(
                _buildInningsScorecardWidgets(so, isSuperOver: true),
              );
              widgets.add(pw.SizedBox(height: 14));
            }
            return widgets;
          },
        ),
      );
    }

    // -------------------------------------------------------------------------
    // OVER COMPARISON PAGES (Side-by-Side 1st vs 2nd Innings)
    // -------------------------------------------------------------------------
    if (mainInnings.isNotEmpty) {
      final inn1 = mainInnings[0];
      final inn2 = mainInnings.length > 1 ? mainInnings[1] : null;
      final sum1 = inn1.buildOverSummaries();
      final sum2 = inn2?.buildOverSummaries() ?? const <OverSummarySnapshot>[];
      final maxOvers = math.max(sum1.length, sum2.length);

      if (maxOvers > 0) {
        doc.addPage(
          pw.MultiPage(
            pageTheme: pageTheme,
            header: (_) => pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 8),
              child: _buildOverComparisonHeader(inn1, inn2),
            ),
            footer: (ctx) =>
                AppPdfTheme.buildFooter(ctx, leftLabel: footerText),
            build: (_) {
              return List.generate(maxOvers, (idx) {
                final ov1 = idx < sum1.length ? sum1[idx] : null;
                final ov2 = idx < sum2.length ? sum2[idx] : null;
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 7),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: ov1 != null
                            ? _buildOverCard(ov1, AppPdfColors.gold)
                            : pw.SizedBox(),
                      ),
                      pw.SizedBox(width: 10),
                      pw.Expanded(
                        child: ov2 != null
                            ? _buildOverCard(ov2, AppPdfColors.silver)
                            : pw.SizedBox(),
                      ),
                    ],
                  ),
                );
              });
            },
          ),
        );
      }
    }

    // -------------------------------------------------------------------------
    // FINAL SECTION: TOP MATCH IMPACT (SUPER STARS)
    // -------------------------------------------------------------------------
    if (stars.isNotEmpty) {
      final displayStars = stars.take(12).toList();
      doc.addPage(
        pw.MultiPage(
          pageTheme: pageTheme,
          footer: (ctx) => AppPdfTheme.buildFooter(ctx, leftLabel: footerText),
          build: (_) => [
            AppPdfTheme.sectionHeader(
              'TOP MATCH IMPACT (SUPER STARS)',
              trailing: controller.phase == LiveMatchPhase.completed
                  ? 'POTM & IMPACT RATINGS'
                  : 'MATCH IMPACT',
            ),
            pw.SizedBox(height: 10),
            if (potm != null) ...[
              _buildSuperStarPodiumBanner(potm, squadById[potm.playerId]),
              pw.SizedBox(height: 10),
            ],
            ...displayStars.asMap().entries.map((entry) {
              return _buildSuperStarRow(entry.key + 1, entry.value);
            }),
          ],
        ),
      );
    }

    return doc.save();
  }

  // ===========================================================================
  // PAGE 1 WIDGETS
  // ===========================================================================
  static pw.Widget _buildCoverHeader(
    CricketMatch match,
    List<InningsState> mainInnings,
  ) {
    final innA = mainInnings.isNotEmpty ? mainInnings[0] : null;
    final innB = mainInnings.length > 1 ? mainInnings[1] : null;

    String? logoFor(int? teamId) {
      if (teamId == match.teamAId) return match.teamALogoPath;
      if (teamId == match.teamBId) return match.teamBLogoPath;
      return null;
    }

    String shortFor(int? teamId) {
      if (teamId == match.teamAId) return match.teamAShortName;
      if (teamId == match.teamBId) return match.teamBShortName;
      return 'TM';
    }

    pw.Widget teamScoreBlock(InningsState inn, PdfColor scoreColor) {
      return pw.Expanded(
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            AppPdfTheme.buildTeamEmblem(
              logoPath: logoFor(inn.battingTeamId),
              shortName: shortFor(inn.battingTeamId),
              size: 46,
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              inn.battingTeamName.toUpperCase(),
              textAlign: pw.TextAlign.center,
              maxLines: 2,
              style: pw.TextStyle(
                color: AppPdfColors.textPrimary,
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              '${inn.runs}-${inn.wickets} in ${inn.oversText} overs',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                color: scoreColor,
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    return pw.Container(
      padding: const pw.EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: const pw.BoxDecoration(
        color: AppPdfColors.surface,
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(12)),
        border: pw.Border.fromBorderSide(
          pw.BorderSide(color: AppPdfColors.gold, width: 1.2),
        ),
      ),
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Text(
            'MATCH REPORT',
            style: pw.TextStyle(
              color: AppPdfColors.gold,
              fontSize: 13.5,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            '${match.matchTitle.toUpperCase()}  |  ${match.format.label}  |  YEAR ${match.year}',
            style: const pw.TextStyle(
              color: AppPdfColors.textMuted,
              fontSize: 8.5,
            ),
          ),
          pw.SizedBox(height: 12),
          if (innA != null && innB != null)
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                teamScoreBlock(innA, AppPdfColors.gold),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 10),
                  child: pw.Text(
                    'VS',
                    style: pw.TextStyle(
                      color: AppPdfColors.gold,
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                teamScoreBlock(innB, AppPdfColors.champagne),
              ],
            )
          else
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      AppPdfTheme.buildTeamEmblem(
                        logoPath: match.teamALogoPath,
                        shortName: match.teamAShortName,
                        size: 46,
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        match.teamAName.toUpperCase(),
                        textAlign: pw.TextAlign.center,
                        maxLines: 2,
                        style: pw.TextStyle(
                          color: AppPdfColors.textPrimary,
                          fontSize: 10.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      if (innA != null && innA.battingTeamId == match.teamAId)
                        pw.Text(
                          '${innA.runs}-${innA.wickets} in ${innA.oversText} overs',
                          style: pw.TextStyle(
                            color: AppPdfColors.gold,
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 10),
                  child: pw.Text(
                    'VS',
                    style: pw.TextStyle(
                      color: AppPdfColors.gold,
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Expanded(
                  child: pw.Column(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      AppPdfTheme.buildTeamEmblem(
                        logoPath: match.teamBLogoPath,
                        shortName: match.teamBShortName,
                        size: 46,
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        match.teamBName.toUpperCase(),
                        textAlign: pw.TextAlign.center,
                        maxLines: 2,
                        style: pw.TextStyle(
                          color: AppPdfColors.textPrimary,
                          fontSize: 10.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      if (innA != null && innA.battingTeamId == match.teamBId)
                        pw.Text(
                          '${innA.runs}-${innA.wickets} in ${innA.oversText} overs',
                          style: pw.TextStyle(
                            color: AppPdfColors.gold,
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// NOTE: Uses CrossAxisAlignment.start + minHeight (never .stretch inside MultiPage).
  static pw.Widget _buildResultAndPotmCards({
    required CricketMatch match,
    required LiveMatchController controller,
    required bool isAbandoned,
    required MatchSuperStar? potm,
    required TeamPlayer? potmPlayer,
  }) {
    final winnerId = match.winnerTeamId ?? controller.winnerTeamId;
    final hasWinner = !isAbandoned && winnerId != null;
    final winnerLogo = hasWinner
        ? (winnerId == match.teamAId
              ? match.teamALogoPath
              : match.teamBLogoPath)
        : null;
    final winnerShort = hasWinner
        ? (winnerId == match.teamAId
              ? match.teamAShortName
              : match.teamBShortName)
        : 'NR';

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Container(
            constraints: const pw.BoxConstraints(minHeight: 60),
            padding: const pw.EdgeInsets.all(11),
            decoration: pw.BoxDecoration(
              color: AppPdfColors.surface,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
              border: pw.Border.all(
                color: isAbandoned
                    ? AppPdfColors.dangerBorder
                    : AppPdfColors.goldBorder,
                width: 0.9,
              ),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                if (hasWinner)
                  AppPdfTheme.buildTeamEmblem(
                    logoPath: winnerLogo,
                    shortName: winnerShort,
                    size: 36,
                  )
                else
                  pw.Container(
                    width: 36,
                    height: 36,
                    decoration: pw.BoxDecoration(
                      color: AppPdfColors.surfaceElevated,
                      shape: pw.BoxShape.circle,
                      border: pw.Border.all(
                        color: isAbandoned
                            ? AppPdfColors.danger
                            : AppPdfColors.gold,
                        width: 1.2,
                      ),
                    ),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      isAbandoned ? 'NR' : 'TIE',
                      style: pw.TextStyle(
                        color: isAbandoned
                            ? AppPdfColors.danger
                            : AppPdfColors.gold,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(
                    mainAxisSize: pw.MainAxisSize.min,
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        hasWinner ? 'WINNER / RESULT' : 'RESULT',
                        style: const pw.TextStyle(
                          color: AppPdfColors.textMuted,
                          fontSize: 7.5,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        controller.resultSummary ??
                            match.resultSummary ??
                            'Match Finished',
                        style: pw.TextStyle(
                          color: isAbandoned
                              ? AppPdfColors.danger
                              : AppPdfColors.gold,
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (potm != null) ...[
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Container(
              constraints: const pw.BoxConstraints(minHeight: 60),
              padding: const pw.EdgeInsets.all(11),
              decoration: const pw.BoxDecoration(
                color: AppPdfColors.surface,
                borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
                border: pw.Border.fromBorderSide(
                  pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.9),
                ),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  AppPdfTheme.buildPlayerEmblem(
                    photoPath: potmPlayer?.player.photoPath,
                    jerseyNumber: potmPlayer?.player.jerseyNumber ?? 0,
                    size: 36,
                  ),
                  pw.SizedBox(width: 10),
                  pw.Expanded(
                    child: pw.Column(
                      mainAxisSize: pw.MainAxisSize.min,
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'PLAYER OF THE MATCH',
                          style: const pw.TextStyle(
                            color: AppPdfColors.textMuted,
                            fontSize: 7.5,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          potm.playerName,
                          maxLines: 1,
                          style: pw.TextStyle(
                            color: AppPdfColors.textPrimary,
                            fontSize: 10.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 1),
                        pw.Text(
                          '${_formatStarContribution(potm)}  |  ${potm.totalPoints.toStringAsFixed(0)} pts',
                          maxLines: 1,
                          style: const pw.TextStyle(
                            color: AppPdfColors.champagne,
                            fontSize: 7.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  static pw.Widget _buildMatchInfoCard({
    required CricketMatch match,
    required TournamentEdition tournament,
    required String councilName,
  }) {
    final tossWinner = match.tossWinnerId == match.teamAId
        ? match.teamAName
        : (match.tossWinnerId == match.teamBId ? match.teamBName : '-');

    final rows = <List<String>>[
      ['Tournament', '${tournament.name} (Season ${tournament.seasonNumber})'],
      ['Council', councilName],
      ['Match Title', match.matchTitle],
      ['Match Format', match.format.label],
      ['Year', '${match.year}'],
      ['Playing', '11 Per Side'],
      ['Overs', match.oversLimit != null ? '${match.oversLimit}' : 'Unlimited'],
      ['Toss Won By', tossWinner],
      ['Decided To', match.tossDecision?.label ?? '-'],
      ['Match ID', 'sim#${match.id ?? 0}'],
    ];

    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: const pw.BoxDecoration(
        color: AppPdfColors.surface,
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
        border: pw.Border.fromBorderSide(
          pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.9),
        ),
      ),
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            'MATCH INFORMATION',
            style: pw.TextStyle(
              color: AppPdfColors.gold,
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 0.6,
            ),
          ),
          pw.SizedBox(height: 6),
          ...rows.asMap().entries.map((entry) {
            final isLast = entry.key == rows.length - 1;
            return pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 4.5),
              decoration: pw.BoxDecoration(
                border: isLast
                    ? null
                    : const pw.Border(
                        bottom: pw.BorderSide(
                          color: AppPdfColors.divider,
                          width: 0.6,
                        ),
                      ),
              ),
              child: pw.Row(
                children: [
                  pw.Text(
                    entry.value[0],
                    style: const pw.TextStyle(
                      color: AppPdfColors.textMuted,
                      fontSize: 9,
                    ),
                  ),
                  pw.SizedBox(width: 14),
                  pw.Expanded(
                    child: pw.Text(
                      entry.value[1],
                      textAlign: pw.TextAlign.right,
                      maxLines: 1,
                      style: pw.TextStyle(
                        color: AppPdfColors.textPrimary,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  static pw.Widget _buildMatchSummaryCard({
    required CricketMatch match,
    required List<InningsState> mainInnings,
    required List<InningsState> superOverInnings,
  }) {
    final Map<int, List<InningsState>> superOvers = {};
    for (final s in superOverInnings) {
      superOvers.putIfAbsent(s.superOverNumber, () => []).add(s);
    }

    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: const pw.BoxDecoration(
        color: AppPdfColors.surface,
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
        border: pw.Border.fromBorderSide(
          pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.9),
        ),
      ),
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            'MATCH SUMMARY',
            style: pw.TextStyle(
              color: AppPdfColors.gold,
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 0.6,
            ),
          ),
          pw.SizedBox(height: 8),
          ...mainInnings.asMap().entries.map((entry) {
            final inn = entry.value;
            final isLast = entry.key == mainInnings.length - 1;
            final wonToss = match.tossWinnerId == inn.battingTeamId;
            final topBat = inn.topBatters(limit: 3);
            final topBowl = inn.topBowlers(limit: 3);
            final rowCount = math.max(topBat.length, topBowl.length);

            return pw.Padding(
              padding: pw.EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  // Team Name (left) + T Badge  |  Score (flush right)
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: const pw.BoxDecoration(
                      color: AppPdfColors.surfaceElevated,
                      borderRadius: pw.BorderRadius.all(pw.Radius.circular(5)),
                    ),
                    child: pw.Row(
                      children: [
                        pw.Expanded(
                          child: pw.Row(
                            children: [
                              pw.Flexible(
                                child: pw.Text(
                                  inn.battingTeamName.toUpperCase(),
                                  maxLines: 1,
                                  style: pw.TextStyle(
                                    color: AppPdfColors.gold,
                                    fontSize: 9.5,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (wonToss) ...[
                                pw.SizedBox(width: 5),
                                pw.Container(
                                  width: 13,
                                  height: 13,
                                  decoration: pw.BoxDecoration(
                                    color: AppPdfColors.goldTint,
                                    shape: pw.BoxShape.circle,
                                    border: pw.Border.all(
                                      color: AppPdfColors.goldBorder,
                                      width: 0.8,
                                    ),
                                  ),
                                  alignment: pw.Alignment.center,
                                  child: pw.Text(
                                    'T',
                                    style: pw.TextStyle(
                                      color: AppPdfColors.gold,
                                      fontSize: 7,
                                      fontWeight: pw.FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        pw.SizedBox(width: 10),
                        pw.Text(
                          '${inn.runs}-${inn.wickets} (${inn.oversText})',
                          style: pw.TextStyle(
                            color: AppPdfColors.gold,
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 5),
                  ...List.generate(rowCount, (idx) {
                    final bat = idx < topBat.length ? topBat[idx] : null;
                    final bowl = idx < topBowl.length ? topBowl[idx] : null;
                    return pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2.8,
                      ),
                      child: pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          pw.Expanded(
                            child: bat == null
                                ? pw.SizedBox()
                                : pw.Row(
                                    children: [
                                      pw.Expanded(
                                        child: pw.Text(
                                          bat.name,
                                          maxLines: 1,
                                          style: const pw.TextStyle(
                                            color: AppPdfColors.textPrimary,
                                            fontSize: 8.8,
                                          ),
                                        ),
                                      ),
                                      pw.SizedBox(width: 6),
                                      pw.Text(
                                        '${bat.runs}${bat.isOut ? '' : '*'}(${bat.balls})',
                                        textAlign: pw.TextAlign.right,
                                        style: pw.TextStyle(
                                          color: AppPdfColors.champagne,
                                          fontSize: 8.8,
                                          fontWeight: pw.FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                          pw.Container(
                            width: 0.7,
                            height: 11,
                            margin: const pw.EdgeInsets.symmetric(
                              horizontal: 10,
                            ),
                            color: AppPdfColors.divider,
                          ),
                          pw.Expanded(
                            child: bowl == null
                                ? pw.SizedBox()
                                : pw.Row(
                                    children: [
                                      pw.Expanded(
                                        child: pw.Text(
                                          bowl.name,
                                          maxLines: 1,
                                          style: const pw.TextStyle(
                                            color: AppPdfColors.textPrimary,
                                            fontSize: 8.8,
                                          ),
                                        ),
                                      ),
                                      pw.SizedBox(width: 6),
                                      pw.Text(
                                        '${bowl.wickets}-${bowl.runsConceded}',
                                        textAlign: pw.TextAlign.right,
                                        style: pw.TextStyle(
                                          color: AppPdfColors.champagne,
                                          fontSize: 8.8,
                                          fontWeight: pw.FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            );
          }),
          if (superOvers.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              decoration: const pw.BoxDecoration(
                color: AppPdfColors.surfaceElevated,
                borderRadius: pw.BorderRadius.all(pw.Radius.circular(5)),
                border: pw.Border.fromBorderSide(
                  pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.7),
                ),
              ),
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: superOvers.entries.map((e) {
                  final text = e.value
                      .map(
                        (s) =>
                            '${s.battingTeamShort} ${s.runs}-${s.wickets} (${s.oversText})',
                      )
                      .join('   vs   ');
                  return pw.Text(
                    'Super Over${superOvers.length > 1 ? ' #${e.key}' : ''}:  $text',
                    style: pw.TextStyle(
                      color: AppPdfColors.champagne,
                      fontSize: 8.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ===========================================================================
  // SCORECARD PAGE WIDGETS (Top-level items so MultiPage paginates cleanly)
  // ===========================================================================
  static List<pw.Widget> _buildInningsScorecardWidgets(
    InningsState inn, {
    required bool isSuperOver,
  }) {
    final batted = inn.batters.where((b) => b.didBat).toList()
      ..sort((a, b) => a.battingOrder.compareTo(b.battingOrder));
    final didNotBat = inn.batters.where((b) => !b.didBat).toList();
    final bowled = inn.bowlers
        .where((b) => b.balls > 0 || b.runsConceded > 0)
        .toList();
    final fowList = inn.buildFallOfWickets();

    final title = isSuperOver
        ? '${inn.titleLabel.toUpperCase()}  |  ${inn.battingTeamName.toUpperCase()}'
        : '${inn.titleLabel.toUpperCase()} SCORECARD  |  ${inn.battingTeamName.toUpperCase()}';

    final widgets = <pw.Widget>[
      AppPdfTheme.sectionHeader(
        title,
        trailing: '${inn.runs}/${inn.wickets}  (${inn.oversText} ov)',
      ),
      pw.SizedBox(height: 8),

      // Batting Table Header
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: const pw.BoxDecoration(
          color: AppPdfColors.surfaceElevated,
          borderRadius: pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
        ),
        child: pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text(
                'BATSMAN',
                style: pw.TextStyle(
                  color: AppPdfColors.gold,
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            _numCell('R', 30, bold: true, color: AppPdfColors.gold),
            _numCell('B', 28, bold: true, color: AppPdfColors.gold),
            _numCell('4s', 24, bold: true, color: AppPdfColors.gold),
            _numCell('6s', 24, bold: true, color: AppPdfColors.gold),
            _numCell('SR', 40, bold: true, color: AppPdfColors.gold),
          ],
        ),
      ),

      // Batter Rows
      ...batted.map((b) {
        final isNotOut = !b.isOut;
        return pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: const pw.BoxDecoration(
            color: AppPdfColors.surface,
            border: pw.Border(
              bottom: pw.BorderSide(color: AppPdfColors.divider, width: 0.6),
            ),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                child: pw.Column(
                  mainAxisSize: pw.MainAxisSize.min,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      b.displayNameWithTags,
                      style: pw.TextStyle(
                        color: AppPdfColors.textPrimary,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 1),
                    pw.Text(
                      isNotOut ? 'not out' : (b.dismissalText ?? 'out'),
                      style: pw.TextStyle(
                        color: isNotOut
                            ? AppPdfColors.gold
                            : AppPdfColors.textMuted,
                        fontSize: 7.5,
                      ),
                    ),
                  ],
                ),
              ),
              _numCell('${b.runs}', 30, bold: true),
              _numCell('${b.balls}', 28),
              _numCell('${b.fours}', 24),
              _numCell('${b.sixes}', 24),
              _numCell(b.strikeRate.toStringAsFixed(1), 40),
            ],
          ),
        );
      }),

      // Extras & Total Footer Bar
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: const pw.BoxDecoration(
          color: AppPdfColors.surfaceElevated,
          borderRadius: pw.BorderRadius.vertical(bottom: pw.Radius.circular(6)),
          border: pw.Border.fromBorderSide(
            pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.7),
          ),
        ),
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Extras: ${inn.extras}  (wd ${inn.wides}, nb ${inn.noBalls})',
                  style: const pw.TextStyle(
                    color: AppPdfColors.textMuted,
                    fontSize: 8.5,
                  ),
                ),
                pw.Text(
                  'Overs: ${inn.oversText}',
                  style: const pw.TextStyle(
                    color: AppPdfColors.textMuted,
                    fontSize: 8.5,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 4),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Total: ${inn.runs}/${inn.wickets}',
                  style: pw.TextStyle(
                    color: AppPdfColors.gold,
                    fontSize: 10.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Run Rate: ${inn.crr.toStringAsFixed(2)}',
                  style: pw.TextStyle(
                    color: AppPdfColors.champagne,
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ];

    // Did Not Bat
    if (didNotBat.isNotEmpty) {
      widgets.add(pw.SizedBox(height: 7));
      widgets.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: const pw.BoxDecoration(
            color: AppPdfColors.surface,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
            border: pw.Border.fromBorderSide(
              pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.6),
            ),
          ),
          child: pw.RichText(
            text: pw.TextSpan(
              style: const pw.TextStyle(
                color: AppPdfColors.textMuted,
                fontSize: 8,
                lineSpacing: 1.8,
              ),
              children: [
                pw.TextSpan(
                  text: 'Did Not Bat:  ',
                  style: pw.TextStyle(
                    color: AppPdfColors.gold,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.TextSpan(text: didNotBat.map((b) => b.name).join(',  ')),
              ],
            ),
          ),
        ),
      );
    }

    // Fall Of Wickets (Clean aligned row-by-row list, paginates safely)
    if (fowList.isNotEmpty) {
      widgets.add(pw.SizedBox(height: 10));
      widgets.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: const pw.BoxDecoration(
            color: AppPdfColors.surfaceElevated,
            borderRadius: pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  'FALL OF WICKETS',
                  style: pw.TextStyle(
                    color: AppPdfColors.gold,
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              _numCell('SCORE', 48, bold: true, color: AppPdfColors.gold),
              _numCell('OVER', 40, bold: true, color: AppPdfColors.gold),
            ],
          ),
        ),
      );

      for (int i = 0; i < fowList.length; i++) {
        final f = fowList[i];
        final isLast = i == fowList.length - 1;
        widgets.add(
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 4.5,
            ),
            decoration: pw.BoxDecoration(
              color: AppPdfColors.surface,
              borderRadius: isLast
                  ? const pw.BorderRadius.vertical(
                      bottom: pw.Radius.circular(6),
                    )
                  : null,
              border: isLast
                  ? const pw.Border.fromBorderSide(
                      pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.7),
                    )
                  : const pw.Border(
                      bottom: pw.BorderSide(
                        color: AppPdfColors.divider,
                        width: 0.6,
                      ),
                    ),
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    f.batterName,
                    maxLines: 1,
                    style: const pw.TextStyle(
                      color: AppPdfColors.textPrimary,
                      fontSize: 8.6,
                    ),
                  ),
                ),
                _numCell(
                  '${f.score}-${f.wicketNumber}',
                  48,
                  bold: true,
                  color: AppPdfColors.gold,
                ),
                _numCell(f.overNotation, 40, color: AppPdfColors.textMuted),
              ],
            ),
          ),
        );
      }
    }

    // Bowling Table (Matches Live Scorecard: O, M, R, W, Eco, 0s, WD, NB)
    if (bowled.isNotEmpty) {
      widgets.add(pw.SizedBox(height: 10));
      widgets.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: const pw.BoxDecoration(
            color: AppPdfColors.surfaceElevated,
            borderRadius: pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  'BOWLER',
                  style: pw.TextStyle(
                    color: AppPdfColors.gold,
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              _numCell('O', 28, bold: true, color: AppPdfColors.gold),
              _numCell('M', 22, bold: true, color: AppPdfColors.gold),
              _numCell('R', 28, bold: true, color: AppPdfColors.gold),
              _numCell('W', 24, bold: true, color: AppPdfColors.gold),
              _numCell('Eco', 34, bold: true, color: AppPdfColors.gold),
              _numCell('0s', 24, bold: true, color: AppPdfColors.gold),
              _numCell('WD', 24, bold: true, color: AppPdfColors.gold),
              _numCell('NB', 24, bold: true, color: AppPdfColors.gold),
            ],
          ),
        ),
      );

      for (int i = 0; i < bowled.length; i++) {
        final bw = bowled[i];
        final isLast = i == bowled.length - 1;
        widgets.add(
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: pw.BoxDecoration(
              color: AppPdfColors.surface,
              borderRadius: isLast
                  ? const pw.BorderRadius.vertical(
                      bottom: pw.Radius.circular(6),
                    )
                  : null,
              border: isLast
                  ? const pw.Border.fromBorderSide(
                      pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.7),
                    )
                  : const pw.Border(
                      bottom: pw.BorderSide(
                        color: AppPdfColors.divider,
                        width: 0.6,
                      ),
                    ),
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    bw.name,
                    maxLines: 1,
                    style: pw.TextStyle(
                      color: AppPdfColors.textPrimary,
                      fontSize: 8.8,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                _numCell(bw.oversText, 28),
                _numCell('${bw.maidens}', 22),
                _numCell('${bw.runsConceded}', 28),
                _numCell(
                  '${bw.wickets}',
                  24,
                  bold: true,
                  color: AppPdfColors.gold,
                ),
                _numCell(bw.economy.toStringAsFixed(1), 34),
                _numCell('${bw.dotBalls}', 24),
                _numCell('${bw.wides}', 24),
                _numCell('${bw.noBalls}', 24),
              ],
            ),
          ),
        );
      }
    }

    // Partnerships Breakdown
    if (!isSuperOver && inn.partnerships.isNotEmpty) {
      widgets.add(pw.SizedBox(height: 10));
      widgets.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: const pw.BoxDecoration(
            color: AppPdfColors.surfaceElevated,
            borderRadius: pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
          ),
          child: pw.Text(
            'PARTNERSHIPS',
            style: pw.TextStyle(
              color: AppPdfColors.gold,
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
      );
      for (int i = 0; i < inn.partnerships.length; i++) {
        final p = inn.partnerships[i];
        final isLast = i == inn.partnerships.length - 1;
        widgets.add(
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 4.5,
            ),
            decoration: pw.BoxDecoration(
              color: AppPdfColors.surface,
              borderRadius: isLast
                  ? const pw.BorderRadius.vertical(
                      bottom: pw.Radius.circular(6),
                    )
                  : null,
              border: isLast
                  ? const pw.Border.fromBorderSide(
                      pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.7),
                    )
                  : const pw.Border(
                      bottom: pw.BorderSide(
                        color: AppPdfColors.divider,
                        width: 0.6,
                      ),
                    ),
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Row(
                    children: [
                      pw.Expanded(
                        child: pw.Text(
                          p.batter1Name,
                          maxLines: 1,
                          style: const pw.TextStyle(
                            color: AppPdfColors.textPrimary,
                            fontSize: 8.1,
                          ),
                        ),
                      ),
                      pw.SizedBox(width: 4),
                      pw.Text(
                        '${p.batter1Runs}(${p.batter1Balls})',
                        style: const pw.TextStyle(
                          color: AppPdfColors.champagne,
                          fontSize: 8.1,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.Container(
                  width: 64,
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '${p.totalRuns} (${p.totalBalls}b)',
                    style: pw.TextStyle(
                      color: AppPdfColors.gold,
                      fontSize: 8.4,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Expanded(
                  child: pw.Row(
                    children: [
                      pw.Text(
                        '${p.batter2Runs}(${p.batter2Balls})',
                        style: const pw.TextStyle(
                          color: AppPdfColors.champagne,
                          fontSize: 8.1,
                        ),
                      ),
                      pw.SizedBox(width: 4),
                      pw.Expanded(
                        child: pw.Text(
                          p.batter2Name,
                          maxLines: 1,
                          textAlign: pw.TextAlign.right,
                          style: const pw.TextStyle(
                            color: AppPdfColors.textPrimary,
                            fontSize: 8.1,
                          ),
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

    return widgets;
  }

  // ===========================================================================
  // OVER COMPARISON WIDGETS (Side-by-Side 1st vs 2nd Innings)
  // ===========================================================================
  static pw.Widget _buildOverComparisonHeader(
    InningsState inn1,
    InningsState? inn2,
  ) {
    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        AppPdfTheme.sectionHeader('OVER COMPARISON'),
        pw.SizedBox(height: 6),
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: const pw.BoxDecoration(
                  color: AppPdfColors.goldTint,
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(5)),
                  border: pw.Border.fromBorderSide(
                    pw.BorderSide(color: AppPdfColors.gold, width: 0.8),
                  ),
                ),
                child: pw.Text(
                  inn1.battingTeamName.toUpperCase(),
                  maxLines: 1,
                  style: pw.TextStyle(
                    color: AppPdfColors.gold,
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ),
            pw.SizedBox(width: 10),
            pw.Expanded(
              child: inn2 == null
                  ? pw.SizedBox()
                  : pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: const pw.BoxDecoration(
                        color: AppPdfColors.surfaceElevated,
                        borderRadius: pw.BorderRadius.all(
                          pw.Radius.circular(5),
                        ),
                        border: pw.Border.fromBorderSide(
                          pw.BorderSide(color: AppPdfColors.silver, width: 0.8),
                        ),
                      ),
                      child: pw.Text(
                        inn2.battingTeamName.toUpperCase(),
                        maxLines: 1,
                        style: pw.TextStyle(
                          color: AppPdfColors.silver,
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildBallDot(BallEvent b) {
    PdfColor bg = AppPdfColors.surfaceElevated;
    PdfColor fg = AppPdfColors.textPrimary;
    PdfColor border = AppPdfColors.goldBorder;

    if (b.isWicket) {
      bg = AppPdfColors.danger;
      fg = AppPdfColors.textPrimary;
      border = AppPdfColors.danger;
    } else if (b.label == '6' || b.label == '4') {
      bg = AppPdfColors.gold;
      fg = AppPdfColors.black;
      border = AppPdfColors.gold;
    } else if (!b.isLegal) {
      bg = AppPdfColors.goldTint;
      fg = AppPdfColors.champagne;
      border = AppPdfColors.champagne;
    }

    final isWideTag = b.label.length > 1;
    return pw.Container(
      width: isWideTag ? 19 : 15,
      height: 15,
      decoration: pw.BoxDecoration(
        color: bg,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(7.5)),
        border: pw.Border.all(color: border, width: 0.6),
      ),
      alignment: pw.Alignment.center,
      child: pw.Text(
        b.label,
        style: pw.TextStyle(
          color: fg,
          fontSize: isWideTag ? 5.8 : 6.8,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  static pw.Widget _buildOverCard(
    OverSummarySnapshot ov,
    PdfColor accentColor,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(7),
      decoration: const pw.BoxDecoration(
        color: AppPdfColors.surface,
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.fromBorderSide(
          pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.7),
        ),
      ),
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'OVER ${ov.overNumber}  |  ${ov.overRuns} Runs',
                style: pw.TextStyle(
                  color: accentColor,
                  fontSize: 7.8,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                '${ov.scoreAfter}-${ov.wicketsAfter}',
                style: pw.TextStyle(
                  color: AppPdfColors.champagne,
                  fontSize: 7.8,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Wrap(
            spacing: 2.5,
            runSpacing: 2.5,
            children: ov.balls.map(_buildBallDot).toList(),
          ),
          pw.SizedBox(height: 5),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: const pw.BoxDecoration(
              color: AppPdfColors.surfaceElevated,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                // Batters: Name (left), R(B) (flush right)
                pw.Expanded(
                  flex: 3,
                  child: pw.Column(
                    mainAxisSize: pw.MainAxisSize.min,
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: ov.battersAtCrease.asMap().entries.map((entry) {
                      final bt = entry.value;
                      return pw.Padding(
                        padding: pw.EdgeInsets.only(
                          top: entry.key == 0 ? 0 : 2,
                        ),
                        child: pw.Row(
                          children: [
                            pw.Expanded(
                              child: pw.Text(
                                bt.name,
                                maxLines: 1,
                                style: const pw.TextStyle(
                                  color: AppPdfColors.textPrimary,
                                  fontSize: 6.7,
                                ),
                              ),
                            ),
                            pw.SizedBox(width: 4),
                            pw.Text(
                              bt.formatted,
                              textAlign: pw.TextAlign.right,
                              style: pw.TextStyle(
                                color: AppPdfColors.champagne,
                                fontSize: 6.7,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                pw.Container(
                  width: 0.6,
                  height: ov.battersAtCrease.length > 1 ? 18 : 10,
                  margin: const pw.EdgeInsets.symmetric(horizontal: 6),
                  color: AppPdfColors.divider,
                ),
                // Bowler: Name & O-M-R-W
                pw.Expanded(
                  flex: 2,
                  child: pw.Column(
                    mainAxisSize: pw.MainAxisSize.min,
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        ov.bowlerName,
                        maxLines: 1,
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                          color: AppPdfColors.textPrimary,
                          fontSize: 6.7,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 1.5),
                      pw.Text(
                        ov.bowlerFigures,
                        style: pw.TextStyle(
                          color: accentColor,
                          fontSize: 6.7,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // SUPER STARS (TOP MATCH IMPACT) WIDGETS
  // ===========================================================================
  static pw.Widget _buildSuperStarPodiumBanner(
    MatchSuperStar potm,
    TeamPlayer? tp,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: const pw.BoxDecoration(
        color: AppPdfColors.goldTint,
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
        border: pw.Border.fromBorderSide(
          pw.BorderSide(color: AppPdfColors.gold, width: 1.2),
        ),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          AppPdfTheme.buildPlayerEmblem(
            photoPath: tp?.player.photoPath,
            jerseyNumber: tp?.player.jerseyNumber ?? 0,
            size: 40,
          ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'PLAYER OF THE MATCH',
                  style: pw.TextStyle(
                    color: AppPdfColors.gold,
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.9,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  '${potm.playerName} (${potm.teamShort})',
                  maxLines: 1,
                  style: pw.TextStyle(
                    color: AppPdfColors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 1),
                pw.Text(
                  _formatStarContribution(potm),
                  maxLines: 1,
                  style: const pw.TextStyle(
                    color: AppPdfColors.champagne,
                    fontSize: 8.5,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                potm.totalPoints.toStringAsFixed(0),
                style: pw.TextStyle(
                  color: AppPdfColors.gold,
                  fontSize: 19,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'PTS',
                style: pw.TextStyle(
                  color: AppPdfColors.textMuted,
                  fontSize: 7.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildSuperStarRow(int rank, MatchSuperStar star) {
    final accent = switch (rank) {
      1 => AppPdfColors.gold,
      2 => AppPdfColors.silver,
      3 => AppPdfColors.bronze,
      _ => AppPdfColors.goldBorder,
    };

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 6),
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: pw.BoxDecoration(
        color: AppPdfColors.surface,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(7)),
        border: pw.Border.all(
          color: rank <= 3 ? accent : AppPdfColors.goldBorder,
          width: rank <= 3 ? 0.9 : 0.6,
        ),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Container(
            width: 22,
            height: 22,
            decoration: pw.BoxDecoration(
              color: AppPdfColors.surfaceElevated,
              shape: pw.BoxShape.circle,
              border: pw.Border.all(color: accent, width: 1.0),
            ),
            alignment: pw.Alignment.center,
            child: pw.Text(
              '$rank',
              style: pw.TextStyle(
                color: rank <= 3 ? accent : AppPdfColors.textMuted,
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  children: [
                    pw.Flexible(
                      child: pw.Text(
                        star.playerName,
                        maxLines: 1,
                        style: pw.TextStyle(
                          color: AppPdfColors.textPrimary,
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 6),
                    pw.Text(
                      star.teamShort,
                      style: pw.TextStyle(
                        color: AppPdfColors.gold,
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 1),
                pw.Text(
                  _formatStarContribution(star),
                  maxLines: 1,
                  style: const pw.TextStyle(
                    color: AppPdfColors.textMuted,
                    fontSize: 7.8,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Text(
            '${star.totalPoints.toStringAsFixed(0)} pts',
            style: pw.TextStyle(
              color: rank <= 3 ? accent : AppPdfColors.textPrimary,
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // HELPERS
  // ===========================================================================
  static pw.Widget _numCell(
    String text,
    double width, {
    bool bold = false,
    PdfColor color = AppPdfColors.textPrimary,
  }) {
    return pw.SizedBox(
      width: width,
      child: pw.Text(
        text,
        textAlign: pw.TextAlign.center,
        maxLines: 1,
        style: pw.TextStyle(
          color: color,
          fontSize: 8.2,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static String _formatStarContribution(MatchSuperStar star) {
    final parts = <String>[];
    if (star.battingSummary != null) parts.add('Bat ${star.battingSummary}');
    if (star.bowlingSummary != null) parts.add('Bowl ${star.bowlingSummary}');
    if (star.fieldingSummary != null) {
      parts.add('Field ${star.fieldingSummary}');
    }
    return parts.isEmpty ? 'Participated' : parts.join('  |  ');
  }

  static String _sanitize(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    return cleaned.isEmpty ? 'TEAM' : cleaned;
  }
}
