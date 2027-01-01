import 'dart:convert';

/// Per-section appearance of a receipt.
///
/// STYLE, never data: it changes how a section looks, not what it says.
/// Kumb. Na., Na., Tarehe, totals and the QR payload are produced
/// elsewhere and are never derived from a style.
enum ReceiptFont { mono, sans }

enum ReceiptAlign { left, center, right }

/// Thermal character-size steps, mapped to ESC/POS `GS !` on the printer.
enum ReceiptSize { normal, doubleHeight, doubleWidth, doubleBoth }

/// Language for the amount-in-words line. Both produce UPPERCASE words with
/// no currency name; the *label* ("JUMLA") is printed separately.
enum WordsLanguage { english, swahili }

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

/// Receipt regions in printed top-to-bottom order.
///
/// The live preview wraps each region in a tap target that maps to one
/// editor section; the style editor lists its sections in this same order
/// so the list reads like the paper receipt. Only styling lives here;
/// the data (Kumb. Na., Na., totals, QR payload) is never derived from it.
enum ReceiptStyleSection {
  header,
  businessName,
  separator,
  title,
  reference,
  date,
  voided,
  itemsHeader,
  divider,
  itemRows,
  numbers,
  total,
  parties,
  qr,
  footer,
}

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

  /// Missing or invalid fields keep [fallback] — the SHIPPED default for
  /// that section — so a corrupt style prints like the real receipt.
  factory SectionStyle.fromJson(
    Map<String, Object?> json, {
    SectionStyle fallback = const SectionStyle(),
  }) =>
      SectionStyle(
        font: _enumByName(ReceiptFont.values, json['font'], fallback.font),
        size: _enumByName(ReceiptSize.values, json['size'], fallback.size),
        bold: json['bold'] is bool ? json['bold']! as bool : fallback.bold,
        align:
            _enumByName(ReceiptAlign.values, json['align'], fallback.align),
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

  /// Characters. `0` means "fill the paper width"; a larger value is capped
  /// at the paper width at render time so the rule never wraps.
  final int count;
  final ReceiptAlign align;

  const SeparatorStyle({
    this.bold = false,
    this.char = SeparatorChar.star,
    this.count = 38,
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
        count: json['count'] is int ? json['count']! as int : 38,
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

/// The rule under the Maelezo header.
class DividerStyleConfig {
  final DividerStyle style;
  final SeparatorChar char;
  final int count;
  final bool bold;

  const DividerStyleConfig({
    this.style = DividerStyle.none,
    this.char = SeparatorChar.dash,
    this.count = 38,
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
        style:
            _enumByName(DividerStyle.values, json['style'], DividerStyle.none),
        char: SeparatorChar.parse(json['char']),
        count: json['count'] is int ? json['count']! as int : 38,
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
class ReceiptStyle {
  static const int currentVersion = 2;

  final int version;

  final SectionStyle businessName;

  /// The business-name text printed on this receipt. `null` keeps the
  /// business profile name, so existing receipts and defaults are unchanged.
  final String? businessNameText;

  /// The title text. `null` prints the shipped `STAKABADHI YA MALIPO`.
  final String? titleText;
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

  /// Optional company block (address / phone / TIN). OFF by default so the
  /// client sees no change until they enable it.
  final bool headerEnabled;
  final SectionStyle header;

  /// `numbers`: draw a slash through zero glyphs (PDF and on-screen only).
  final bool slashedZero;

  /// `total`: append the amount in words after the JUMLA figure.
  final bool amountInWords;

  /// Language for the generated words.
  final WordsLanguage wordsLanguage;

  /// ON prints `50,000 (FIFTY THOUSAND)`; OFF prints `50,000 FIFTY THOUSAND`.
  final bool wordsInBrackets;

  /// A hand-edited wording for THIS receipt (frozen on the sale). When set
  /// it replaces the generated words verbatim. Business defaults leave it
  /// null, so future amounts keep generating correctly.
  final String? wordsOverride;

  const ReceiptStyle({
    this.version = currentVersion,
    this.businessName =
        const SectionStyle(bold: true, align: ReceiptAlign.center),
    this.businessNameText,
    this.titleText,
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
    this.headerEnabled = false,
    this.header = const SectionStyle(),
    this.slashedZero = false,
    this.amountInWords = false,
    this.wordsLanguage = WordsLanguage.english,
    this.wordsInBrackets = true,
    this.wordsOverride,
  });

  /// The look the app ships with. Changing these defaults changes what an
  /// un-customised business prints, so treat them as frozen.
  factory ReceiptStyle.halmashauriDefault() => const ReceiptStyle();

  /// The printed title, honouring the editable override.
  String get resolvedTitle =>
      (titleText == null || titleText!.trim().isEmpty)
          ? 'STAKABADHI YA MALIPO'
          : titleText!.trim();

  /// The printed business name, honouring the receipt-specific override.
  String resolvedBusinessName(String fallback) =>
      (businessNameText == null || businessNameText!.trim().isEmpty)
          ? fallback
          : businessNameText!.trim();

  ReceiptStyle copyWith({
    int? version,
    SectionStyle? businessName,
    String? businessNameText,
    bool clearBusinessNameText = false,
    String? titleText,
    bool clearTitleText = false,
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
    bool? headerEnabled,
    SectionStyle? header,
    bool? slashedZero,
    bool? amountInWords,
    WordsLanguage? wordsLanguage,
    bool? wordsInBrackets,
    String? wordsOverride,
    bool clearWordsOverride = false,
  }) =>
      ReceiptStyle(
        version: version ?? this.version,
        businessName: businessName ?? this.businessName,
        businessNameText: clearBusinessNameText
            ? null
            : (businessNameText ?? this.businessNameText),
        titleText: clearTitleText ? null : (titleText ?? this.titleText),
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
        headerEnabled: headerEnabled ?? this.headerEnabled,
        header: header ?? this.header,
        slashedZero: slashedZero ?? this.slashedZero,
        amountInWords: amountInWords ?? this.amountInWords,
        wordsLanguage: wordsLanguage ?? this.wordsLanguage,
        wordsInBrackets: wordsInBrackets ?? this.wordsInBrackets,
        wordsOverride:
            clearWordsOverride ? null : (wordsOverride ?? this.wordsOverride),
      );

  Map<String, Object?> toJson() => {
        'version': version,
        'businessName': businessName.toJson(),
        'businessNameText': businessNameText,
        'titleText': titleText,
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
        'headerEnabled': headerEnabled,
        'header': header.toJson(),
        'slashedZero': slashedZero,
        'amountInWords': amountInWords,
        'wordsLanguage': wordsLanguage.name,
        'wordsInBrackets': wordsInBrackets,
        'wordsOverride': wordsOverride,
      };

  /// Missing keys, wrong types and unknown enum names fall back to the
  /// section's shipped default, so malformed JSON can never break a print.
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
      businessNameText: json['businessNameText'] is String
          ? json['businessNameText'] as String
          : null,
      titleText: json['titleText'] is String ? json['titleText'] as String : null,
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
      headerEnabled:
          json['headerEnabled'] is bool ? json['headerEnabled']! as bool : false,
      header: section('header', base.header),
      slashedZero:
          json['slashedZero'] is bool ? json['slashedZero']! as bool : false,
      amountInWords:
          json['amountInWords'] is bool ? json['amountInWords']! as bool : false,
      wordsLanguage: _enumByName(
        WordsLanguage.values,
        json['wordsLanguage'],
        WordsLanguage.english,
      ),
      wordsInBrackets: json['wordsInBrackets'] is bool
          ? json['wordsInBrackets']! as bool
          : true,
      wordsOverride:
          json['wordsOverride'] is String ? json['wordsOverride'] as String : null,
    );
  }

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
      // Corrupt JSON must never block a print.
    }
    return ReceiptStyle.halmashauriDefault();
  }

  String encode() => jsonEncode(toJson());

  @override
  bool operator ==(Object other) =>
      other is ReceiptStyle &&
      other.version == version &&
      other.businessName == businessName &&
      other.businessNameText == businessNameText &&
      other.titleText == titleText &&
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
      other.headerEnabled == headerEnabled &&
      other.header == header &&
      other.slashedZero == slashedZero &&
      other.amountInWords == amountInWords &&
      other.wordsLanguage == wordsLanguage &&
      other.wordsInBrackets == wordsInBrackets &&
      other.wordsOverride == wordsOverride;

  @override
  int get hashCode => Object.hashAll([
        version,
        businessName,
        businessNameText,
        titleText,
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
        headerEnabled,
        header,
        slashedZero,
        amountInWords,
        wordsLanguage,
        wordsInBrackets,
        wordsOverride,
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
  '', 'ONE', 'TWO', 'THREE', 'FOUR', 'FIVE', 'SIX', 'SEVEN', 'EIGHT',
  'NINE', 'TEN', 'ELEVEN', 'TWELVE', 'THIRTEEN', 'FOURTEEN', 'FIFTEEN',
  'SIXTEEN', 'SEVENTEEN', 'EIGHTEEN', 'NINETEEN',
];

const _tens = [
  '', '', 'TWENTY', 'THIRTY', 'FORTY', 'FIFTY', 'SIXTY', 'SEVENTY',
  'EIGHTY', 'NINETY',
];

/// Uppercase English words for a whole-shilling amount.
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
  n = n;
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

// ---------------------------------------------------------------------------
// Kiswahili amount in words
// ---------------------------------------------------------------------------

const _swOnes = [
  '', 'MOJA', 'MBILI', 'TATU', 'NNE', 'TANO', 'SITA', 'SABA', 'NANE',
  'TISA', 'KUMI', 'KUMI NA MOJA', 'KUMI NA MBILI', 'KUMI NA TATU',
  'KUMI NA NNE', 'KUMI NA TANO', 'KUMI NA SITA', 'KUMI NA SABA',
  'KUMI NA NANE', 'KUMI NA TISA',
];

const _swTens = [
  '', '', 'ISHIRINI', 'THELATHINI', 'AROBAINI', 'HAMSINI', 'SITINI',
  'SABINI', 'THEMANINI', 'TISAINI',
];

/// Uppercase Kiswahili words, no currency word.
///
/// Grouping follows the council sample: LAKI (100,000), ELFU (1,000),
/// MIA (100). 50,000 → ELFU HAMSINI; 668,000 → LAKI SITA NA ELFU SITINI NA
/// NANE. The generated text is editable per sale in the style editor.
String amountInWordsSwahili(int amount) {
  if (amount == 0) return 'SIFURI';
  final negative = amount < 0;
  var n = amount.abs();
  final parts = <String>[];

  final millions = n ~/ 1000000;
  n %= 1000000;
  final lakhs = n ~/ 100000;
  n %= 100000;
  final thousands = n ~/ 1000;
  n %= 1000;
  final hundreds = n ~/ 100;
  final rest = n % 100;

  if (millions > 0) parts.add('MILIONI ${_swBelowHundred(millions)}');
  if (lakhs > 0) parts.add('LAKI ${_swBelowHundred(lakhs)}');
  if (thousands > 0) parts.add('ELFU ${_swBelowHundred(thousands)}');
  if (hundreds > 0) parts.add('MIA ${_swBelowHundred(hundreds)}');
  if (rest > 0) parts.add(_swBelowHundred(rest));

  final joined = parts.join(' NA ');
  return negative ? 'HASI $joined' : joined;
}

String _swBelowHundred(int n) {
  if (n < 20) return _swOnes[n];
  final ten = _swTens[n ~/ 10];
  final unit = n % 10;
  return unit == 0 ? ten : '$ten NA ${_swOnes[unit]}';
}

/// The words for [amount] in [language].
String amountInWordsFor(int amount, WordsLanguage language) =>
    language == WordsLanguage.swahili
        ? amountInWordsSwahili(amount)
        : amountInWords(amount);
