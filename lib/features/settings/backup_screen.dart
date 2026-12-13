import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' as drift;
import 'package:share_plus/share_plus.dart';

import '../../core/data/app_database.dart';
import '../../core/providers/providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Last backup path/time for this session (the file itself lives in the
/// app documents dir until the user shares it).
final lastBackupProvider = StateProvider<String?>((ref) => null);

/// Backup & restore: local JSON file, shared via the OS share sheet.
/// "Your data never leaves this phone unless you share the file."
class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});

  Future<void> _backupNow(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final path = await ref.read(backupServiceProvider).exportJson();
    ref.read(lastBackupProvider.notifier).state = path;
    await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.backupDone)),
      );
    }
  }

  Future<void> _restore(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final result = await FilePicker.platform.pickFiles();
    if (result == null || result.files.single.path == null) return;
    final file = File(result.files.single.path!);
    try {
      await ref.read(backupServiceProvider).restoreJson(
            await file.readAsString(),
          );
      ref.read(currentBusinessProvider.notifier).state =
          await ref.read(businessRepositoryProvider).getBusiness();
      ref.read(routerRefreshProvider).refresh();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.restoreDone)),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.restoreFailed)),
        );
      }
    }
  }

  Future<void> _exportCsv(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final path = await ref.read(backupServiceProvider).exportSalesCsv();
    await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final business = ref.watch(currentBusinessProvider);
    final lastBackup = ref.watch(lastBackupProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.backupTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            l10n.backupDesc,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(l10n.lastBackup),
                  subtitle: Text(lastBackup ?? l10n.never),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: GradientButton(
                    label: l10n.backupNow,
                    icon: Icons.backup,
                    onPressed: () => _backupNow(context, ref, l10n),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: Text(l10n.restoreBtn),
                  subtitle: Text(l10n.restoreWarning),
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(l10n.restoreConfirm),
                        content: Text(l10n.restoreWarning),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.of(context).pop(false),
                            child: Text(l10n.cancel),
                          ),
                          ElevatedButton(
                            onPressed: () =>
                                Navigator.of(context).pop(true),
                            child: Text(l10n.confirm),
                          ),
                        ],
                      ),
                    );
                    if (ok == true && context.mounted) _restore(context, ref, l10n);
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.download),
                  title: Text(l10n.exportCsvBtn),
                  onTap: () => _exportCsv(context, ref),
                ),
                if (business != null) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    title: Text(l10n.weeklyReminder),
                    value: business.autoBackupReminder,
                    onChanged: (v) async {
                      await ref
                          .read(businessRepositoryProvider)
                          .updateBusiness(
                            BusinessesCompanion(
                              autoBackupReminder: drift.Value(v),
                            ),
                          );
                      ref.read(currentBusinessProvider.notifier).state =
                          await ref
                              .read(businessRepositoryProvider)
                              .getBusiness();
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.privacyNote,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
