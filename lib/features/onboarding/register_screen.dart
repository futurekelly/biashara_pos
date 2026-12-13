import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/business_types.dart';
import '../../core/providers/providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Business setup: name, seller name (optional), business type (suggestions
/// + free text), phone, email (optional), address, TIN (optional),
/// currency TSH/KSh/USD, language. Works fully offline.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _sellerName = TextEditingController();
  final _type = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _tin = TextEditingController();
  String _currency = 'TSH';
  String _language = 'en';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final business = ref.read(currentBusinessProvider);
    if (business != null) {
      _name.text = business.isSample ? '' : business.name;
      _sellerName.text = business.sellerName ?? '';
      _type.text = business.businessType == BusinessTypes.generalKey
          ? ''
          : business.businessType;
      _phone.text = business.phone ?? '';
      _email.text = business.email ?? '';
      _address.text = business.address ?? '';
      _tin.text = business.tin ?? '';
      _currency = business.currency;
      _language = business.language;
    }
    // Halmashauri is the default for a FRESH registration only
    // (setupComplete == false). An existing business being edited keeps
    // its own type — never flip it here.
    if (business == null || !business.setupComplete) {
      _type.text = BusinessTypes.halmashauriKey;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _sellerName.dispose();
    _type.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _tin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final type = _type.text.trim();
    await ref.read(businessRepositoryProvider).completeSetup(
          name: _name.text.trim(),
          address: _address.text.trim().isEmpty ? null : _address.text.trim(),
          phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
          email: _email.text.trim().isEmpty ? null : _email.text.trim(),
          tin: _tin.text.trim().isEmpty ? null : _tin.text.trim(),
          businessType:
              type.isEmpty ? BusinessTypes.generalKey : type,
          sellerName: _sellerName.text.trim().isEmpty
              ? null
              : _sellerName.text.trim(),
          currency: _currency,
          language: _language,
        );
    ref.read(currentBusinessProvider.notifier).state =
        await ref.read(businessRepositoryProvider).getBusiness();
    await ref.read(localeProvider.notifier).setLocale(Locale(_language));
    ref.read(routerRefreshProvider).refresh();
    if (mounted) context.go('/pin/create');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.registerTitle)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              l10n.registerSubtitle,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.businessNameLabel),
              textCapitalization: TextCapitalization.words,
              validator: (v) =>
                  v == null || v.trim().isEmpty ? l10n.required : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _sellerName,
              decoration: InputDecoration(
                labelText: l10n.sellerName,
                helperText: l10n.sellerNameHint,
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 20),
            Text(l10n.businessType,
                style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: BusinessTypes.suggestionKeys
                  .map(
                    (key) => ChoiceChip(
                      label: Text(BusinessTypes.labelFor(key, l10n)),
                      selected: _type.text.trim() == key,
                      onSelected: (_) =>
                          setState(() => _type.text = key),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _type,
              decoration: InputDecoration(
                labelText: l10n.businessTypeCustom,
                helperText: l10n.businessTypeHint,
              ),
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              decoration: InputDecoration(labelText: l10n.phoneLabel),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              decoration: InputDecoration(labelText: l10n.emailLabel),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              decoration: InputDecoration(labelText: l10n.addressLabel),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _tin,
              decoration: InputDecoration(labelText: l10n.tinLabel),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 20),
            Text(l10n.currencyLabel,
                style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: ['TSH', 'KSh', 'USD']
                  .map(
                    (c) => ChoiceChip(
                      label: Text(c),
                      selected: _currency == c,
                      onSelected: (_) => setState(() => _currency = c),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 20),
            Text(l10n.languageLabel,
                style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('English'),
                  selected: _language == 'en',
                  onSelected: (_) => setState(() => _language = 'en'),
                ),
                ChoiceChip(
                  label: const Text('Kiswahili'),
                  selected: _language == 'sw',
                  onSelected: (_) => setState(() => _language = 'sw'),
                ),
              ],
            ),
            const SizedBox(height: 28),
            GradientButton(
              label: _saving ? l10n.loading : l10n.createShop,
              onPressed: _saving ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
