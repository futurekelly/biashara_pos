import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/app_database.dart';
import '../data/receipt_style.dart';
import '../utils/money.dart';

/// Local backup + CSV export. Everything stays on the phone: the backup is a
/// local JSON file the user shares (or keeps) themselves. No cloud, no account.
abstract class BackupService {
  /// Writes a full JSON backup to the app documents dir, returns its path.
  Future<String> exportJson();

  /// Restores from a JSON backup string (validates the format first).
  Future<void> restoreJson(String jsonText);

  /// Writes a sales CSV to the app documents dir, returns its path.
  Future<String> exportSalesCsv();
}

class LocalBackupService implements BackupService {
  final AppDatabase db;

  /// Where backup/CSV files are written. Defaults to the app documents dir;
  /// tests pass a temp dir so no platform channel is needed.
  final Future<Directory> Function() resolveDirectory;

  LocalBackupService(this.db, {Future<Directory> Function()? resolveDirectory})
      : resolveDirectory =
            resolveDirectory ?? getApplicationDocumentsDirectory;

  static const backupFormatVersion = 1;

  @override
  Future<String> exportJson() async {
    final dir = await resolveDirectory();
    final stamp =
        DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final file = File(p.join(dir.path, 'biashara-pos-backup-$stamp.json'));
    final data = <String, dynamic>{
      'format': 'biashara-pos-backup',
      'version': backupFormatVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'business': await _rows(db.select(db.businesses)),
      'products': await _rows(db.select(db.products)),
      'customers': await _rows(db.select(db.customers)),
      'sales': await _rows(db.select(db.sales)),
      'saleItems': await _rows(db.select(db.saleItems)),
      'templates': await _rows(db.select(db.templates)),
      'auditLogs': await _rows(db.select(db.auditLogs)),
      // v2: user-created categories. Old (v1) backups have no such key —
      // restore treats a missing key as "nothing to restore".
      'categories': await _rows(db.select(db.categories)),
      // v4: the Kumb. Na. counter and the saved payment-party names.
      // Without them a restore would strip receipts of their Kumb. Na.
      // (and the counter would restart at 0 and reissue numbers).
      'counters': await _rows(db.select(db.counters)),
      'paymentParties': await _rows(db.select(db.paymentParties)),
    };
    await file.writeAsString(jsonEncode(data));
    return file.path;
  }

  Future<List<Map<String, dynamic>>> _rows(
    SimpleSelectStatement<Table, dynamic> select,
  ) async {
    final rows = await select.get();
    return rows.map((r) => (r as dynamic).toJson() as Map<String, dynamic>).toList();
  }

  @override
  Future<void> restoreJson(String jsonText) async {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != 'biashara-pos-backup' ||
        decoded['version'] != backupFormatVersion) {
      throw const FormatException('Not a Biashara POS backup file');
    }
    final data = decoded;
    await db.transaction(() async {
      await db.delete(db.saleItems).go();
      await db.delete(db.sales).go();
      await db.delete(db.templates).go();
      await db.delete(db.products).go();
      await db.delete(db.categories).go();
      await db.delete(db.customers).go();
      await db.delete(db.businesses).go();
      await db.delete(db.auditLogs).go();
      await db.delete(db.counters).go();
      await db.delete(db.paymentParties).go();
      await _restoreTable(
        data['business'] as List?,
        (row) => BusinessesCompanion.insert(
          id: Value(row['id'] as int),
          name: row['name'] as String,
          address: Value(row['address'] as String?),
          phone: Value(row['phone'] as String?),
          email: Value(row['email'] as String?),
          tin: Value(row['tin'] as String?),
          // v2 fields; absent in v1 backups → defaults.
          businessType: Value(row['businessType'] as String? ?? 'general'),
          sellerName: Value(row['sellerName'] as String?),
          showSellerOnReceipt:
              Value(row['showSellerOnReceipt'] as bool? ?? false),
          currency: Value(row['currency'] as String? ?? 'TSH'),
          country: Value(row['country'] as String? ?? 'TZ'),
          taxRatePercent: Value(row['taxRatePercent'] as int? ?? 18),
          taxInclusive: Value(row['taxInclusive'] as bool? ?? false),
          language: Value(row['language'] as String? ?? 'en'),
          themeMode: Value(row['themeMode'] as String? ?? 'system'),
          accent: Value(row['accent'] as String? ?? 'emerald'),
          reduceAnimations: Value(row['reduceAnimations'] as bool? ?? false),
          pinEnabled: Value(row['pinEnabled'] as bool? ?? false),
          pinHash: Value(row['pinHash'] as String?),
          pinSalt: Value(row['pinSalt'] as String?),
          recoveryCodeHash: Value(row['recoveryCodeHash'] as String?),
          recoverySalt: Value(row['recoverySalt'] as String?),
          securityQuestion: Value(row['securityQuestion'] as String?),
          securityAnswerHash: Value(row['securityAnswerHash'] as String?),
          biometricEnabled: Value(row['biometricEnabled'] as bool? ?? false),
          printerMode: Value(row['printerMode'] as String? ?? 'normal'),
          paperWidth: Value(row['paperWidth'] as int? ?? 80),
          autoBackupReminder:
              Value(row['autoBackupReminder'] as bool? ?? true),
          discountEnabled: Value(row['discountEnabled'] as bool? ?? true),
          discountType: Value(row['discountType'] as String? ?? 'percent'),
          discountValue: Value(row['discountValue'] as int? ?? 5),
          // v4: receipt template; absent in older backups → derive.
          receiptTemplate: Value(row['receiptTemplate'] as String?),
          // v6: receipt style. Absent in older backups → the shipped
          // default, so a restored business keeps its normal look.
          receiptStyleJson: Value(
            row['receiptStyleJson'] as String? ??
                ReceiptStyle.halmashauriDefault().encode(),
          ),
          isSample: Value(row['isSample'] as bool? ?? false),
          setupComplete: Value(row['setupComplete'] as bool? ?? false),
        ),
        db.businesses,
      );
      // Categories before products: products may reference them.
      await _restoreTable(
        data['categories'] as List?,
        (row) => CategoriesCompanion.insert(
          id: Value(row['id'] as int),
          name: row['name'] as String,
          iconKey: Value(row['iconKey'] as String? ?? 'tag'),
          kind: Value(row['kind'] as String? ?? 'both'),
        ),
        db.categories,
      );
      await _restoreTable(
        data['products'] as List?,
        (row) => ProductsCompanion.insert(
          id: Value(row['id'] as int),
          name: row['name'] as String,
          priceMinor: row['priceMinor'] as int,
          costPriceMinor: Value(row['costPriceMinor'] as int?),
          stock: Value(row['stock'] as int? ?? 0),
          lowStockThreshold: Value(row['lowStockThreshold'] as int? ?? 5),
          category: Value(row['category'] as String? ?? 'General'),
          imagePath: Value(row['imagePath'] as String?),
          barcode: Value(row['barcode'] as String?),
          // v2 fields; absent in v1 backups → product defaults.
          isService: Value(row['isService'] as bool? ?? false),
          categoryId: Value(row['categoryId'] as int?),
          duration: Value(row['duration'] as String?),
        ),
        db.products,
      );
      await _restoreTable(
        data['customers'] as List?,
        (row) => CustomersCompanion.insert(
          id: Value(row['id'] as int),
          name: row['name'] as String,
          phone: Value(row['phone'] as String?),
          isWalkIn: Value(row['isWalkIn'] as bool? ?? false),
        ),
        db.customers,
      );
      // Sales, items, templates and audit rows are restored by id order;
      // foreign keys were written from the same backup so they line up.
      await _restoreTable(
        data['sales'] as List?,
        (row) => SalesCompanion.insert(
          id: Value(row['id'] as int),
          receiptNo: row['receiptNo'] as String,
          date: _parseDate(row['date']),
          customerId: Value(row['customerId'] as int?),
          subtotalMinor: row['subtotalMinor'] as int,
          discountType: Value(row['discountType'] as String?),
          discountValue: Value(row['discountValue'] as int? ?? 0),
          discountAmountMinor: Value(row['discountAmountMinor'] as int),
          taxRatePercent: row['taxRatePercent'] as int,
          taxAmountMinor: row['taxAmountMinor'] as int,
          totalMinor: row['totalMinor'] as int,
          paymentMethod: row['paymentMethod'] as String,
          paymentReference: Value(row['paymentReference'] as String?),
          amountTenderedMinor: row['amountTenderedMinor'] as int,
          changeDueMinor: Value(row['changeDueMinor'] as int? ?? 0),
          status: Value(row['status'] as String? ?? 'paid'),
          voidReason: Value(row['voidReason'] as String?),
          fiscalStatus: Value(row['fiscalStatus'] as String? ?? 'none'),
          // v4: Kumb. Na. + payer/receiver + frozen template; absent in
          // older backups → NULL (legacy rows render as standard).
          kumbNo: Value(row['kumbNo'] as String?),
          // v5: the Na. reference; absent in older backups → NULL.
          naRef: Value(row['naRef'] as String?),
          receivedBy: Value(row['receivedBy'] as String?),
          paidBy: Value(row['paidBy'] as String?),
          receiptTemplate: Value(row['receiptTemplate'] as String?),
          // v6/v7: the frozen style. Absent in older backups → the
          // shipped default, never NULL (NULL would make the restored
          // sale follow later business-style edits).
          receiptStyleJson: Value(
            row['receiptStyleJson'] as String? ??
                ReceiptStyle.halmashauriDefault().encode(),
          ),
        ),
        db.sales,
      );
      await _restoreTable(
        data['saleItems'] as List?,
        (row) => SaleItemsCompanion.insert(
          id: Value(row['id'] as int),
          saleId: row['saleId'] as int,
          productId: Value(row['productId'] as int?),
          name: row['name'] as String,
          qty: row['qty'] as int,
          unitPriceMinor: row['unitPriceMinor'] as int,
          lineTotalMinor: row['lineTotalMinor'] as int,
          taxCode: Value(row['taxCode'] as String? ?? 'A'),
        ),
        db.saleItems,
      );
      await _restoreTable(
        data['templates'] as List?,
        (row) => TemplatesCompanion.insert(
          id: Value(row['id'] as int),
          name: row['name'] as String,
          recurrence: Value(row['recurrence'] as String? ?? 'none'),
          customerId: Value(row['customerId'] as int?),
          itemsJson: row['itemsJson'] as String,
        ),
        db.templates,
      );
      await _restoreTable(
        data['auditLogs'] as List?,
        (row) => AuditLogsCompanion.insert(
          id: Value(row['id'] as int),
          at: Value(_parseDate(row['at'])),
          action: row['action'] as String,
          detail: row['detail'] as String,
        ),
        db.auditLogs,
      );
      // v4: the Kumb. Na. counter (restoring it keeps the sequence
      // going where the backup left off) and the saved payment parties.
      // Absent in older backups → nothing to restore.
      await _restoreTable(
        data['counters'] as List?,
        (row) => CountersCompanion.insert(
          id: Value(row['id'] as int),
          nextSuffix: Value(row['nextSuffix'] as int? ?? 0),
        ),
        db.counters,
      );
      await _restoreTable(
        data['paymentParties'] as List?,
        (row) => PaymentPartiesCompanion.insert(
          id: Value(row['id'] as int),
          role: row['role'] as String,
          name: row['name'] as String,
        ),
        db.paymentParties,
      );
    });
  }

  /// Drift's `toJson` writes DateTime as epoch milliseconds (int); older
  /// backups may carry ISO strings. Accept both.
  static DateTime _parseDate(dynamic value) {
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    return DateTime.parse(value as String);
  }

  Future<void> _restoreTable<T extends Table, D>(
    List? rows,
    Insertable<D> Function(Map<String, dynamic> row) build,
    TableInfo<T, D> table,
  ) async {
    if (rows == null) return;
    for (final row in rows) {
      await db
          .into(table)
          .insert(build(row as Map<String, dynamic>),
              mode: InsertMode.insertOrReplace);
    }
  }

  @override
  Future<String> exportSalesCsv() async {
    final dir = await resolveDirectory();
    final stamp =
        DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final file = File(p.join(dir.path, 'biashara-pos-sales-$stamp.csv'));
    final sales = await (db.select(db.sales)
          ..orderBy([
            (s) => OrderingTerm(expression: s.date, mode: OrderingMode.desc),
          ]))
        .get();
    final buf = StringBuffer()
      ..writeln(
        'receipt_no,kumb_no,na_ref,date,customer_id,subtotal,vat,total,payment,status',
      );
    for (final s in sales) {
      buf.writeln(
        '${s.receiptNo},${s.kumbNo ?? ''},${s.naRef ?? ''},${s.date.toIso8601String()},${s.customerId ?? ''},'
        '${Money(s.subtotalMinor).formatPlain()},'
        '${Money(s.taxAmountMinor).formatPlain()},'
        '${Money(s.totalMinor).formatPlain()},${s.paymentMethod},${s.status}',
      );
    }
    await file.writeAsString(buf.toString());
    return file.path;
  }
}
