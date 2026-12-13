import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/data/app_database.dart';
import '../../core/providers/providers.dart';
import '../../l10n/app_localizations.dart';

/// Camera barcode scanner (Code 128 and other formats).
///
/// Returns the scanned code to the caller with `context.pop(code)`.
/// The caller decides what to do with it: the sale screen looks the
/// product up in the local database (and offers to create one if unknown);
/// the product form fills the barcode field.
///
/// PHYSICAL-DEVICE NOTE: scanning needs a real device camera. The emulator
/// camera may not cooperate — the screen says so, and offers a manual
/// entry field as a fallback. Do not claim scanning works until it has
/// been tested on a real phone.
class BarcodeScannerScreen extends ConsumerStatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  ConsumerState<BarcodeScannerScreen> createState() =>
      _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends ConsumerState<BarcodeScannerScreen> {
  final _manual = TextEditingController();
  bool _handled = false;
  String? _error;

  @override
  void dispose() {
    _manual.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final code = capture.barcodes
        .map((b) => b.rawValue)
        .firstWhere((v) => v != null && v.isNotEmpty, orElse: () => null);
    if (code == null) return;
    _handled = true;
    if (mounted) context.pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.barcodeScanTitle)),
      body: Column(
        children: [
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.no_photography_outlined, size: 48),
                          const SizedBox(height: 12),
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          Text(
                            l10n.scanNeedsDevice,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  )
                : Stack(
                    children: [
                      MobileScanner(
                        onDetect: _onDetect,
                        errorBuilder: (context, error) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) {
                              setState(() => _error = error.errorCode.name);
                            }
                          });
                          return const SizedBox.shrink();
                        },
                      ),
                      // Guide frame (visual only — the whole frame scans).
                      Center(
                        child: Container(
                          width: 260,
                          height: 140,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: Colors.white,
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.pointCamera,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _manual,
                        decoration: InputDecoration(
                          labelText: l10n.barcodeHint,
                        ),
                        onSubmitted: (_) => _useManualCode(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _useManualCode,
                      child: Text(l10n.add),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.scanNeedsDevice,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _useManualCode() {
    final code = _manual.text.trim();
    if (code.isEmpty) return;
    _handled = true;
    context.pop(code);
  }
}

/// Result of looking a scanned code up in the local database.
enum ScannedProduct { found, unknown }

/// Looks [code] up and returns the matching product, or null when no
/// product carries that barcode.
Future<ProductLookup> lookupScannedCode(WidgetRef ref, String code) async {
  final product =
      await ref.read(productRepositoryProvider).getByBarcode(code);
  return ProductLookup(code: code, product: product);
}

class ProductLookup {
  const ProductLookup({required this.code, required this.product});

  final String code;
  final Product? product;
}
