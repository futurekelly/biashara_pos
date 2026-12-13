import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../data/business_types.dart';

/// Shared form dialogs whose [TextEditingController]s are owned by the
/// dialog's own [State] (created in [State.initState], disposed in
/// [State.dispose]).
///
/// WHY THIS EXISTS — the crash: controllers created in the *calling* method
/// and disposed right after `showDialog` returns are a race. `showDialog`'s
/// future completes when the route is popped, but the dialog subtree stays
/// mounted through its exit animation — and a provider change (e.g. saving
/// the business row notifying `currentBusinessProvider` → `ThemeNotifier`)
/// rebuilds it. The next frame the dialog's `TextField` subscribes to the
/// already-disposed controller ("A TextEditingController was used after being
/// disposed"), the build aborts mid-frame, and the stale dependent
/// registrations trip the `_dependents.isEmpty` assertion when the route
/// deactivates. Owning the controllers in the dialog State ties their
/// lifetime to the subtree, so no rebuild can ever touch a disposed one.
/// (Reproduced by test/repro_discount_test.dart before this fix; regression
/// tests live in test/settings_discount_test.dart.)

// ---------------------------------------------------------------------------
// Business edit
// ---------------------------------------------------------------------------

/// Values returned by [BusinessEditDialog]; every field is the trimmed text
/// the user typed (empty string when left blank).
class BusinessEditResult {
  const BusinessEditResult({
    required this.name,
    required this.address,
    required this.phone,
    required this.email,
    required this.tin,
    required this.sellerName,
    required this.businessType,
  });

  final String name;
  final String address;
  final String phone;
  final String email;
  final String tin;
  final String sellerName;

  /// Either one of the [BusinessTypes.suggestionKeys] or a free-text custom
  /// type. Empty means "general".
  final String businessType;
}

class BusinessEditDialog extends StatefulWidget {
  const BusinessEditDialog({
    super.key,
    required this.name,
    required this.address,
    required this.phone,
    required this.email,
    required this.tin,
    required this.sellerName,
    required this.businessType,
  });

  final String name;
  final String address;
  final String phone;
  final String email;
  final String tin;
  final String sellerName;
  final String businessType;

  @override
  State<BusinessEditDialog> createState() => _BusinessEditDialogState();
}

class _BusinessEditDialogState extends State<BusinessEditDialog> {
  late final TextEditingController _name;
  late final TextEditingController _address;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _tin;
  late final TextEditingController _sellerName;
  late final TextEditingController _type;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.name);
    _address = TextEditingController(text: widget.address);
    _phone = TextEditingController(text: widget.phone);
    _email = TextEditingController(text: widget.email);
    _tin = TextEditingController(text: widget.tin);
    _sellerName = TextEditingController(text: widget.sellerName);
    // A stored suggestion key shows its localized label in the chips; a
    // custom type shows as-is in the text field.
    _type = TextEditingController(
      text: BusinessTypes.isSuggestion(widget.businessType)
          ? widget.businessType
          : widget.businessType,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _phone.dispose();
    _email.dispose();
    _tin.dispose();
    _sellerName.dispose();
    _type.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) return;
    final type = _type.text.trim();
    Navigator.of(context).pop(BusinessEditResult(
      name: _name.text.trim(),
      address: _address.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      tin: _tin.text.trim(),
      sellerName: _sellerName.text.trim(),
      businessType: type.isEmpty ? BusinessTypes.generalKey : type,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currentType = _type.text.trim();
    return AlertDialog(
      title: Text(l10n.businessInfo),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.businessNameLabel),
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _sellerName,
              decoration: InputDecoration(
                labelText: l10n.sellerName,
                helperText: l10n.sellerNameHint,
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.businessType,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final key in BusinessTypes.suggestionKeys)
                  ChoiceChip(
                    label: Text(BusinessTypes.labelFor(key, l10n)),
                    selected: currentType == key,
                    onSelected: (_) {
                      setState(() => _type.text = key);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _type,
              decoration: InputDecoration(
                labelText: l10n.businessTypeCustom,
                helperText: l10n.businessTypeHint,
              ),
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _address,
              decoration: InputDecoration(labelText: l10n.addressLabel),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              decoration: InputDecoration(labelText: l10n.phoneLabel),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              decoration: InputDecoration(labelText: l10n.emailLabel),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tin,
              decoration: InputDecoration(labelText: l10n.tinLabel),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        ElevatedButton(
          onPressed: _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Discount
// ---------------------------------------------------------------------------

/// Values returned by [DiscountDialog].
class DiscountResult {
  const DiscountResult({
    required this.enabled,
    required this.type,
    required this.value,
  });

  final bool enabled;

  /// 'percent' or 'fixed'.
  final String type;

  /// Percent (0–100) when [type] is 'percent', minor units (TSh × 100)
  /// when 'fixed'.
  final int value;
}

class DiscountDialog extends StatefulWidget {
  const DiscountDialog({
    super.key,
    required this.enabled,
    required this.type,
    required this.value,
    this.showEnabledSwitch = true,
  });

  final bool enabled;
  final String type;
  final int value;

  /// The sale screen edits the enabled flag here; the settings screen has
  /// its own switch outside the dialog, so it hides this one.
  final bool showEnabledSwitch;

  @override
  State<DiscountDialog> createState() => _DiscountDialogState();
}

class _DiscountDialogState extends State<DiscountDialog> {
  late bool _enabled;
  late String _type;
  late final TextEditingController _value;

  @override
  void initState() {
    super.initState();
    _enabled = widget.enabled;
    _type = widget.type;
    _value = TextEditingController(
      text: widget.type == 'percent'
          ? widget.value.toString()
          : (widget.value ~/ 100).toString(),
    );
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  int? get _parsed {
    final n = int.tryParse(_value.text.trim());
    if (n == null || n < 0) return null;
    if (_type == 'percent' && n > 100) return null;
    return _type == 'percent' ? n : n * 100;
  }

  void _save() {
    final value = _parsed;
    if (value == null) return;
    Navigator.of(context).pop(
      DiscountResult(enabled: _enabled, type: _type, value: value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.discountTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.showEnabledSwitch)
            SwitchListTile(
              title: Text(l10n.discountEnabled),
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(l10n.discountPercent),
                selected: _type == 'percent',
                onSelected: (_) => setState(() => _type = 'percent'),
              ),
              ChoiceChip(
                label: Text(l10n.discountFixed),
                selected: _type == 'fixed',
                onSelected: (_) => setState(() => _type = 'fixed'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _value,
            decoration: InputDecoration(
              labelText: _type == 'percent'
                  ? l10n.discountPercentHint
                  : l10n.discountFixedHint,
            ),
            keyboardType: TextInputType.number,
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        ElevatedButton(
          onPressed: _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// VAT rate
// ---------------------------------------------------------------------------

class TaxRateDialog extends StatefulWidget {
  const TaxRateDialog({super.key, required this.rate});

  final int rate;

  @override
  State<TaxRateDialog> createState() => _TaxRateDialogState();
}

class _TaxRateDialogState extends State<TaxRateDialog> {
  late final TextEditingController _rate;

  @override
  void initState() {
    super.initState();
    _rate = TextEditingController(text: widget.rate.toString());
  }

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  void _save() {
    final rate = int.tryParse(_rate.text.trim());
    if (rate == null || rate < 0 || rate > 100) return;
    Navigator.of(context).pop(rate);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.taxRate),
      content: TextField(
        controller: _rate,
        decoration: InputDecoration(labelText: l10n.taxRate),
        keyboardType: TextInputType.number,
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        ElevatedButton(
          onPressed: _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Void reason
// ---------------------------------------------------------------------------

class VoidReasonDialog extends StatefulWidget {
  const VoidReasonDialog({super.key});

  @override
  State<VoidReasonDialog> createState() => _VoidReasonDialogState();
}

class _VoidReasonDialogState extends State<VoidReasonDialog> {
  late final TextEditingController _reason;

  @override
  void initState() {
    super.initState();
    _reason = TextEditingController();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.voidSale),
      content: TextField(
        controller: _reason,
        decoration: InputDecoration(labelText: l10n.voidReasonLabel),
        onSubmitted: (_) =>
            Navigator.of(context).pop(_reason.text.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(_reason.text.trim()),
          child: Text(l10n.confirm),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Add customer (dialog + bottom-sheet share one form)
// ---------------------------------------------------------------------------

/// Values returned by [AddCustomerForm].
class AddCustomerResult {
  const AddCustomerResult({required this.name, this.phone});

  final String name;
  final String? phone;
}

class AddCustomerForm extends StatefulWidget {
  const AddCustomerForm({super.key, required this.onSubmit});

  /// Called with the entered values; the caller closes the dialog/sheet.
  final void Function(AddCustomerResult result) onSubmit;

  @override
  State<AddCustomerForm> createState() => _AddCustomerFormState();
}

class _AddCustomerFormState extends State<AddCustomerForm> {
  late final TextEditingController _name;
  late final TextEditingController _phone;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    _phone = TextEditingController();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) return;
    widget.onSubmit(AddCustomerResult(
      name: _name.text.trim(),
      phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _name,
          decoration: InputDecoration(labelText: l10n.customerName),
          textCapitalization: TextCapitalization.words,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phone,
          decoration: InputDecoration(labelText: l10n.customerPhone),
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _submit,
            child: Text(l10n.saveCustomer),
          ),
        ),
      ],
    );
  }
}
