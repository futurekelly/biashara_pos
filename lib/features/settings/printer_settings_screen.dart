import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' as drift;

import '../../core/data/app_database.dart';
import '../../core/providers/providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Printer settings: Normal (active) / Fiscal EFD (greyed, "Phase 2" tag),
/// paper size 58/80mm, Bluetooth discovery + connect, Test print, fallback
/// note.
///
/// Day 3: discovery, connect/disconnect and test print are real
/// (Bluetooth Classic SPP on Android, via `pos_universal_printer`).
/// On iOS discovery always finds nothing — iOS has no non-MFi Bluetooth
/// SPP — and the screen says so instead of pretending.
///
/// Fix B: the fiscal mode row used to be an unconstrained Row
/// (label + "Phase 2" chip) that overflowed a 360px phone by ~56px
/// (worse in Swahili). The label is now Flexible and wraps to two lines;
/// every other Row on this screen is Flexible/Expanded for the same
/// reason. Text is never shrunk to hide an overflow.
class PrinterSettingsScreen extends ConsumerWidget {
  const PrinterSettingsScreen({super.key});

  Future<void> _save(WidgetRef ref, BusinessesCompanion data) async {
    await ref.read(businessRepositoryProvider).updateBusiness(data);
    ref.read(currentBusinessProvider.notifier).state =
        await ref.read(businessRepositoryProvider).getBusiness();
  }

  void _fiscalDialog(BuildContext context, AppLocalizations l10n) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.printerModeFiscal),
        content: Text(l10n.fiscalPhase2),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.ok),
          ),
        ],
      ),
    );
  }

  String _errorText(AppLocalizations l10n, String code) => switch (code) {
        'noPrintersFound' => l10n.noPrintersFound,
        'bluetoothPermissionDenied' => l10n.bluetoothPermissionDenied,
        'printerConnectFailed' => l10n.printerConnectFailed,
        'printerDisconnected' => l10n.printerDisconnected,
        'printFailedDetail' => l10n.printFailedDetail,
        _ => code,
      };

  Future<void> _testPrint(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final ok = await ref.read(printerProvider.notifier).testPrint();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? l10n.testPrintSent : l10n.testPrintFailed),
      ),
    );
  }

  /// Prints digits and sample amounts in the printer's font A, then font B,
  /// so the owner can see on paper whether this printer slashes zero.
  Future<void> _fontTest(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final ok = await ref.read(printerProvider.notifier).fontTestPrint();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? l10n.fontTestSent : l10n.fontTestFailed),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final business = ref.watch(currentBusinessProvider);
    final printer = ref.watch(printerProvider);
    if (business == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.printerTitle)),
        body: const LoadingState(),
      );
    }
    final fiscal = business.printerMode == 'fiscal';
    final connected = printer.status == PrinterStatus.connected &&
        printer.selected != null;
    final scanning = printer.status == PrinterStatus.scanning;
    final connecting = printer.status == PrinterStatus.connecting;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.printerTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l10n.printerModeDesc,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          Card(
            child: RadioGroup<bool>(
              groupValue: fiscal,
              onChanged: (v) {
                if (v == false) {
                  _save(
                    ref,
                    const BusinessesCompanion(
                      printerMode: drift.Value('normal'),
                    ),
                  );
                } else if (v == true) {
                  _fiscalDialog(context, l10n);
                }
              },
              child: Column(
                children: [
                  RadioListTile<bool>(
                    title: Text(l10n.printerModeNormal),
                    value: false,
                  ),
                  RadioListTile<bool>(
                    // Fix B: the label is Flexible and wraps — the old
                    // unconstrained Row (label + chip) overflowed by
                    // ~56px on a 360px phone, worse in Swahili.
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            l10n.printerModeFiscal,
                            maxLines: 2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            l10n.phase2Badge,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    value: true,
                  ),
                ],
              ),
            ),
          ),
          SectionTitle(l10n.paperWidth),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: Text(l10n.paper58),
                      selected: business.paperWidth == 58,
                      onSelected: (_) => _save(
                        ref,
                        const BusinessesCompanion(paperWidth: drift.Value(58)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: Text(l10n.paper80),
                      selected: business.paperWidth == 80,
                      onSelected: (_) => _save(
                        ref,
                        const BusinessesCompanion(paperWidth: drift.Value(80)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SectionTitle(l10n.printerTitle),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.bluetooth,
                        color: connected
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                      const SizedBox(width: 12),
                      // Flexible: a long printer name wraps instead of
                      // pushing the status chip off the screen.
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              connected
                                  ? printer.selected!.name
                                  : l10n.notConnected,
                              style: Theme.of(context).textTheme.titleMedium,
                              maxLines: 2,
                            ),
                            if (connected)
                              Text(
                                printer.selected!.address,
                                style: Theme.of(context).textTheme.bodySmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              )
                            else
                              Text(
                                l10n.noPrinters,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (connected)
                        TextButton(
                          onPressed: () => ref
                              .read(printerProvider.notifier)
                              .disconnect(),
                          child: Text(l10n.disconnect),
                        ),
                    ],
                  ),
                  if (printer.errorCode != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .error
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _errorText(l10n, printer.errorCode!),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                  if (scanning) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                    const SizedBox(height: 8),
                    Text(
                      l10n.scanningPrinters,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: scanning || connecting
                        ? null
                        : () =>
                            ref.read(printerProvider.notifier).scan(),
                    icon: const Icon(Icons.bluetooth_searching),
                    label: Text(l10n.scanPrinters),
                  ),
                  if (printer.devices.isNotEmpty && !connected) ...[
                    const SizedBox(height: 8),
                    ...printer.devices.map(
                      (d) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.print),
                        // The name wraps; the Connect button keeps its
                        // size — a long name can never push it off-screen.
                        title: Text(d.name, maxLines: 2),
                        subtitle: Text(
                          d.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: connecting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : TextButton(
                                onPressed: () => ref
                                    .read(printerProvider.notifier)
                                    .connect(d),
                                child: Text(l10n.connectPrinter),
                              ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: connected && !scanning
                        ? () => _testPrint(context, ref, l10n)
                        : null,
                    icon: const Icon(Icons.print),
                    label: Text(l10n.testPrint),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: connected && !scanning
                        ? () => _fontTest(context, ref, l10n)
                        : null,
                    icon: const Icon(Icons.text_fields),
                    label: Text(l10n.fontTestPrint),
                  ),
                  if (!connected) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.noPrinterSelected,
                      style: Theme.of(context).textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.printerFallback,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (Platform.isIOS) ...[
            const SizedBox(height: 8),
            Text(
              l10n.iosBluetoothNote,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
