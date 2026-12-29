import 'package:barcode_widget/barcode_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/receipt.dart';
import '../../core/data/receipt_style.dart';
import '../../core/services/escpos_receipt.dart';
import '../../l10n/app_localizations.dart';

/// Thermal-grid live preview of a Halmashauri receipt (28 Dec Commit B).
///
/// Renders the SAME [ThermalLine] list the ESC/POS printer emits
/// ([buildHalmashauriThermalLines]), so the preview and the printed paper
/// cannot diverge: star separator lines capped to the paper width, the
/// dotted/dashed/solid Maelezo divider, the Number | Kiwango | Kiasi
/// columns, wrapping, JUMLA (+ amount in words), parties and the footer
/// are exactly the printed text. Drawn in monospace at the paper's exact
/// characters per line — 48 at 80 mm, 32 at 58 mm.
///
/// Every line is fitted inside the paper width (`FittedBox.scaleDown`,
/// `TextScaler.noScaling`) so a full-width 48-column row — including the
/// Kiwango/Kiasi columns — never runs off the right edge, whatever the
/// phone's font scale.
///
/// Crossed zero (sifuri iliyokatwa): when `style.slashedZero` is on, the
/// amount lines (Kiwango/Kiasi values row and JUMLA) use the font's own
/// slashed-zero glyph (`FontFeature.slashedZero()`, the same feature the
/// Risiti card uses) — never a painted stroke. Kumb. Na., Na., Tarehe
/// and every other line stay plain.
///
/// Each printed line is tappable and reports the [ReceiptStyleSection] it
/// belongs to. Repeated sections (the separator rule prints four times)
/// carry the canonical key `style-preview-region-<section>` on their first
/// occurrence and `style-preview-region-<section>-<n>` after that.
class ThermalReceiptPreview extends StatelessWidget {
  final Receipt receipt;

  /// The width being previewed (58 or 80). Preview only — never written
  /// back to the business paper-width setting.
  final int paperWidthMm;

  /// True for a pre-sale preview: the QR is greyed so it can never be
  /// mistaken for a real, scannable receipt.
  final bool preview;

  /// Tap handler: reports the section of the tapped line. Null on a
  /// read-only preview.
  final ValueChanged<ReceiptStyleSection>? onSectionTap;

  const ThermalReceiptPreview({
    required this.receipt,
    this.paperWidthMm = 80,
    this.preview = false,
    this.onSectionTap,
    super.key,
  });

  /// JetBrains Mono advances 0.6 em per glyph (same figure the PDF's
  /// slashed-zero geometry relies on).
  static const double _monoAdvance = 0.6;

  Alignment _alignment(ReceiptAlign a) => switch (a) {
        ReceiptAlign.left => Alignment.centerLeft,
        ReceiptAlign.center => Alignment.center,
        ReceiptAlign.right => Alignment.centerRight,
      };

  TextAlign _textAlign(ReceiptAlign a) => switch (a) {
        ReceiptAlign.left => TextAlign.left,
        ReceiptAlign.center => TextAlign.center,
        ReceiptAlign.right => TextAlign.right,
      };

  @override
  Widget build(BuildContext context) {
    final lines = buildHalmashauriThermalLines(
      receipt,
      paperWidthMm: paperWidthMm,
    );
    final cols = thermalLineWidth(paperWidthMm);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final contentWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : cols * _monoAdvance * 11;
          // Font size that makes exactly [cols] monospace characters fill
          // the paper width: 48 chars on 80 mm, 32 chars on 58 mm.
          final fontSize =
              (contentWidth / (cols * _monoAdvance)).clamp(6.0, 16.0);
          final lineHeight = fontSize * 1.35;
          final qrSize = (cols * 0.42) * _monoAdvance * fontSize;

          final seen = <ReceiptStyleSection, int>{};
          final children = <Widget>[];
          for (final line in lines) {
            final occurrence = seen[line.section] ?? 0;
            seen[line.section] = occurrence + 1;
            final key = occurrence == 0
                ? ValueKey('style-preview-region-${line.section.name}')
                : ValueKey(
                    'style-preview-region-${line.section.name}-$occurrence',
                  );

            final Widget child;
            if (line.isQr) {
              child = Padding(
                padding: EdgeInsets.symmetric(vertical: lineHeight * 0.4),
                child: Align(
                  alignment: _alignment(line.align),
                  child: Opacity(
                    opacity: preview ? 0.25 : 1.0,
                    child: BarcodeWidget(
                      barcode: Barcode.qrCode(),
                      data: receipt.qrPayload,
                      width: qrSize,
                      height: qrSize,
                      color: Colors.black,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              );
            } else {
              // Crossed zero (sifuri iliyokatwa): amount lines only — the
              // Kiwango/Kiasi values row and the JUMLA line. Kumb. Na.,
              // Na., Tarehe and every other line stay plain. Uses the
              // font's OWN slashed-zero glyph (FontFeature.slashedZero,
              // exactly like the Risiti card `_numericStyle`) — a natural
              // crossed zero, never a painted stroke.
              final isAmountLine =
                  line.section == ReceiptStyleSection.numbers ||
                      line.section == ReceiptStyleSection.total;
              final showSlashes =
                  receipt.style.slashedZero && isAmountLine && !line.isQr;
              final textStyle = TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: fontSize,
                height: 1.35,
                fontWeight: line.bold ? FontWeight.w700 : FontWeight.w400,
                color: Colors.black87,
                fontFeatures: showSlashes
                    ? const [FontFeature.slashedZero()]
                    : null,
              );
              // FittedBox(scaleDown) keeps the whole line inside the paper
              // width (the font's real advance can be a hair wider than
              // 0.6 em, which clipped the right-hand Kiasi column before)
              // and aligns short lines exactly like the printed line.
              // TextScaler.noScaling: the grid width is computed from the
              // paper columns, so the phone's accessibility font scale must
              // not stretch the line past the card (that is what pushed
              // Kiwango/Kiasi off the right edge).
              final text = Text(
                line.text,
                key: showSlashes
                    ? ValueKey(
                        'thermal-slash-${line.section.name}-$occurrence',
                      )
                    : null,
                maxLines: 1,
                softWrap: false,
                textAlign: _textAlign(line.align),
                textScaler: TextScaler.noScaling,
                style: textStyle,
              );
              child = SizedBox(
                height: lineHeight,
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: _alignment(line.align),
                  child: text,
                ),
              );
            }

            children.add(
              GestureDetector(
                key: key,
                behavior: HitTestBehavior.opaque,
                onTap: onSectionTap == null
                    ? null
                    : () => onSectionTap!(line.section),
                child: child,
              ),
            );
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
        },
      ),
    );
  }
}

/// Preview-only paper width selector: 80 mm / 58 mm.
///
/// Changes ONLY the on-screen thermal-grid preview — it never touches
/// `businesses.paperWidth` or the saved style.
class PreviewPaperWidthToggle extends StatelessWidget {
  final int paperWidthMm;
  final ValueChanged<int> onChanged;

  const PreviewPaperWidthToggle({
    required this.paperWidthMm,
    required this.onChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      label: l10n.paperWidth,
      child: SegmentedButton<int>(
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        segments: [
          ButtonSegment(value: 80, label: Text(l10n.paper80)),
          ButtonSegment(value: 58, label: Text(l10n.paper58)),
        ],
        selected: {paperWidthMm <= 58 ? 58 : 80},
        onSelectionChanged: (s) => onChanged(s.first),
      ),
    );
  }
}
