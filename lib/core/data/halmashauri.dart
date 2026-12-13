import '../utils/receipt_format.dart';
import 'app_database.dart';
import 'receipt.dart';

/// Halmashauri (council) receipts — the STAKABADHI YA MALIPO template.
///
/// Kumb. Na. is a fixed 23-character prefix plus a 10-digit zero-padded
/// sequential suffix, 33 characters total (see [kumbNoPrefix] /
/// [formatKumbNo] in receipt_format.dart). The prefix is a council
/// reference supplied by the client; it is never shortened or reformatted.
export '../utils/receipt_format.dart' show formatKumbNo, kumbNoPrefix;

/// Business-type key for a Halmashauri (council) business. Stored on
/// [Businesses.businessType] like every other suggestion key.
const halmashauriBusinessType = 'halmashauri';

/// The receipt template a receipt renders with.
///
/// `standard` is the existing Biashara POS receipt (barcode, VAT rows,
/// "ASANTE · THANK YOU"); `halmashauri` is the STAKABADHI YA MALIPO
/// layout (Kumb. Na., payer/receiver, QR, "MWISHO WA STAKABADHI").
enum ReceiptTemplate { standard, halmashauri }

ReceiptTemplate? parseReceiptTemplate(String? value) => switch (value) {
      'halmashauri' => ReceiptTemplate.halmashauri,
      'standard' => ReceiptTemplate.standard,
      _ => null,
    };

String receiptTemplateKey(ReceiptTemplate template) => switch (template) {
      ReceiptTemplate.standard => 'standard',
      ReceiptTemplate.halmashauri => 'halmashauri',
    };

/// The template a business renders new sales with: its stored
/// `receiptTemplate` when set, otherwise derived from its business type
/// (Halmashauri type → Halmashauri template, anything else → standard).
ReceiptTemplate effectiveBusinessTemplate(Business? business) {
  if (business == null) return ReceiptTemplate.standard;
  return parseReceiptTemplate(business.receiptTemplate) ??
      (business.businessType == halmashauriBusinessType
          ? ReceiptTemplate.halmashauri
          : ReceiptTemplate.standard);
}

/// The template one recorded sale renders with — frozen on the sale row
/// at [recordSale] time, so changing the business type or template later
/// NEVER changes a historical receipt on reopen/reprint. The v3 → v4
/// migration froze 'standard' on every pre-v4 sale, and the seed sales
/// are frozen too, so a NULL template only ever occurs defensively
/// (a row written outside those paths) and falls back to the business's
/// current template.
ReceiptTemplate effectiveTemplate(Business? business, Sale? sale) {
  final frozen = sale == null ? null : parseReceiptTemplate(sale.receiptTemplate);
  return frozen ?? effectiveBusinessTemplate(business);
}

/// True when the business is a Halmashauri business (by type). VAT and
/// discount UI is hidden for these businesses — see decision 6.
bool isHalmashauriBusiness(Business? business) =>
    business?.businessType == halmashauriBusinessType;

/// The QR payload printed on a Halmashauri receipt.
///
/// Pipe-delimited, Swahili field names, built ONLY from the saved
/// [Receipt] — so a reprint carries the exact same payload as the
/// original. TOTAL is the plain integer TSh without separators.
/// `NA:` is the sale's own `Na.` reference (UUID v4), never the
/// date-based receipt number. Example:
/// `KUMB:MC1353562023000262024250000000000|TAREHE:09/05/2025|MUDA:13:05:34|NA:3F2504E0-4F89-41D3-9A0C-0305E82C3301|JUMLA:50000`
///
/// This is a local receipt reference QR. It makes NO verification claim
/// and no renderer may print "Scan to verify" or TRA/Halmashauri/
/// government language next to it.
String buildQrPayload(Receipt receipt) {
  final kumb = receipt.kumbNo ?? '';
  return 'KUMB:$kumb'
      '|TAREHE:${formatReceiptDateDmy(receipt.date)}'
      '|MUDA:${formatReceiptTimeHms(receipt.date)}'
      '|NA:${receipt.naRef ?? ''}'
      '|JUMLA:${receipt.total.tsh}';
}
