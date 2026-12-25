import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' as drift;
import 'package:go_router/go_router.dart';

import '../../core/app_version.dart';
import '../../core/data/app_database.dart';
import '../../core/data/business_types.dart';
import '../../core/data/halmashauri.dart';
import '../../core/providers/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/dialog_forms.dart';
import '../../l10n/app_localizations.dart';
import 'receipt_style_screen.dart' show ReceiptStyleEditResult;

/// Settings: profile card, Business, Discount, Language, Appearance,
/// Security, Printer, Data & backup, Fiscalization, About.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _canBiometric = false;

  /// Demo-row counts, for the "Remove demo data" tile. Refreshed on open
  /// and after every demo-data action; the tile is hidden when there is
  /// nothing demo to remove.
  Future<DemoDataCounts>? _demoCountsFuture;

  @override
  void initState() {
    super.initState();
    ref.read(biometricServiceProvider).canCheck.then((v) {
      if (mounted) setState(() => _canBiometric = v);
    });
    _refreshDemoCounts();
  }

  void _refreshDemoCounts() {
    _demoCountsFuture = ref.read(databaseProvider).demoDataCounts();
  }

  Future<void> _save(BusinessesCompanion data) async {
    await ref.read(businessRepositoryProvider).updateBusiness(data);
    ref.read(currentBusinessProvider.notifier).state =
        await ref.read(businessRepositoryProvider).getBusiness();
  }

  Future<void> _editBusiness(Business business, AppLocalizations l10n) async {
    // The dialog owns its controllers (created in its State, disposed when
    // the dialog subtree unmounts). The caller here never disposes anything
    // — disposing right after showDialog returns is what crashed the app
    // (see dialog_forms.dart).
    final result = await showDialog<BusinessEditResult>(
      context: context,
      builder: (context) => BusinessEditDialog(
        name: business.name,
        address: business.address ?? '',
        phone: business.phone ?? '',
        email: business.email ?? '',
        tin: business.tin ?? '',
        sellerName: business.sellerName ?? '',
        businessType: business.businessType,
      ),
    );
    if (result == null || !context.mounted) return;
    await _save(
      BusinessesCompanion(
        name: drift.Value(result.name),
        address: drift.Value(
          result.address.isEmpty ? null : result.address,
        ),
        phone: drift.Value(result.phone.isEmpty ? null : result.phone),
        email: drift.Value(result.email.isEmpty ? null : result.email),
        tin: drift.Value(result.tin.isEmpty ? null : result.tin),
        sellerName: drift.Value(
          result.sellerName.isEmpty ? null : result.sellerName,
        ),
        businessType: drift.Value(result.businessType),
      ),
    );
    // An existing business switching its type TO Halmashauri (an explicit
    // user action) also flips its VAT/discount flags to 0/off — a
    // Halmashauri business never charges VAT or offers discounts.
    if (result.businessType == BusinessTypes.halmashauriKey &&
        business.businessType != BusinessTypes.halmashauriKey) {
      await _save(
        const BusinessesCompanion(
          taxRatePercent: drift.Value(0),
          discountEnabled: drift.Value(false),
          discountValue: drift.Value(0),
        ),
      );
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.businessSaved)),
      );
    }
  }

  Future<void> _editDiscount(Business business, AppLocalizations l10n) async {
    final result = await showDialog<DiscountResult>(
      context: context,
      builder: (context) => DiscountDialog(
        enabled: business.discountEnabled,
        type: business.discountType,
        value: business.discountValue,
        showEnabledSwitch: false,
      ),
    );
    if (result == null) return;
    await _save(
      BusinessesCompanion(
        discountType: drift.Value(result.type),
        discountValue: drift.Value(result.value),
      ),
    );
  }

  Future<void> _editTaxRate(Business business, AppLocalizations l10n) async {
    final rate = await showDialog<int>(
      context: context,
      builder: (context) => TaxRateDialog(rate: business.taxRatePercent),
    );
    if (rate == null) return;
    await _save(
      BusinessesCompanion(taxRatePercent: drift.Value(rate)),
    );
  }

  Future<void> _pickTemplate(Business business, AppLocalizations l10n) async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.receiptTemplateLabel),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop('standard'),
            child: Text(l10n.receiptTemplateStandard),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop('halmashauri'),
            child: Text(l10n.receiptTemplateHalmashauri),
          ),
        ],
      ),
    );
    if (chosen != null) {
      // Historical receipts keep the template they were issued with —
      // this only changes what NEW sales render as.
      await _save(
        BusinessesCompanion(receiptTemplate: drift.Value(chosen)),
      );
    }
  }

  Future<void> _loadDemoData(AppLocalizations l10n) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.loadDemoData),
        content: Text(l10n.demoDataConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final loaded =
        await ref.read(databaseProvider).loadDemoData();
    if (!mounted) return;
    setState(_refreshDemoCounts);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          loaded ? l10n.demoDataLoaded : l10n.demoDataNotEmpty,
        ),
      ),
    );
  }

  /// Deletes ONLY the demo/sample rows (products, customers, sales,
  /// templates flagged `isDemo=true`). Real records are never touched —
  /// see [AppDatabase.removeDemoData]. The dialog shows exactly what will
  /// be deleted and tells the user to back up first; the action is only
  /// offered at all when demo rows exist.
  Future<void> _removeDemoData(
    AppLocalizations l10n,
    DemoDataCounts counts,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.removeDemoData),
        content: Text(
          l10n.removeDemoDataConfirm(
            counts.products,
            counts.customers,
            counts.sales,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final removed = await ref.read(databaseProvider).removeDemoData();
    if (!mounted) return;
    setState(_refreshDemoCounts);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          l10n.demoDataRemoved(
            removed.products,
            removed.customers,
            removed.sales,
          ),
        ),
      ),
    );
  }

  Future<void> _togglePin(Business business, bool enable) async {
    final l10n = AppLocalizations.of(context)!;
    if (enable) {
      if (!business.pinEnabled) {
        context.push('/pin/create');
      }
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.pinDisableTitle),
        content: Text(l10n.pinDisableBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _save(
        const BusinessesCompanion(
          pinEnabled: drift.Value(false),
          pinHash: drift.Value(null),
          pinSalt: drift.Value(null),
          biometricEnabled: drift.Value(false),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final business = ref.watch(currentBusinessProvider);
    final theme = ref.watch(themeProvider);
    final locale = ref.watch(localeProvider);
    // Halmashauri businesses never show VAT/discount UI anywhere in
    // Settings: their tax rate is 0 and discounts are off by definition.
    final isHal = isHalmashauriBusiness(business);
    if (business == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.settingsTitle)),
        body: const LoadingState(),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Profile card.
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.12),
                child: Text(
                  business.name.isEmpty
                      ? '?'
                      : business.name[0].toUpperCase(),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              title: Text(business.name),
              subtitle: Text(
                [
                  if (business.address != null) business.address!,
                  if (business.tin != null) 'TIN: ${business.tin}',
                ].join(' · '),
              ),
              trailing: business.isSample
                  ? Chip(
                      label: Text(l10n.sampleDataNote),
                      backgroundColor:
                          AppColors.amber.withValues(alpha: 0.2),
                      labelStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.amber,
                      ),
                    )
                  : const Icon(Icons.edit),
              onTap: () => _editBusiness(business, l10n),
            ),
          ),
          SectionTitle(l10n.businessSection),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(
                    l10n.businessType,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // Constrained + ellipsis: the Swahili type label
                  // ("Duka la vyakula") plus the title overflowed the
                  // tile — ListTile asserts when the trailing widget
                  // consumes the whole tile width.
                  trailing: _TrailingText(
                    BusinessTypes.labelFor(business.businessType, l10n),
                  ),
                  onTap: () => _editBusiness(business, l10n),
                ),
                ListTile(
                  title: Text(l10n.currencyLabel),
                  trailing: Text(
                    business.currency,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  onTap: () async {
                    final chosen = await showDialog<String>(
                      context: context,
                      builder: (context) => SimpleDialog(
                        title: Text(l10n.currencyLabel),
                        children: ['TSH', 'KSh', 'USD']
                            .map(
                              (c) => SimpleDialogOption(
                                onPressed: () =>
                                    Navigator.of(context).pop(c),
                                child: Text(c),
                              ),
                            )
                            .toList(),
                      ),
                    );
                    if (chosen != null) {
                      await _save(
                        BusinessesCompanion(currency: drift.Value(chosen)),
                      );
                    }
                  },
                ),
                ListTile(
                  title: Text(l10n.receiptTemplateLabel),
                  subtitle: Text(l10n.receiptTemplateHint),
                  trailing: _TrailingText(
                    effectiveBusinessTemplate(business) ==
                            ReceiptTemplate.halmashauri
                        ? l10n.receiptTemplateHalmashauri
                        : l10n.receiptTemplateStandard,
                  ),
                  onTap: () => _pickTemplate(business, l10n),
                ),
                ListTile(
                  title: Text(l10n.receiptStyleTitle),
                  subtitle: Text(l10n.receiptStyleSubtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final result = await context
                        .push<ReceiptStyleEditResult>('/settings/receipt-style');
                    if (result == null || !context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n.styleSaved),
                        action: SnackBarAction(
                          label: l10n.styleUndo,
                          onPressed: () async {
                            await ref
                                .read(businessRepositoryProvider)
                                .updateBusiness(
                                  BusinessesCompanion(
                                    receiptStyleJson: drift.Value(
                                      result.previous.encode(),
                                    ),
                                  ),
                                );
                            ref.read(currentBusinessProvider.notifier).state =
                                await ref
                                    .read(businessRepositoryProvider)
                                    .getBusiness();
                          },
                        ),
                      ),
                    );
                  },
                ),
                if (!isHal)
                  ListTile(
                    title: Text(l10n.taxRate),
                    trailing: Text(
                      '${business.taxRatePercent}%',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    onTap: () => _editTaxRate(business, l10n),
                  ),
                if (!isHal)
                  SwitchListTile(
                    title: Text(l10n.taxInclusive),
                    value: business.taxInclusive,
                    onChanged: (v) => _save(
                      BusinessesCompanion(taxInclusive: drift.Value(v)),
                    ),
                  ),
                if (!isHal)
                  SwitchListTile(
                    title: Text(l10n.showSellerOnReceipt),
                    subtitle: Text(l10n.showSellerOnReceiptHint),
                    value: business.showSellerOnReceipt,
                    onChanged: (v) => _save(
                      BusinessesCompanion(showSellerOnReceipt: drift.Value(v)),
                    ),
                  ),
              ],
            ),
          ),
          // No Discount section for Halmashauri businesses: discounts are
          // off by definition and the setting must not be offered.
          if (!isHal) ...[
            SectionTitle(l10n.discountSection),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: Text(l10n.discountEnabled),
                    value: business.discountEnabled,
                    onChanged: (v) => _save(
                      BusinessesCompanion(discountEnabled: drift.Value(v)),
                    ),
                  ),
                  ListTile(
                    title: Text(l10n.discountTypeLabel),
                    trailing: Text(
                      business.discountType == 'percent'
                          ? l10n.discountPercentValue(business.discountValue)
                          : Money(business.discountValue).format(),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    onTap: () => _editDiscount(business, l10n),
                  ),
                ],
              ),
            ),
          ],
          SectionTitle(l10n.languageSection),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('English'),
                      selected: locale.languageCode == 'en',
                      onSelected: (_) => ref
                          .read(localeProvider.notifier)
                          .setLocale(const Locale('en')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Kiswahili'),
                      selected: locale.languageCode == 'sw',
                      onSelected: (_) => ref
                          .read(localeProvider.notifier)
                          .setLocale(const Locale('sw')),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SectionTitle(l10n.appearanceSection),
          Card(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Text(l10n.themeLight),
                          selected: theme.mode == ThemeMode.light,
                          onSelected: (_) => ref
                              .read(themeProvider.notifier)
                              .setMode(ThemeMode.light),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: Text(l10n.themeDark),
                          selected: theme.mode == ThemeMode.dark,
                          onSelected: (_) => ref
                              .read(themeProvider.notifier)
                              .setMode(ThemeMode.dark),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: Text(l10n.themeSystem),
                          selected: theme.mode == ThemeMode.system,
                          onSelected: (_) => ref
                              .read(themeProvider.notifier)
                              .setMode(ThemeMode.system),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Row(
                    children: [
                      // Flexible + ellipsis: the Swahili label ("Rangi ya
                      // msingi") plus five 32px dots overflowed a 360px
                      // phone by ~89px with the fallback font. The label
                      // yields; the dots (the control) never shrink.
                      Flexible(
                        child: Text(
                          l10n.accent,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Spacer(),
                      ...AccentPalette.values.map(
                        (a) => Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: InkWell(
                            onTap: () => ref
                                .read(themeProvider.notifier)
                                .setAccent(a),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: a.primary,
                                shape: BoxShape.circle,
                                border: theme.accent == a
                                    ? Border.all(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                        width: 2,
                                      )
                                    : null,
                              ),
                              child: theme.accent == a
                                  ? const Icon(
                                      Icons.check,
                                      color: Colors.white,
                                      size: 18,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SwitchListTile(
                  title: Text(l10n.reduceAnimations),
                  value: theme.reduceAnimations,
                  onChanged: (v) => ref
                      .read(themeProvider.notifier)
                      .setReduceAnimations(v),
                ),
              ],
            ),
          ),
          SectionTitle(l10n.securitySection),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(l10n.pinLock),
                  subtitle: Text(l10n.pinLockHint),
                  value: business.pinEnabled,
                  onChanged: (v) => _togglePin(business, v),
                ),
                if (_canBiometric)
                  SwitchListTile(
                    title: Text(l10n.biometric),
                    value: business.biometricEnabled,
                    onChanged: business.pinEnabled
                        ? (v) => _save(
                              BusinessesCompanion(biometricEnabled: drift.Value(v)),
                            )
                        : null,
                  ),
                if (!_canBiometric)
                  ListTile(
                    title: Text(l10n.biometric),
                    subtitle: Text(l10n.biometricNotAvailable),
                  ),
                if (business.pinEnabled)
                  ListTile(
                    title: Text(l10n.recoveryCodeLabel),
                    trailing: Text(
                      business.recoveryCodeHash != null ? '✓' : '—',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    onTap: () => context.push('/pin/recovery-setup'),
                  ),
              ],
            ),
          ),
          SectionTitle(l10n.printerSection),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(
                    l10n.printerMode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // Same trailing-width fix as the business-type tile:
                  // "Kichapishi cha kawaida" is long in Swahili.
                  trailing: _TrailingText(
                    business.printerMode == 'fiscal'
                        ? l10n.printerModeFiscal
                        : l10n.printerModeNormal,
                  ),
                  onTap: () => context.push('/settings/printer'),
                ),
                ListTile(
                  title: Text(l10n.paperWidth),
                  trailing: Text(
                    '${business.paperWidth} mm',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  onTap: () => context.push('/settings/printer'),
                ),
              ],
            ),
          ),
          SectionTitle(l10n.dataSection),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(l10n.backupTitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/settings/backup'),
                ),
                // Halmashauri hides the Reports tab, so reports/CSV stay
                // reachable from here. Standard keeps its own Reports tab.
                if (isHal)
                  ListTile(
                    title: Text(l10n.settingsReports),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/reports'),
                  ),
                if (!isHal) ...[
                  ListTile(
                    title: Text(l10n.loadDemoData),
                    subtitle: Text(l10n.loadDemoDataHint),
                    trailing: const Icon(Icons.science_outlined),
                    onTap: () => _loadDemoData(l10n),
                  ),
                  // Remove demo data: only shown when demo-flagged rows exist.
                  // It deletes ONLY those rows — real records are never
                  // touched (AppDatabase.removeDemoData).
                  FutureBuilder<DemoDataCounts>(
                    future: _demoCountsFuture,
                    builder: (context, snapshot) {
                      final counts = snapshot.data;
                      if (counts == null || counts.total == 0) {
                        return const SizedBox.shrink();
                      }
                      return ListTile(
                        title: Text(l10n.removeDemoData),
                        subtitle: Text(l10n.removeDemoDataHint),
                        trailing: const Icon(Icons.delete_outline),
                        onTap: () => _removeDemoData(l10n, counts),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          if (!isHal) ...[
            SectionTitle(l10n.fiscalSection),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // Flexible + ellipsis: the title yields to the
                      // status chip instead of overflowing the Row.
                      Flexible(
                        child: Text(
                          l10n.fiscalTitle,
                          style: Theme.of(context).textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.muted.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          l10n.fiscalNotConnected,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.fiscalPhase2,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          ],
          SectionTitle(l10n.aboutSection),
          Card(
            child: ListTile(
              title: Text(l10n.version),
              trailing: Text(appVersion),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/// A ListTile trailing value that can never consume the whole tile:
/// capped at 170px and ellipsised, right-aligned. ListTile asserts
/// ("Trailing widget consumes the entire tile width") when an
/// unconstrained trailing Text is wider than the tile — which the
/// Swahili printer-mode and business-type labels are on a 360px phone.
class _TrailingText extends StatelessWidget {
  final String text;

  const _TrailingText(this.text);

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 170),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.end,
      ),
    );
  }
}
