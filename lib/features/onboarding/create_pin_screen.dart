import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' as drift;
import 'package:go_router/go_router.dart';

import '../../core/data/app_database.dart';
import '../../core/providers/providers.dart';
import '../../core/utils/pin_security.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// 4-digit PIN setup (optional — "Skip for now" leaves the shop unlocked).
class CreatePinScreen extends ConsumerStatefulWidget {
  const CreatePinScreen({super.key});

  @override
  ConsumerState<CreatePinScreen> createState() => _CreatePinScreenState();
}

class _CreatePinScreenState extends ConsumerState<CreatePinScreen> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  bool _biometric = false;
  bool _canBiometric = false;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    ref.read(biometricServiceProvider).canCheck.then((v) {
      if (mounted) setState(() => _canBiometric = v);
    });
  }

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    if (_pin.text.length != 4) {
      setState(() => _error = l10n.pinTooShort);
      return;
    }
    if (_pin.text != _confirm.text) {
      setState(() => _error = l10n.pinMismatch);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    final salt = generateSalt();
    await ref.read(businessRepositoryProvider).updateBusiness(
          BusinessesCompanion(
            pinEnabled: const drift.Value(true),
            pinHash: drift.Value(hashSecret(_pin.text, salt)),
            pinSalt: drift.Value(salt),
            biometricEnabled: drift.Value(_biometric),
          ),
        );
    ref.read(currentBusinessProvider.notifier).state =
        await ref.read(businessRepositoryProvider).getBusiness();
    ref.read(routerRefreshProvider).refresh();
    if (mounted) context.go('/pin/recovery-setup');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.createPinTitle)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            l10n.createPinSubtitle,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _pin,
            decoration: InputDecoration(labelText: l10n.pinLabel),
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 4,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirm,
            decoration: InputDecoration(labelText: l10n.confirmPinLabel),
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 4,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_canBiometric) ...[
            const SizedBox(height: 16),
            SwitchListTile(
              title: Text(l10n.enableBiometric),
              value: _biometric,
              onChanged: (v) => setState(() => _biometric = v),
              contentPadding: EdgeInsets.zero,
            ),
          ],
          const SizedBox(height: 24),
          GradientButton(
            label: _saving ? l10n.loading : l10n.setPin,
            onPressed: _saving ? null : _save,
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => context.go('/home'),
            child: Text(l10n.skipPin),
          ),
        ],
      ),
    );
  }
}
