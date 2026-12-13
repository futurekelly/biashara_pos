/// Integer minor-unit money (TSh cents).
///
/// All money in Biashara POS is stored and computed as INTEGER minor units
/// (1 TSh = 100 minor units) so totals never drift by a cent. The UI shows
/// whole TSh with thousands separators and no decimals.
class Money implements Comparable<Money> {
  final int minor;

  const Money(this.minor);
  const Money.zero() : minor = 0;

  factory Money.fromTsh(int tsh) => Money(tsh * 100);
  factory Money.fromMinor(int minor) => Money(minor);

  /// Whole TSh (truncated, not rounded).
  int get tsh => minor ~/ 100;

  bool get isZero => minor == 0;
  bool get isNegative => minor < 0;
  Money get abs => Money(minor.abs());

  Money operator +(Money other) => Money(minor + other.minor);
  Money operator -(Money other) => Money(minor - other.minor);
  Money operator *(int factor) => Money(minor * factor);
  Money operator -() => Money(-minor);

  bool operator >(Money other) => minor > other.minor;
  bool operator >=(Money other) => minor >= other.minor;
  bool operator <(Money other) => minor < other.minor;
  bool operator <=(Money other) => minor <= other.minor;

  @override
  bool operator ==(Object other) => other is Money && other.minor == minor;
  @override
  int get hashCode => minor.hashCode;
  @override
  int compareTo(Money other) => minor.compareTo(other.minor);

  /// [pct]% of this amount, rounded half-up to the nearest minor unit.
  Money percent(int pct) => Money((minor * pct + 50) ~/ 100);

  /// VAT on a VAT-exclusive amount: tax = amount * rate%.
  Money vatOnExclusive(int ratePercent) => percent(ratePercent);

  /// VAT contained in a VAT-inclusive amount:
  /// tax = total - total*100/(100+rate), rounded half-up on the net.
  Money vatIncludedIn(int ratePercent) {
    final net =
        (minor * 100 + (100 + ratePercent) ~/ 2) ~/ (100 + ratePercent);
    return Money(minor - net);
  }

  /// Whole-TSh display with thousands separators, e.g. "19,234".
  /// Always rounded to the nearest shilling (half-up, same rule as
  /// [roundToTsh]); no decimals are ever shown in the UI.
  String formatPlain() {
    final rounded = roundToTsh();
    final whole = rounded.minor.abs() ~/ 100;
    final sign = rounded.minor < 0 ? '-' : '';
    return '$sign${_groupThousands(whole)}';
  }

  /// Rounds to the nearest whole TSh (nearest 100 minor units, half-up).
  /// Tax is a statutory amount: it is always rounded to the shilling, so the
  /// printed VAT and total match the approved design math exactly
  /// (14,670 × 18% = 2,640.60 → 2,641; total 17,311).
  Money roundToTsh() => Money((minor + 50) ~/ 100 * 100);

  /// Display with currency, e.g. "TSH 19,234".
  String format({String currency = 'TSH'}) => '$currency ${formatPlain()}';

  static String _groupThousands(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}

/// Immutable totals for one sale, computed from integer minor units.
class SaleTotals {
  final Money subtotal;
  final Money discountAmount;
  final Money taxable;
  final Money taxAmount;
  final Money total;

  const SaleTotals({
    required this.subtotal,
    required this.discountAmount,
    required this.taxable,
    required this.taxAmount,
    required this.total,
  });
}

/// Pricing rules: discount first (before VAT, per the approved design),
/// then VAT on the discounted amount.
class Pricing {
  /// Discount for [subtotal].
  /// Percent: [value] is the percent (e.g. 5 means 5%).
  /// Fixed: [value] is minor units. Disabled or zero -> no discount.
  /// Fixed discounts are capped at the subtotal (a total never goes negative).
  static Money discountFor(
    Money subtotal, {
    required bool enabled,
    required String type,
    required int value,
  }) {
    if (!enabled || value <= 0 || subtotal.isZero) return const Money.zero();
    if (type == 'percent') return subtotal.percent(value);
    final fixed = Money(value);
    return fixed > subtotal ? subtotal : fixed;
  }

  /// Full totals for a sale. VAT is rounded to the nearest whole TSh so the
  /// printed figures match the approved design math (see Money.roundToTsh).
  static SaleTotals totals({
    required Money subtotal,
    required bool discountEnabled,
    required String discountType,
    required int discountValue,
    required int taxRatePercent,
    required bool taxInclusive,
  }) {
    final discount = discountFor(
      subtotal,
      enabled: discountEnabled,
      type: discountType,
      value: discountValue,
    );
    final taxable = subtotal - discount;
    final tax = (taxInclusive
            ? taxable.vatIncludedIn(taxRatePercent)
            : taxable.vatOnExclusive(taxRatePercent))
        .roundToTsh();
    final total = taxInclusive ? taxable : taxable + tax;
    return SaleTotals(
      subtotal: subtotal,
      discountAmount: discount,
      taxable: taxable,
      taxAmount: tax,
      total: total,
    );
  }

  /// Change due when the customer overpays (zero when exact or short).
  static Money changeDue(Money tendered, Money total) =>
      tendered >= total ? tendered - total : const Money.zero();

  /// Shortfall when the customer underpays (zero when covered).
  static Money shortfall(Money tendered, Money total) =>
      tendered < total ? total - tendered : const Money.zero();
}
