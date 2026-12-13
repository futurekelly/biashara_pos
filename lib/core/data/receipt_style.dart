import 'dart:convert';

/// Per-section appearance of a receipt.
///
/// This is STYLE, never data: it changes how a section looks, not what it
/// says. Kumb. Na., Na., Tarehe, totals and the QR payload are produced
/// elsewhere and are never derived from a style.
///
/// Every field is explicit with a default, so a missing or unknown JSON key
/// falls back to the current (v1) look instead of throwing. That keeps old
/// backups and hand-edited files safe.
enum ReceiptFont { mono, sans }

enum ReceiptAlign { left, center, right }

/// Thermal character-size steps, mapped to ESC/POS `GS !` on the printer.
enum ReceiptSize { normal, doubleHeight, doubleWidth, doubleBoth }

enum SeparatorChar {
  star('*'),
  dash('-'),
  equals('='),
  dot('.');

  const SeparatorChar(this.char);
  final String char;

  static SeparatorChar parse(Object? value) => switch (value) {
        '*' => SeparatorChar.star,
        '-' => SeparatorChar.dash,
        '=' => SeparatorChar.equals,
        '.' => SeparatorChar.dot,
        _ => SeparatorChar.star,
      };
}

enum DividerStyle { none, dotted, dashed, solid }

/// One section's style.
class SectionStyle {
  final ReceiptFont font;
  final ReceiptSize size;
  final bool bold;
  final ReceiptAlign align;

  const SectionStyle({
    this.font = ReceiptFont.mono,
    this.size = ReceiptSize.normal,
    this.bold = false,
    this.align = ReceiptAlign.left,
  });

  SectionStyle copyWith({
    ReceiptFont? font,
    ReceiptSize? size,
    bool? bold,
    ReceiptAlign? align,
  }) =>
      SectionStyle(
        font: font ?? this.font,
        size: size ?? this.size,
        bold: bold ?? this.bold,
        align: align ?? this.align,
      );

  Map<String, Object?> toJson() => {
        'font': font.name,
        'size': size.name,
        'bold': bold,
        'align': align.name,
      };

  /// Parses one section. A missing or invalid field falls back to
  /// [fallback] — the SHIPPED default for that section, not a generic
  /// neutral. That keeps a partially-written style (or a corrupted field)
  /// looking like the default receipt instead of silently losing, say, the
  /// QR's centre alignment.
  factory SectionStyle.fromJson(
    Map<String, Object?> json, {
    SectionStyle fallback = const SectionStyle(),
  }) =>
      SectionStyle(
        font: _enumByName(
          ReceiptFont.values,
          json['font'],
          fallback.font,
        ),
        size: _enumByName(
          ReceiptSize.values,
          json['size'],
          fallback.size,
        ),
        bold: json['bold'] is bool ? json['bold']! as bool : fallback.bold,
        align: _enumByName(
          ReceiptAlign.values,
          json['align'],
          fallback.align,
        ),
      );

  @override
  bool operator ==(Object other) =>
      other is SectionStyle &&
      other.font == font &&
      other.size == size &&
      other.bold == bold &&
      other.align == align;

  @override
  int get hashCode => Object.hash(font, size, bold, align);
}

/// The separator rule (the line of `*` characters).
class SeparatorStyle {
  final bool bold;
  final SeparatorChar char;

  /// Number of characters. `0` means "fill the paper width".
  final int count;

  final ReceiptAlign align;

  const SeparatorStyle({
    this.bold = false,
    this.char = SeparatorChar.star,
    this.count = 0,
    this.align = ReceiptAlign.center,
  });

  SeparatorStyle copyWith({
    bool? bold,
    SeparatorChar? char,
    int? count,
    ReceiptAlign? align,
  }) =>
      SeparatorStyle(
        bold: bold ?? this.bold,
        char: char ?? this.char,
        count: count ?? this.count,
        align: align ?? this.align,
      );

  Map<String, Object?> toJson() => {
        'bold': bold,
        'char': char.char,
        'count': count,
        'align': align.name,
      };

  factory SeparatorStyle.fromJson(Map<String, Object?> json) => SeparatorStyle(
        bold: json['bold'] is bool ? json['bold']! as bool : false,
        char: SeparatorChar.parse(json['char']),
        count: json['count'] is int ? json['count']! as int : 0,
        align: _enumByName(
          ReceiptAlign.values,
          json['align'],
          ReceiptAlign.center,
        ),
      );

  @override
  bool operator ==(Object other) =>
      other is SeparatorStyle &&
      other.bold == bold &&
      other.char == char &&
      other.count == count &&
      other.align == align;

  @override
  int get hashCode => Object.hash(bold, char, count, align);
}

/// The rule that sits under the Maelezo header.
class DividerStyleConfig {
  final DividerStyle style;
  final SeparatorChar char;

  /// `0` means "fill the paper width".
  final int count;
  final bool bold;

  const DividerStyleConfig({
    this.style = DividerStyle.none,
    this.char = SeparatorChar.dash,
    this.count = 0,
    this.bold = false,
  });

  DividerStyleConfig copyWith({
    DividerStyle? style,
    SeparatorChar? char,
    int? count,
    bool? bold,
  }) =>
      DividerStyleConfig(
        style: style ?? this.style,
        char: char ?? this.char,
        count: count ?? this.count,
        bold: bold ?? this.bold,
      );

  Map<String, Object?> toJson() => {
        'style': style.name,
        'char': char.char,
        'count': count,
        'bold': bold,
      };

  factory DividerStyleConfig.fromJson(Map<String, Object?> json) =>
      DividerStyleConfig(
        style: _enumByName(DividerStyle.values, json['style'], DividerStyle.none),
        char: SeparatorChar.parse(json['char']),
        count: json['count'] is int ? json['count']! as int : 0,
        bold: json['bold'] is bool ? json['bold']! as bool : false,
      );

  @override
  bool operator ==(Object other) =>
      other is DividerStyleConfig &&
      other.style == style &&
      other.char == char &&
      other.count == count &&
      other.bold == bold;

  @override
  int get hashCode => Object.hash(style, char, count, bold);
}

/// The full Halmashauri receipt style.
///
/// `version` is stored from day one so a future change can migrate a saved
/// style instead of guessing.
class ReceiptStyle {
  static const int currentVersion = 1;

  final int version;

  final SectionStyle businessName;
  final SectionStyle title;
  final SectionStyle reference;
  final SectionStyle date;
  final SectionStyle voided;
  final SeparatorStyle separator;
  final SectionStyle itemsHeader;
  final DividerStyleConfig maelezoDivider;
  final SectionStyle itemRows;
  final SectionStyle numbers;
  final SectionStyle total;
  final SectionStyle parties;
  final SectionStyle qr;
  final SectionStyle footer;

  /// `numbers`: draw a slash through zero glyphs (PDF and on-screen only).
  final bool slashedZero;

  /// `total`: append the amount in words after the JUMLA figure.
  final bool amountInWords;

  const ReceiptStyle({
    this.version = currentVersion,
    this.businessName = const SectionStyle(bold: true, align: ReceiptAlign.center),
    this.title = const SectionStyle(bold: true, align: ReceiptAlign.center),
    this.reference = const SectionStyle(),
    this.date = const SectionStyle(),
    this.voided = const SectionStyle(bold: true, align: ReceiptAlign.center),
    this.separator = const SeparatorStyle(),
    this.itemsHeader = const SectionStyle(),
    this.maelezoDivider = const DividerStyleConfig(),
    this.itemRows = const SectionStyle(),
    this.numbers = const SectionStyle(),
    this.total = const SectionStyle(bold: true),
    this.parties = const SectionStyle(),
    this.qr = const SectionStyle(align: ReceiptAlign.center),
    this.footer = const SectionStyle(bold: true, align: ReceiptAlign.center),
    this.slashedZero = false,
    this.amountInWords = false,
  });

  /// The look the app has shipped since v1 — the default for every existing
  /// business, and what a Reset restores. Changing these defaults changes
  /// what every un-customised business prints, so treat them as frozen.
  factory ReceiptStyle.halmashauriDefault() => const ReceiptStyle();

  ReceiptStyle copyWith({
    int? version,
    SectionStyle? businessName,
    SectionStyle? title,
    SectionStyle? reference,
    SectionStyle? date,
    SectionStyle? voided,
    SeparatorStyle? separator,
    SectionStyle? itemsHeader,
    DividerStyleConfig? maelezoDivider,
    SectionStyle? itemRows,
    SectionStyle? numbers,
    SectionStyle? total,
    SectionStyle? parties,
    SectionStyle? qr,
    SectionStyle? footer,
    bool? slashedZero,
    bool? amountInWords,
  }) =>
      ReceiptStyle(
        version: version ?? this.version,
        businessName: businessName ?? this.businessName,
        title: title ?? this.title,
        reference: reference ?? this.reference,
        date: date ?? this.date,
        voided: voided ?? this.voided,
        separator: separator ?? this.separator,
        itemsHeader: itemsHeader ?? this.itemsHeader,
        maelezoDivider: maelezoDivider ?? this.maelezoDivider,
        itemRows: itemRows ?? this.itemRows,
        numbers: numbers ?? this.numbers,
        total: total ?? this.total,
        parties: parties ?? this.parties,
        qr: qr ?? this.qr,
        footer: footer ?? this.footer,
        slashedZero: slashedZero ?? this.slashedZero,
        amountInWords: amountInWords ?? this.amountInWords,
      );

  Map<String, Object?> toJson() => {
        'version': version,
        'businessName': businessName.toJson(),
        'title': title.toJson(),
        'reference': reference.toJson(),
        'date': date.toJson(),
        'voided': voided.toJson(),
        'separator': separator.toJson(),
        'itemsHeader': itemsHeader.toJson(),
        'maelezoDivider': maelezoDivider.toJson(),
        'itemRows': itemRows.toJson(),
        'numbers': numbers.toJson(),
        'total': total.toJson(),
        'parties': parties.toJson(),
        'qr': qr.toJson(),
        'footer': footer.toJson(),
        'slashedZero': slashedZero,
        'amountInWords': amountInWords,
      };

  /// Missing keys, wrong types and unknown enum names all fall back to the
  /// default section, so a malformed style can never break printing.
  factory ReceiptStyle.fromJson(Map<String, Object?> json) {
    final base = ReceiptStyle.halmashauriDefault();
    SectionStyle section(String key, SectionStyle fallback) {
      final value = json[key];
      return value is Map
          ? SectionStyle.fromJson(
              Map<String, Object?>.from(value),
              fallback: fallback,
            )
          : fallback;
    }

    final separator = json['separator'];
    final divider = json['maelezoDivider'];
    return base.copyWith(
      version: json['version'] is int ? json['version']! as int : currentVersion,
      businessName: section('businessName', base.businessName),
      title: section('title', base.title),
      reference: section('reference', base.reference),
      date: section('date', base.date),
      voided: section('voided', base.voided),
      separator: separator is Map
          ? SeparatorStyle.fromJson(Map<String, Object?>.from(separator))
          : base.separator,
      itemsHeader: section('itemsHeader', base.itemsHeader),
      maelezoDivider: divider is Map
          ? DividerStyleConfig.fromJson(Map<String, Object?>.from(divider))
          : base.maelezoDivider,
      itemRows: section('itemRows', base.itemRows),
      numbers: section('numbers', base.numbers),
      total: section('total', base.total),
      parties: section('parties', base.parties),
      qr: section('qr', base.qr),
      footer: section('footer', base.footer),
      slashedZero:
          json['slashedZero'] is bool ? json['slashedZero']! as bool : false,
      amountInWords:
          json['amountInWords'] is bool ? json['amountInWords']! as bool : false,
    );
  }

  /// Decodes a stored JSON string; anything unreadable yields the default.
  static ReceiptStyle decode(String? source) {
    if (source == null || source.trim().isEmpty) {
      return ReceiptStyle.halmashauriDefault();
    }
    try {
      final decoded = jsonDecode(source);
      if (decoded is Map) {
        return ReceiptStyle.fromJson(Map<String, Object?>.from(decoded));
      }
    } catch (_) {
      // A corrupt style must never block a print; fall back to the default.
    }
    return ReceiptStyle.halmashauriDefault();
  }

  String encode() => jsonEncode(toJson());

  @override
  bool operator ==(Object other) =>
      other is ReceiptStyle &&
      other.version == version &&
      other.businessName == businessName &&
      other.title == title &&
      other.reference == reference &&
      other.date == date &&
      other.voided == voided &&
      other.separator == separator &&
      other.itemsHeader == itemsHeader &&
      other.maelezoDivider == maelezoDivider &&
      other.itemRows == itemRows &&
      other.numbers == numbers &&
      other.total == total &&
      other.parties == parties &&
      other.qr == qr &&
      other.footer == footer &&
      other.slashedZero == slashedZero &&
      other.amountInWords == amountInWords;

  @override
  int get hashCode => Object.hashAll([
        version,
        businessName,
        title,
        reference,
        date,
        voided,
        separator,
        itemsHeader,
        maelezoDivider,
        itemRows,
        numbers,
        total,
        parties,
        qr,
        footer,
        slashedZero,
        amountInWords,
      ]);
}

T _enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  if (name is String) {
    for (final value in values) {
      if (value.name == name) return value;
    }
  }
  return fallback;
}

// ---------------------------------------------------------------------------
// Amount in words
// ---------------------------------------------------------------------------

const _ones = [
  '',
  'ONE',
  'TWO',
  'THREE',
  'FOUR',
  'FIVE',
  'SIX',
  'SEVEN',
  'EIGHT',
  'NINE',
  'TEN',
  'ELEVEN',
  'TWELVE',
  'THIRTEEN',
  'FOURTEEN',
  'FIFTEEN',
  'SIXTEEN',
  'SEVENTEEN',
  'EIGHTEEN',
  'NINETEEN',
];

const _tens = [
  '',
  '',
  'TWENTY',
  'THIRTY',
  'FORTY',
  'FIFTY',
  'SIXTY',
  'SEVENTY',
  'EIGHTY',
  'NINETY',
];

/// Renders a whole-shilling amount in uppercase English words, e.g.
/// `668000` → `SIX HUNDRED SIXTY-EIGHT THOUSAND`.
///
/// Deliberately plain and self-contained — no locale dependency, and the
/// printed receipt uses only the words, not a sentence. Negative amounts
/// (never printed) return `MINUS ...`.
String amountInWords(int amount) {
  if (amount == 0) return 'ZERO';
  final negative = amount < 0;
  var n = amount.abs();
  final groups = <String>[];

  void add(int value, String scale) {
    if (value == 0) return;
    final words = _belowThousand(value);
    groups.add(scale.isEmpty ? words : '$words $scale');
  }

  add(n ~/ 1000000000 % 1000, 'BILLION');
  add(n ~/ 1000000 % 1000, 'MILLION');
  add(n ~/ 1000 % 1000, 'THOUSAND');
  add(n % 1000, '');
  n = n; // values above a billion are not expected on a receipt

  final joined = groups.join(' ');
  return negative ? 'MINUS $joined' : joined;
}

String _belowThousand(int n) {
  final parts = <String>[];
  final hundreds = n ~/ 100;
  final rest = n % 100;
  if (hundreds > 0) parts.add('${_ones[hundreds]} HUNDRED');
  if (rest > 0) {
    if (rest < 20) {
      parts.add(_ones[rest]);
    } else {
      final ten = _tens[rest ~/ 10];
      final unit = rest % 10;
      parts.add(unit == 0 ? ten : '$ten-${_ones[unit]}');
    }
  }
  return parts.join(' ');
}
