// ReceiptStyle: defaults, JSON round-trip, and graceful fallback.
//
// The default style must reproduce the current printed look, so the
// default-value assertions here are load-bearing: changing them changes what
// every un-customised business prints.
import 'package:biashara_pos/core/data/receipt_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('defaults', () {
    test('default style matches the shipped look', () {
      final style = ReceiptStyle.halmashauriDefault();
      expect(style.version, ReceiptStyle.currentVersion);

      // Header: business name centred bold, title centred bold.
      expect(style.businessName.bold, isTrue);
      expect(style.businessName.align, ReceiptAlign.center);
      expect(style.title.bold, isTrue);
      expect(style.title.align, ReceiptAlign.center);

      // Reference/date/parties are plain left-aligned text today.
      expect(style.reference, const SectionStyle());
      expect(style.date, const SectionStyle());
      expect(style.parties, const SectionStyle());

      // Separator defaults to 38 characters (capped at paper width at
      // render time), with '*'.
      expect(style.separator.count, 38);
      expect(style.separator.char, SeparatorChar.star);
      expect(style.separator.bold, isFalse);

      // No divider today, no slashed zero, no words.
      expect(style.maelezoDivider.style, DividerStyle.none);
      expect(style.maelezoDivider.count, 38);
      expect(style.slashedZero, isFalse);
      expect(style.amountInWords, isFalse);
      expect(style.wordsLanguage, WordsLanguage.english);
      expect(style.wordsInBrackets, isTrue);
      expect(style.titleText, isNull);
      expect(style.businessNameText, isNull);
      expect(style.resolvedTitle, 'STAKABADHI YA MALIPO');
      expect(style.headerEnabled, isFalse);

      // JUMLA bold, footer centred bold, QR centred.
      expect(style.total.bold, isTrue);
      expect(style.footer.bold, isTrue);
      expect(style.footer.align, ReceiptAlign.center);
      expect(style.qr.align, ReceiptAlign.center);
    });

    test('defaults are equal to a fresh const instance', () {
      expect(ReceiptStyle.halmashauriDefault(), const ReceiptStyle());
    });
  });

  group('JSON', () {
    test('round-trips every field', () {
      final custom = const ReceiptStyle().copyWith(
        businessName: const SectionStyle(
          font: ReceiptFont.sans,
          size: ReceiptSize.doubleBoth,
          bold: false,
          align: ReceiptAlign.left,
        ),
        title: const SectionStyle(
          size: ReceiptSize.doubleHeight,
          align: ReceiptAlign.center,
        ),
        reference: const SectionStyle(align: ReceiptAlign.center, bold: true),
        separator: const SeparatorStyle(
          char: SeparatorChar.dash,
          count: 38,
          bold: true,
        ),
        maelezoDivider: const DividerStyleConfig(
          style: DividerStyle.dashed,
          char: SeparatorChar.dash,
          count: 41,
        ),
        numbers: const SectionStyle(font: ReceiptFont.mono),
        total: const SectionStyle(size: ReceiptSize.doubleHeight, bold: true),
        slashedZero: true,
        amountInWords: true,
      );

      final decoded = ReceiptStyle.decode(custom.encode());
      expect(decoded, custom);
      expect(decoded.separator.count, 38);
      expect(decoded.separator.char, SeparatorChar.dash);
      expect(decoded.maelezoDivider.style, DividerStyle.dashed);
      expect(decoded.maelezoDivider.count, 41);
      expect(decoded.slashedZero, isTrue);
      expect(decoded.amountInWords, isTrue);
      expect(decoded.title.size, ReceiptSize.doubleHeight);
      expect(decoded.businessName.font, ReceiptFont.sans);
    });

    test('round-trips the title, header and words fields', () {
      final custom = const ReceiptStyle().copyWith(
        businessNameText: 'JINA LA RISITI',
        titleText: 'RISITI YA HALMASHAURI',
        headerEnabled: true,
        header: const SectionStyle(align: ReceiptAlign.center),
        wordsLanguage: WordsLanguage.swahili,
        wordsInBrackets: false,
        wordsOverride: 'ELFU HAMSINI',
        amountInWords: true,
      );
      final decoded = ReceiptStyle.decode(custom.encode());
      expect(decoded.businessNameText, 'JINA LA RISITI');
      expect(
        decoded.resolvedBusinessName('Halmashauri ya Juma'),
        'JINA LA RISITI',
      );
      expect(decoded.titleText, 'RISITI YA HALMASHAURI');
      expect(decoded.resolvedTitle, 'RISITI YA HALMASHAURI');
      expect(decoded.headerEnabled, isTrue);
      expect(decoded.header.align, ReceiptAlign.center);
      expect(decoded.wordsLanguage, WordsLanguage.swahili);
      expect(decoded.wordsInBrackets, isFalse);
      expect(decoded.wordsOverride, 'ELFU HAMSINI');
    });

    test('blank or cleared business-name text falls back to the business',
        () {
      final custom =
          const ReceiptStyle().copyWith(businessNameText: 'JINA LA RISITI');
      expect(custom.resolvedBusinessName('Halmashauri ya Juma'),
          'JINA LA RISITI');
      final blank = ReceiptStyle.decode(
        const ReceiptStyle().copyWith(businessNameText: '   ').encode(),
      );
      expect(blank.resolvedBusinessName('Halmashauri ya Juma'),
          'Halmashauri ya Juma');
      final cleared = custom.copyWith(clearBusinessNameText: true);
      expect(cleared.businessNameText, isNull);
      expect(cleared.encode(), isNot(contains('JINA LA RISITI')));
    });

    test('a blank title falls back to the shipped title', () {
      final decoded = ReceiptStyle.decode(
        const ReceiptStyle().copyWith(titleText: '   ').encode(),
      );
      expect(decoded.resolvedTitle, 'STAKABADHI YA MALIPO');
    });

    test('clearing the words override restores generation', () {
      final withOverride = const ReceiptStyle()
          .copyWith(wordsOverride: 'CUSTOM WORDS', amountInWords: true);
      final cleared = withOverride.copyWith(clearWordsOverride: true);
      expect(cleared.wordsOverride, isNull);
      expect(cleared.encode(), isNot(contains('CUSTOM WORDS')));
    });

    test('unknown keys, bad types and unknown enums fall back safely', () {
      final decoded = ReceiptStyle.fromJson({
        'version': 'not-an-int',
        'businessName': {'bold': 'yes', 'align': 'diagonal'},
        'title': 'not-a-map',
        'separator': {'char': '?', 'count': 'many'},
        'maelezoDivider': {'style': 'zigzag'},
        'qr': {'font': 'comic-sans'},
        'futureSection': {'bold': true},
      });

      final base = ReceiptStyle.halmashauriDefault();
      // Bad values keep the section's SHIPPED default (businessName is
      // bold + centred), never a generic neutral. That is what keeps a
      // corrupt style printing like the real receipt.
      expect(decoded.businessName.bold, isTrue);
      expect(decoded.businessName.align, ReceiptAlign.center);
      expect(decoded.title, base.title); // bad map -> default section
      expect(decoded.separator.char, SeparatorChar.star);
      expect(decoded.separator.count, 38);
      expect(decoded.maelezoDivider.style, DividerStyle.none);
      expect(decoded.qr, base.qr); // bad font keeps the centre alignment
      expect(decoded.version, ReceiptStyle.currentVersion);
    });

    test('null, empty and corrupt sources yield the default', () {
      expect(ReceiptStyle.decode(null), ReceiptStyle.halmashauriDefault());
      expect(ReceiptStyle.decode('   '), ReceiptStyle.halmashauriDefault());
      expect(ReceiptStyle.decode('{not json'), ReceiptStyle.halmashauriDefault());
      expect(ReceiptStyle.decode('[]'), ReceiptStyle.halmashauriDefault());
    });

    test('a partial style keeps the defaults for missing sections', () {
      final decoded = ReceiptStyle.fromJson({
        'separator': {'count': 38},
      });
      expect(decoded.separator.count, 38);
      expect(decoded.separator.char, SeparatorChar.star);
      expect(decoded.title, ReceiptStyle.halmashauriDefault().title);
      expect(decoded.footer, ReceiptStyle.halmashauriDefault().footer);
    });
  });

  group('amount in words', () {
    test('English matches the sample receipt phrasing', () {
      expect(amountInWords(668000), 'SIX HUNDRED SIXTY-EIGHT THOUSAND');
      expect(amountInWords(2000), 'TWO THOUSAND');
      expect(amountInWords(1700), 'ONE THOUSAND SEVEN HUNDRED');
    });

    test('Kiswahili follows the council sample', () {
      expect(amountInWordsSwahili(0), 'SIFURI');
      expect(amountInWordsSwahili(1), 'MOJA');
      expect(amountInWordsSwahili(50000), 'ELFU HAMSINI');
      expect(amountInWordsSwahili(668000),
          'LAKI SITA NA ELFU SITINI NA NANE');
      expect(amountInWordsSwahili(1000000), 'MILIONI MOJA');
      expect(amountInWordsSwahili(2000), 'ELFU MBILI');
      expect(amountInWordsSwahili(1700), 'ELFU MOJA NA MIA SABA');
    });

    test('language selector picks the right generator', () {
      expect(amountInWordsFor(50000, WordsLanguage.english), 'FIFTY THOUSAND');
      expect(amountInWordsFor(50000, WordsLanguage.swahili), 'ELFU HAMSINI');
    });

    test('covers the awkward ranges', () {
      expect(amountInWords(0), 'ZERO');
      expect(amountInWords(1), 'ONE');
      expect(amountInWords(13), 'THIRTEEN');
      expect(amountInWords(21), 'TWENTY-ONE');
      expect(amountInWords(100), 'ONE HUNDRED');
      expect(amountInWords(101), 'ONE HUNDRED ONE');
      expect(amountInWords(1000), 'ONE THOUSAND');
      expect(amountInWords(1000000), 'ONE MILLION');
      expect(amountInWords(1234567),
          'ONE MILLION TWO HUNDRED THIRTY-FOUR THOUSAND '
          'FIVE HUNDRED SIXTY-SEVEN');
    });

    test('negative values are prefixed, never silently positive', () {
      expect(amountInWords(-2000), 'MINUS TWO THOUSAND');
    });
  });

  test('copyWith does not mutate the original', () {
    final base = ReceiptStyle.halmashauriDefault();
    final changed = base.copyWith(slashedZero: true);
    expect(base.slashedZero, isFalse);
    expect(changed.slashedZero, isTrue);
    expect(changed, isNot(base));
  });
}
