// 28 Dec Commit B: thermal-grid live preview.
//
// The thermal layout is built ONCE as tagged lines
// (buildHalmashauriThermalLines): the ESC/POS bytes and the on-screen
// preview both consume it. These tests pin:
//  * the golden line list == the text lines the ESC/POS stream emits
//    (80 mm and 58 mm), so preview and paper cannot diverge;
//  * separator/divider/JUMLA-words behaviour through the line list;
//  * the widget renders monospace at the exact chars-per-line width
//    (48 @ 80 mm, 32 @ 58 mm) and keeps tap-to-edit via section tags;
//  * the preview-only 80/58 toggle defaults to the business paper width
//    and never writes paperWidth or the saved style.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/halmashauri.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/receipt_style.dart';
import 'package:biashara_pos/core/services/escpos_receipt.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:biashara_pos/features/receipts/thermal_receipt_preview.dart';
import 'package:biashara_pos/l10n/app_localizations.dart';
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'database_test.dart' show openTestDb;
import 'widget_test.dart' show closeTestDb;

const _kumb = 'MC1353562023000262024250000000001';
const _na = '72C87034-2F1F-40E5-A9B8-6E0FCF4816D3';

Receipt _receipt({ReceiptStyle? style, String status = 'paid'}) => Receipt(
      saleId: 1,
      receiptNo: '20261205-0007',
      status: status,
      date: DateTime(2026, 12, 6, 22, 35, 14),
      businessName: 'Halmashauri ya Juma',
      businessAddress: null,
      businessPhone: null,
      businessEmail: null,
      tin: null,
      customerName: 'Walk-in',
      lines: const [
        ReceiptLine(
          name: 'Mahindi',
          qty: 1,
          unitPrice: Money(200000),
          lineTotal: Money(200000),
        ),
      ],
      subtotal: const Money(200000),
      discountAmount: const Money(0),
      discountLabel: null,
      taxRatePercent: 0,
      taxAmount: const Money(0),
      total: const Money(200000),
      paymentMethod: 'cash',
      paymentReference: null,
      tendered: const Money(200000),
      changeDue: const Money(0),
      currency: 'TSH',
      kumbNo: _kumb,
      naRef: _na,
      receivedBy: 'Juma Khamis',
      paidBy: 'Amina Juma',
      template: ReceiptTemplate.halmashauri,
      style: style ?? ReceiptStyle.halmashauriDefault(),
    );

/// Exact printable-text decode of an ESC/POS Halmashauri stream: command
/// bytes are skipped with their parameters (ESC @, ESC a/E/d n, GS ! n,
/// GS h n, GS k 73 data, GS ( k QR commands, GS V cut). Unlike the older
/// filter helpers this understands the 3-byte `GS ! n` size command.
List<String> _emittedTextLines(List<int> bytes) {
  final out = StringBuffer();
  var i = 0;
  while (i < bytes.length) {
    final b = bytes[i];
    if (b == 0x1B && i + 1 < bytes.length) {
      final c = bytes[i + 1];
      if (c == 0x40) {
        i += 2;
      } else {
        i += 3; // ESC a n / ESC E n / ESC d n
      }
      continue;
    }
    if (b == 0x1D && i + 1 < bytes.length) {
      final c = bytes[i + 1];
      if (c == 0x28 &&
          i + 4 < bytes.length &&
          bytes[i + 2] == 0x6B) {
        // GS ( k pL pH <len>: QR command, skip whole.
        final len = bytes[i + 3] + bytes[i + 4] * 256;
        i += 5 + len;
        continue;
      }
      if (c == 0x21 || c == 0x68) {
        i += 3; // GS ! n (size), GS h n (height)
        continue;
      }
      if (c == 0x6B) {
        final len = i + 3 < bytes.length ? bytes[i + 3] : 0;
        i += 4 + len; // GS k 73 len data
        continue;
      }
      if (c == 0x56) {
        i += 4; // GS V B 0 (cut)
        continue;
      }
      i += 2;
      continue;
    }
    if (b == 0x0A) {
      out.write('\n');
      i++;
      continue;
    }
    if (b >= 32 && b < 127) {
      out.writeCharCode(b);
    }
    i++;
  }
  final lines = out.toString().split('\n');
  if (lines.isNotEmpty && lines.last.isEmpty) lines.removeLast();
  return lines;
}

List<String> _textOf(List<ThermalLine> lines) =>
    lines.where((l) => !l.isQr).map((l) => l.text).toList();

void main() {
  group('thermal line builder (pure)', () {
    test('golden: default-style line list equals the ESC/POS emitted lines',
        () {
      final receipt = _receipt();
      for (final width in [80, 58]) {
        final built = buildHalmashauriThermalLines(
          receipt,
          paperWidthMm: width,
        );
        final emitted = _emittedTextLines(
          buildEscPosReceipt(receipt, paperWidthMm: width).build(),
        );
        expect(_textOf(built), emitted, reason: '$width mm');
      }
    });

    test('default style at 80 mm: golden lines, tags and 48-char columns', () {
      final lines =
          buildHalmashauriThermalLines(_receipt(), paperWidthMm: 80);
      // Ordered section tags, top to bottom (the QR is its own tag).
      expect(
        lines.map((l) => l.section).toList(),
        const [
          ReceiptStyleSection.businessName,
          ReceiptStyleSection.separator,
          ReceiptStyleSection.title,
          ReceiptStyleSection.reference,
          ReceiptStyleSection.reference,
          ReceiptStyleSection.date,
          ReceiptStyleSection.separator,
          ReceiptStyleSection.itemsHeader,
          ReceiptStyleSection.itemRows,
          ReceiptStyleSection.numbers,
          ReceiptStyleSection.numbers,
          ReceiptStyleSection.separator,
          ReceiptStyleSection.total,
          ReceiptStyleSection.separator,
          ReceiptStyleSection.parties,
          ReceiptStyleSection.parties,
          ReceiptStyleSection.qr,
          ReceiptStyleSection.footer,
        ],
      );
      // Golden literal lines for the default style.
      expect(_textOf(lines), [
        'HALMASHAURI YA JUMA',
        '*' * 38,
        'STAKABADHI YA MALIPO',
        'Na. $_na',
        'Kumb. Na. $_kumb',
        'Tarehe: 06/12/2026 22:35:14',
        '*' * 38,
        'Maelezo Kiasi (TZS)',
        'Mahindi',
        lines[9].text, // Number | Kiwango | Kiasi (48-char column row)
        lines[10].text, // 1 | 2,000 | 2,000
        '*' * 38,
        'JUMLA: 2,000',
        '*' * 38,
        'Mpokea Fedha: Juma Khamis',
        'Mlipaji: Amina Juma',
        '*** MWISHO WA STAKABADHI ***',
      ]);
      // The three-column rows are exactly 48 chars with right-aligned
      // Kiwango / Kiasi and a clear 3-space gap between the amount columns.
      expect(lines[9].text.length, 48);
      expect(lines[9].text.startsWith('Number'), isTrue);
      expect(lines[9].text, endsWith('Kiwango   Kiasi'));
      expect(lines[10].text.length, 48);
      expect(lines[10].text.trimLeft(), startsWith('1'));
      expect(lines[10].text, endsWith('2,000   2,000'));
      // The QR pseudo-line is flagged and never contributes text.
      expect(lines[16].isQr, isTrue);
      expect(
        lines
            .where((l) => !l.isQr)
            .every((l) => l.text.length <= 48),
        isTrue,
      );
    });

    test('58 mm: capped stars, 32-char columns and wrapped references', () {
      final lines =
          buildHalmashauriThermalLines(_receipt(), paperWidthMm: 58);
      for (final line in lines.where((l) => !l.isQr)) {
        expect(line.text.length, lessThanOrEqualTo(32),
            reason: 'line: ${line.text}');
      }
      final separators =
          lines.where((l) => l.section == ReceiptStyleSection.separator);
      expect(separators, isNotEmpty);
      expect(
        separators.every((l) => l.text == '*' * 32),
        isTrue,
        reason: 'default 38 stars are capped to the 32-column paper',
      );
      // The 36-char Na. and 33-char Kumb. Na. wrap, never truncate.
      final joined = _textOf(lines).join();
      expect(joined, contains(_na));
      expect(joined, contains(_kumb));
      expect(_textOf(lines), contains('Na.'));
      expect(_textOf(lines), contains('Kumb. Na.'));
    });

    test('Kiwango/Kiasi columns have a clear gap at 80 and 58 mm', () {
      // 80 mm (48 cols): exact header and value rows.
      final l80 = buildHalmashauriThermalLines(_receipt(), paperWidthMm: 80);
      final n80 = l80
          .where((l) => l.section == ReceiptStyleSection.numbers)
          .toList();
      expect(n80, hasLength(2));
      expect(n80[0].text, 'Number${' ' * 27}Kiwango   Kiasi');
      expect(n80[1].text, '1${' ' * 34}2,000   2,000');
      expect(n80[0].text.length, 48);
      expect(n80[1].text.length, 48);

      // 58 mm (32 cols): exact header and value rows.
      final l58 = buildHalmashauriThermalLines(_receipt(), paperWidthMm: 58);
      final n58 = l58
          .where((l) => l.section == ReceiptStyleSection.numbers)
          .toList();
      expect(n58, hasLength(2));
      expect(n58[0].text, 'Number${' ' * 11}Kiwango   Kiasi');
      expect(n58[1].text, '1${' ' * 18}2,000   2,000');
      expect(n58[0].text.length, 32);
      expect(n58[1].text.length, 32);
    });

    test('divider and separator styles flow through the line list', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        separator: const SeparatorStyle(
          char: SeparatorChar.equals,
          count: 45,
        ),
        maelezoDivider: const DividerStyleConfig(
          style: DividerStyle.dashed,
          count: 40,
        ),
      );
      final l80 = buildHalmashauriThermalLines(
        _receipt(style: style),
        paperWidthMm: 80,
      );
      expect(
        l80
            .where((l) => l.section == ReceiptStyleSection.separator)
            .every((l) => l.text == '=' * 45),
        isTrue,
      );
      final div80 =
          l80.singleWhere((l) => l.section == ReceiptStyleSection.divider);
      expect(div80.align, ReceiptAlign.center);
      expect(div80.text.length, 40);
      expect(div80.text, startsWith('- - - '));

      // 58 mm caps both to the 32-column paper width.
      final l58 = buildHalmashauriThermalLines(
        _receipt(style: style),
        paperWidthMm: 58,
      );
      expect(
        l58
            .where((l) => l.section == ReceiptStyleSection.separator)
            .every((l) => l.text == '=' * 32),
        isTrue,
      );
      expect(
        l58
            .singleWhere((l) => l.section == ReceiptStyleSection.divider)
            .text
            .length,
        32,
      );

      // Dotted and solid are distinct ('.' run vs the chosen char run).
      final dotted = buildHalmashauriThermalLines(
        _receipt(
          style: ReceiptStyle.halmashauriDefault().copyWith(
            maelezoDivider: const DividerStyleConfig(
              style: DividerStyle.dotted,
              count: 20,
            ),
          ),
        ),
        paperWidthMm: 80,
      );
      final divDot =
          dotted.singleWhere((l) => l.section == ReceiptStyleSection.divider);
      expect(divDot.text, '.' * 20);

      final solid = buildHalmashauriThermalLines(
        _receipt(
          style: ReceiptStyle.halmashauriDefault().copyWith(
            maelezoDivider: const DividerStyleConfig(
              style: DividerStyle.solid,
              count: 20,
            ),
          ),
        ),
        paperWidthMm: 80,
      );
      final divSolid =
          solid.singleWhere((l) => l.section == ReceiptStyleSection.divider);
      expect(divSolid.text, '-' * 20);
    });

    test('divider is centred on the paper at 80 and 58 mm (exact content)',
        () {
      // Default count 38, dashed ("vistari").
      final dashedStyle = ReceiptStyle.halmashauriDefault().copyWith(
        maelezoDivider: const DividerStyleConfig(style: DividerStyle.dashed),
      );
      final dashed38 =
          List.generate(38, (i) => i.isEven ? '-' : ' ').join();

      // 80 mm: 38-char rule, centred on the 48-column paper.
      final at80 = buildHalmashauriThermalLines(
        _receipt(style: dashedStyle),
        paperWidthMm: 80,
      );
      final div80 =
          at80.singleWhere((l) => l.section == ReceiptStyleSection.divider);
      expect(div80.align, ReceiptAlign.center,
          reason: 'a short rule must be centred on the 48-column paper');
      expect(div80.text, dashed38);

      // 58 mm: capped to the 32-column paper, still centred.
      final dashed32 =
          List.generate(32, (i) => i.isEven ? '-' : ' ').join();
      final at58 = buildHalmashauriThermalLines(
        _receipt(style: dashedStyle),
        paperWidthMm: 58,
      );
      final div58 =
          at58.singleWhere((l) => l.section == ReceiptStyleSection.divider);
      expect(div58.align, ReceiptAlign.center);
      expect(div58.text, dashed32);
      expect(div58.text.length, 32);
    });

    test('JUMLA carries the amount in words', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        amountInWords: true,
        wordsLanguage: WordsLanguage.swahili,
      );
      final lines = buildHalmashauriThermalLines(
        _receipt(style: style),
        paperWidthMm: 80,
      );
      final total = lines
          .where((l) => l.section == ReceiptStyleSection.total)
          .map((l) => l.text)
          .join(' ');
      expect(total, contains('JUMLA:2,000 (ELFU MBILI)'));
    });
  });

  group('ThermalReceiptPreview widget', () {
    Widget host(Widget child) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        );

    testWidgets('renders monospace at exact chars-per-line (80 and 58 mm)',
        (tester) async {
      final receipt = _receipt();
      Future<void> pumpWidth(int width) async {
        await tester.pumpWidget(host(
          SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: 320,
                child: ThermalReceiptPreview(
                  receipt: receipt,
                  paperWidthMm: width,
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
      }

      // 80 mm: 48 columns fill the 300 px inner paper width (0.6 em
      // JetBrains Mono advance): fontSize = 300 / (48 * 0.6).
      await pumpWidth(80);
      final sep80 = find.text('*' * 38);
      expect(sep80, findsNWidgets(4));
      final style80 = tester.widget<Text>(sep80.first).style!;
      expect(style80.fontFamily, 'JetBrainsMono');
      expect(style80.fontSize! * 48 * 0.6, closeTo(300, 0.01));
      expect(find.text('Kumb. Na. $_kumb'), findsOneWidget);
      final texts80 = tester.widgetList<Text>(find.descendant(
        of: find.byType(ThermalReceiptPreview),
        matching: find.byType(Text),
      ));
      expect(texts80.every((t) => (t.data ?? '').length <= 48), isTrue);

      // 58 mm: 32 columns fill the same paper width.
      await pumpWidth(58);
      final sep58 = find.text('*' * 32);
      expect(sep58, findsNWidgets(4));
      final style58 = tester.widget<Text>(sep58.first).style!;
      expect(style58.fontFamily, 'JetBrainsMono');
      expect(style58.fontSize! * 32 * 0.6, closeTo(300, 0.01));
      // References wrap at 32 columns (never truncated).
      expect(find.text('Kumb. Na.'), findsOneWidget);
      expect(find.text(_kumb.substring(0, 32)), findsOneWidget);
      expect(find.text(_kumb.substring(32)), findsOneWidget);
      final texts58 = tester.widgetList<Text>(find.descendant(
        of: find.byType(ThermalReceiptPreview),
        matching: find.byType(Text),
      ));
      expect(texts58.every((t) => (t.data ?? '').length <= 32), isTrue);
    });

    testWidgets('lines are tappable via section tags; repeated rules unique',
        (tester) async {
      final taps = <ReceiptStyleSection>[];
      await tester.pumpWidget(host(
        SingleChildScrollView(
          child: ThermalReceiptPreview(
            receipt: _receipt(),
            paperWidthMm: 80,
            preview: true,
            onSectionTap: taps.add,
          ),
        ),
      ));
      await tester.pumpAndSettle();

      // Canonical key on the first occurrence for every section.
      for (final name in [
        'businessName',
        'separator',
        'title',
        'reference',
        'date',
        'itemsHeader',
        'itemRows',
        'numbers',
        'total',
        'parties',
        'qr',
        'footer',
      ]) {
        expect(
          find.byKey(ValueKey('style-preview-region-$name')),
          findsOneWidget,
          reason: name,
        );
      }
      // The separator rule prints four times: the 2nd..4th occurrences
      // carry suffixed unique keys and still report `separator`.
      for (final n in [1, 2, 3]) {
        expect(
          find.byKey(ValueKey('style-preview-region-separator-$n')),
          findsOneWidget,
        );
      }

      Future<void> tapKey(String key) async {
        final finder = find.byKey(ValueKey(key));
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tapKey('style-preview-region-separator-1');
      await tapKey('style-preview-region-total');
      await tapKey('style-preview-region-footer');
      expect(taps, const [
        ReceiptStyleSection.separator,
        ReceiptStyleSection.total,
        ReceiptStyleSection.footer,
      ]);

      // The QR is a greyed placeholder in preview mode.
      final qrOpacity = tester.widget<Opacity>(find.descendant(
        of: find.byKey(const ValueKey('style-preview-region-qr')),
        matching: find.byType(Opacity),
      ));
      expect(qrOpacity.opacity, 0.25);
    });

    testWidgets(
        'field targets route Kumb/parties/items and Na. stays section-only',
        (tester) async {
      final targets = <String>[];
      final sections = <ReceiptStyleSection>[];
      await tester.pumpWidget(host(
        SingleChildScrollView(
          child: ThermalReceiptPreview(
            receipt: _receipt(),
            paperWidthMm: 80,
            preview: true,
            onSectionTap: sections.add,
            onTargetTap: (target, itemIndex, section) {
              targets.add('${target.name}:$itemIndex:${section.name}');
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();

      Future<void> tapKey(String key) async {
        final finder = find.byKey(ValueKey(key));
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tapKey('style-preview-region-reference-1');
      await tapKey('style-preview-region-reference');
      await tapKey('style-preview-zone-item-0-qty');
      await tapKey('style-preview-zone-item-0-rate');
      await tapKey('style-preview-zone-item-0-amount');
      await tapKey('style-preview-region-parties');
      await tapKey('style-preview-region-parties-1');
      await tapKey('style-preview-region-itemRows');
      expect(targets, const [
        'kumb:null:reference',
        'itemQty:0:numbers',
        'itemRate:0:numbers',
        'itemAmount:0:numbers',
        'receiver:null:parties',
        'payer:null:parties',
        'itemName:0:itemRows',
      ]);
      expect(sections, const [ReceiptStyleSection.reference]);
    });

    testWidgets('dashed Maelezo divider renders centred in the preview',
        (tester) async {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        maelezoDivider: const DividerStyleConfig(style: DividerStyle.dashed),
      );
      await tester.pumpWidget(host(
        SingleChildScrollView(
          child: Center(
            child: SizedBox(
              width: 320,
              child: ThermalReceiptPreview(
                receipt: _receipt(style: style),
                paperWidthMm: 80,
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final dashed = List.generate(38, (i) => i.isEven ? '-' : ' ').join();
      final rule = find.text(dashed);
      expect(rule, findsOneWidget);
      expect(tester.widget<Text>(rule).textAlign, TextAlign.center);
    });

    testWidgets(
        'slashed zero uses the font glyph on amount lines only; alignment fits the paper',
        (tester) async {
      Future<void> pumpWith(bool slashed, {double textScale = 1.0}) async {
        final style =
            ReceiptStyle.halmashauriDefault().copyWith(slashedZero: slashed);
        await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Center(
                  child: SizedBox(
                    width: 320,
                    child: ThermalReceiptPreview(
                      receipt: _receipt(style: style),
                      paperWidthMm: 80,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
      }

      // Off (default): amount lines carry no slashed-zero feature anywhere.
      await pumpWith(false);
      expect(find.byKey(const ValueKey('thermal-slash-total-0')), findsNothing);
      expect(
        find.byKey(const ValueKey('thermal-slash-numbers-1')),
        findsNothing,
      );

      // On: the JUMLA line and the Kiwango/Kiasi values row use the font's
      // OWN slashed-zero glyph (FontFeature.slashedZero) — never a painted
      // stroke — so the crossed zero looks exactly like the Risiti card.
      await pumpWith(true);
      final totalLine = find.byKey(const ValueKey('thermal-slash-total-0'));
      final numbersLine =
          find.byKey(const ValueKey('thermal-slash-numbers-1'));
      expect(totalLine, findsOneWidget);
      expect(numbersLine, findsOneWidget);
      for (final f in [totalLine, numbersLine]) {
        final text = tester.widget<Text>(f);
        expect(text.style!.fontFeatures, isNotNull);
        expect(text.style!.fontFeatures!.any((x) => x.feature == 'zero'),
            isTrue);
      }
      // Kumb. Na. / Na. / Tarehe stay plain even though they contain zeros.
      expect(
        find.byKey(const ValueKey('thermal-slash-reference-0')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('thermal-slash-reference-1')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('thermal-slash-date-0')),
        findsNothing,
      );

      // Alignment: every line is fitted inside the 300 px paper width —
      // including with a large phone font scale — so the right-hand
      // Kiwango/Kiasi columns never run off the card.
      for (final scale in [1.0, 1.5, 2.0]) {
        await pumpWith(true, textScale: scale);
        final preview = tester.getRect(find.byType(ThermalReceiptPreview));
        final texts = find.descendant(
          of: find.byType(ThermalReceiptPreview),
          matching: find.byType(Text),
        );
        for (final element in texts.evaluate()) {
          final rect = tester.getRect(find.byWidget(element.widget));
          expect(rect.left, greaterThanOrEqualTo(preview.left - 0.01),
              reason: 'textScale $scale left: ${(element.widget as Text).data}');
          expect(rect.right, lessThanOrEqualTo(preview.right + 0.01),
              reason: 'textScale $scale right: ${(element.widget as Text).data}');
        }
        final header = tester.widget<Text>(find.text(
          'Number${' ' * 27}Kiwango   Kiasi',
        ));
        expect(header.textScaler, TextScaler.noScaling);
      }

      // Back off: the slashed-zero keys disappear again.
      await pumpWith(false);
      expect(find.byKey(const ValueKey('thermal-slash-total-0')), findsNothing);
    });
  });

  group('preview-only paper width toggle', () {
    Future<AppDatabase> business(AppDatabase db, {int paperWidth = 80}) async {
      await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
        BusinessesCompanion(
          name: const Value('Halmashauri ya Juma'),
          businessType: const Value('halmashauri'),
          setupComplete: const Value(true),
          isSample: const Value(false),
          taxRatePercent: const Value(0),
          discountEnabled: const Value(false),
          paperWidth: Value(paperWidth),
        ),
      );
      return db;
    }

    Future<void> openEditor(WidgetTester tester, AppDatabase db) async {
      final b = await db.getBusiness();
      await tester.pumpWidget(buildApp(db: db, business: b));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(NavigationBar));
      GoRouter.of(context).push('/settings/receipt-style');
      await tester.pumpAndSettle();
    }

    testWidgets('defaults to the business paper width and toggles preview only',
        (tester) async {
      final db = await business(await openTestDb());
      await openEditor(tester, db);
      final before = (await db.getBusiness())!;

      // Business width 80 → 48-col grid, default 38-star rule.
      expect(find.text('*' * 38), findsNWidgets(4));

      // Toggle to 58 mm: 32-col grid, stars capped to 32 — the DB row and
      // the draft style are untouched.
      await tester.tap(find.text('58 mm'));
      await tester.pumpAndSettle();
      expect(find.text('*' * 32), findsNWidgets(4));
      expect(find.text('*' * 38), findsNothing);
      final afterToggle = (await db.getBusiness())!;
      expect(afterToggle.paperWidth, 80);
      expect(afterToggle.receiptStyleJson, before.receiptStyleJson);

      // Back to 80 mm.
      await tester.tap(find.text('80 mm'));
      await tester.pumpAndSettle();
      expect(find.text('*' * 38), findsNWidgets(4));

      // Save after toggling writes only the (unchanged) default style.
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final saved = (await db.getBusiness())!;
      expect(saved.paperWidth, 80,
          reason: 'toggling the preview must never change paperWidth');
      expect(
        ReceiptStyle.decode(saved.receiptStyleJson),
        ReceiptStyle.halmashauriDefault(),
      );
      await closeTestDb(tester, db);
    });

    testWidgets('a 58 mm business previews on the 32-column grid by default',
        (tester) async {
      final db = await business(await openTestDb(), paperWidth: 58);
      await openEditor(tester, db);
      expect(find.text('*' * 32), findsNWidgets(4));
      expect(find.text('*' * 38), findsNothing);
      await closeTestDb(tester, db);
    });
  });
}
