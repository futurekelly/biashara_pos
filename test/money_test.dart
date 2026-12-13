import 'package:biashara_pos/core/utils/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money', () {
    test('formats whole TSh with thousands separators', () {
      expect(const Money(1923400).format(), 'TSH 19,234');
      expect(const Money(0).format(), 'TSH 0');
      expect(const Money(100).format(), 'TSH 1');
      expect(const Money(123456789).format(), 'TSH 1,234,568');
    });

    test('fromTsh converts to minor units', () {
      expect(Money.fromTsh(3800).minor, 380000);
    });

    test('add / subtract / multiply stay integer', () {
      expect((Money.fromTsh(3800) * 2).minor, 760000);
      expect(
        (Money.fromTsh(3800) + Money.fromTsh(12500)).format(),
        'TSH 16,300',
      );
    });

    test('percent rounds half-up to the nearest minor unit', () {
      // 5% of 16,300 TSh = 815 exactly.
      expect(Money.fromTsh(16300).percent(5), Money.fromTsh(815));
      // 5% of 101 minor = 5.05 -> 5.
      expect(const Money(101).percent(5), const Money(5));
      // 5% of 110 minor = 5.5 -> 6 (half-up).
      expect(const Money(110).percent(5), const Money(6));
    });

    test('VAT exclusive: 18% of 16,300 = 2,934', () {
      expect(Money.fromTsh(16300).vatOnExclusive(18), Money.fromTsh(2934));
    });

    test('VAT inclusive: 19,234 contains 2,934 VAT at 18%', () {
      expect(Money.fromTsh(19234).vatIncludedIn(18), Money.fromTsh(2934));
    });

    test('roundToTsh rounds to the nearest shilling', () {
      expect(const Money(264060).roundToTsh(), Money.fromTsh(2641));
      expect(const Money(278730).roundToTsh(), Money.fromTsh(2787));
      expect(const Money(278750).roundToTsh(), Money.fromTsh(2788));
    });
  });

  group('Pricing', () {
    test('5% demo discount on 16,300', () {
      final t = Pricing.totals(
        subtotal: Money.fromTsh(16300),
        discountEnabled: true,
        discountType: 'percent',
        discountValue: 5,
        taxRatePercent: 18,
        taxInclusive: false,
      );
      expect(t.discountAmount, Money.fromTsh(815));
      expect(t.taxable, Money.fromTsh(15485));
      // 18% of 15,485 = 2,787.30 -> 2,787 (rounded to the shilling).
      expect(t.taxAmount, Money.fromTsh(2787));
      expect(t.total, Money.fromTsh(18272));
    });

    test('the 8-state example: 16,300 - 1,630 (10%) = 14,670, '
        'VAT 2,641, total 17,311', () {
      final t = Pricing.totals(
        subtotal: Money.fromTsh(16300),
        discountEnabled: true,
        discountType: 'percent',
        discountValue: 10,
        taxRatePercent: 18,
        taxInclusive: false,
      );
      expect(t.discountAmount, Money.fromTsh(1630));
      expect(t.taxable, Money.fromTsh(14670));
      // 18% of 14,670 = 2,640.60 -> 2,641 (rounded to the shilling).
      expect(t.taxAmount, Money.fromTsh(2641));
      expect(t.total, Money.fromTsh(17311));
    });

    test('fixed discount is capped at the subtotal', () {
      final d = Pricing.discountFor(
        Money.fromTsh(1000),
        enabled: true,
        type: 'fixed',
        value: 200000,
      );
      expect(d, Money.fromTsh(1000));
    });

    test('disabled discount is zero', () {
      final d = Pricing.discountFor(
        Money.fromTsh(16300),
        enabled: false,
        type: 'percent',
        value: 5,
      );
      expect(d, const Money.zero());
    });

    test('change due and shortfall', () {
      expect(
        Pricing.changeDue(Money.fromTsh(20000), Money.fromTsh(17311)),
        Money.fromTsh(2689),
      );
      expect(
        Pricing.changeDue(Money.fromTsh(10000), Money.fromTsh(17311)),
        const Money.zero(),
      );
      expect(
        Pricing.shortfall(Money.fromTsh(10000), Money.fromTsh(19234)),
        Money.fromTsh(9234),
      );
    });

    test('tax-inclusive totals: 19,234 total contains VAT, nothing added', () {
      final t = Pricing.totals(
        subtotal: Money.fromTsh(19234),
        discountEnabled: false,
        discountType: 'percent',
        discountValue: 0,
        taxRatePercent: 18,
        taxInclusive: true,
      );
      expect(t.taxAmount, Money.fromTsh(2934));
      expect(t.total, Money.fromTsh(19234));
    });
  });
}
