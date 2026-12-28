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
              child = SizedBox(
                height: lineHeight,
                child: Text(
                  line.text,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  textAlign: _textAlign(line.align),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: fontSize,
                    height: 1.35,
                    fontWeight: line.bold ? FontWeight.w700 : FontWeight.w400,
                    color: Colors.black87,
                  ),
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
