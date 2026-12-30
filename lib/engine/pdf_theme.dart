import 'dart:io';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Score Sim Black & Gold PDF palette (solid colors for consistent viewer rendering).
class AppPdfColors {
  static const PdfColor background = PdfColor.fromInt(0xFF1E2127);
  static const PdfColor surface = PdfColor.fromInt(0xFF141414);
  static const PdfColor surfaceElevated = PdfColor.fromInt(0xFF1F1F1F);

  static const PdfColor gold = PdfColor.fromInt(0xFFD4AF37);
  static const PdfColor champagne = PdfColor.fromInt(0xFFF3E5AB);
  static const PdfColor goldBorder = PdfColor.fromInt(0xFF524621);
  static const PdfColor goldTint = PdfColor.fromInt(0xFF2D2716);
  static const PdfColor divider = PdfColor.fromInt(0xFF332D1B);

  static const PdfColor silver = PdfColor.fromInt(0xFFC0C0C0);
  static const PdfColor bronze = PdfColor.fromInt(0xFFCD7F32);

  static const PdfColor textPrimary = PdfColor.fromInt(0xFFFFFFFF);
  static const PdfColor textMuted = PdfColor.fromInt(0xFFA1A1AA);
  static const PdfColor danger = PdfColor.fromInt(0xFFFF5252);
  static const PdfColor dangerBorder = PdfColor.fromInt(0xFF7A2D2D);
  static const PdfColor black = PdfColor.fromInt(0xFF000000);
}

class AppPdfTheme {
  static pw.PageTheme buildPageTheme({
    pw.EdgeInsets margin = const pw.EdgeInsets.fromLTRB(24, 24, 24, 22),
  }) {
    return pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: margin,
      // Later in v1.1.x/v1.2 (#13 fonts update), attach bundled .ttf ThemeData here.
      buildBackground: (_) => pw.FullPage(
        ignoreMargins: true,
        child: pw.Container(color: AppPdfColors.background),
      ),
    );
  }

  /// Safely loads JPEG or PNG images from disk; returns null for missing/WebP/invalid files.
  static pw.MemoryImage? loadImage(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    try {
      final file = File(path);
      if (!file.existsSync()) return null;
      final Uint8List bytes = file.readAsBytesSync();
      if (bytes.length < 8) return null;

      final isJpeg = bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF;
      final isPng =
          bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4E &&
          bytes[3] == 0x47;
      if (!isJpeg && !isPng) return null;

      return pw.MemoryImage(bytes);
    } catch (_) {
      return null;
    }
  }

  /// Team circle emblem — border shown only when no image is picked (matches #2 rule).
  static pw.Widget buildTeamEmblem({
    required String? logoPath,
    required String shortName,
    double size = 40,
  }) {
    final img = loadImage(logoPath);
    if (img != null) {
      return pw.ClipOval(
        child: pw.Container(
          width: size,
          height: size,
          color: AppPdfColors.surfaceElevated,
          child: pw.Image(img, width: size, height: size, fit: pw.BoxFit.cover),
        ),
      );
    }
    final fallback = shortName.trim().isNotEmpty
        ? shortName.trim().toUpperCase()
        : 'TM';
    return pw.Container(
      width: size,
      height: size,
      decoration: pw.BoxDecoration(
        color: AppPdfColors.surfaceElevated,
        shape: pw.BoxShape.circle,
        border: pw.Border.all(color: AppPdfColors.gold, width: 1.4),
      ),
      alignment: pw.Alignment.center,
      child: pw.Text(
        fallback.length > 4 ? fallback.substring(0, 4) : fallback,
        style: pw.TextStyle(
          color: AppPdfColors.gold,
          fontSize: size * 0.27,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  /// Player circular avatar — border shown only on fallback jersey badge.
  static pw.Widget buildPlayerEmblem({
    required String? photoPath,
    required int jerseyNumber,
    double size = 40,
  }) {
    final img = loadImage(photoPath);
    if (img != null) {
      return pw.ClipOval(
        child: pw.Container(
          width: size,
          height: size,
          color: AppPdfColors.surfaceElevated,
          child: pw.Image(img, width: size, height: size, fit: pw.BoxFit.cover),
        ),
      );
    }
    return pw.Container(
      width: size,
      height: size,
      decoration: pw.BoxDecoration(
        color: AppPdfColors.surfaceElevated,
        shape: pw.BoxShape.circle,
        border: pw.Border.all(color: AppPdfColors.gold, width: 1.4),
      ),
      alignment: pw.Alignment.center,
      child: pw.Text(
        '#$jerseyNumber',
        style: pw.TextStyle(
          color: AppPdfColors.gold,
          fontSize: size * 0.26,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  /// Standard subtle footer on every exported page.
  static pw.Widget buildFooter(
    pw.Context context, {
    required String leftLabel,
  }) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: AppPdfColors.divider, width: 0.7),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            leftLabel,
            style: const pw.TextStyle(
              color: AppPdfColors.textMuted,
              fontSize: 7.5,
            ),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: pw.TextStyle(
              color: AppPdfColors.gold,
              fontSize: 7.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget sectionHeader(String title, {String? trailing}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const pw.BoxDecoration(
        color: AppPdfColors.surfaceElevated,
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.fromBorderSide(
          pw.BorderSide(color: AppPdfColors.goldBorder, width: 0.8),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              color: AppPdfColors.gold,
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 0.4,
            ),
          ),
          if (trailing != null && trailing.isNotEmpty)
            pw.Text(
              trailing,
              style: pw.TextStyle(
                color: AppPdfColors.champagne,
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
        ],
      ),
    );
  }
}
