import 'dart:math';

/// The ONE shared receipt date/time formatter for the whole app.
///
/// The app used to copy-paste a private `_formatDate` in four files
/// (pdf_service, escpos_receipt, receipt_text, receipt_detail_screen).
/// Every receipt surface imports from here now — never add another copy.
///
/// Two shapes, both from the saved transaction timestamp:
/// - [formatReceiptDate]: `YYYY-MM-DD HH:MM` — the standard template's
///   long-standing format, kept exactly as-is.
/// - [formatReceiptDateTime]: `DD/MM/YYYY HH:MM:SS` — the Halmashauri
///   receipt (and its QR payload), which shows the full timestamp.
///
/// Kumb. Na. prefix: fixed 23-character council reference + a 10-digit
/// zero-padded sequential suffix = 33 characters total. The first
/// receipt ever issued is `MC1353562023000262024250000000000`. Never
/// shortened or reformatted.
const kumbNoPrefix = 'MC135356202300026202425';

/// Builds a full 33-character Kumb. Na. from a counter suffix.
String formatKumbNo(int suffix) =>
    '$kumbNoPrefix${suffix.toString().padLeft(10, '0')}';

/// Generates a `Na.` reference: a UUID v4, UPPERCASE hyphenated hex,
/// 36 characters (`XXXXXXXX-XXXX-4XXX-[89AB]XXX-XXXXXXXXXXXX`).
///
/// The council's own `Na.` (see the sample photo) is a one-off opaque
/// system ID with no derivable structure — no UUID shape, no visible
/// counter, no date — so the app generates its own reference in the
/// same form instead of copying the photo's literal value (which would
/// duplicate one transaction's ID). One per sale, generated inside the
/// `recordSale` transaction, stored permanently, identical on reprint.
String generateNaRef() {
  final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 10xx
  String hex(int b) => b.toRadixString(16).padLeft(2, '0').toUpperCase();
  final h = bytes.map(hex).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
      '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
String formatReceiptDate(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} '
      '${two(d.hour)}:${two(d.minute)}';
}

/// `DD/MM/YYYY HH:MM:SS`, e.g. `09/05/2025 13:05:34`.
String formatReceiptDateTime(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} '
      '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

/// Just the date half of [formatReceiptDateTime]: `DD/MM/YYYY`.
String formatReceiptDateDmy(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}

/// Just the time half of [formatReceiptDateTime]: `HH:MM:SS`.
String formatReceiptTimeHms(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}
