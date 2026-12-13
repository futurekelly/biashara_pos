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

/// Forgot PIN: Option A recovery code, Option B security question,
/// "Lost both?" wipe-and-restore explainer.
class ForgotPinScreen extends ConsumerStatefulWidget {
  const ForgotPinScreen({super.key});

  @override
  ConsumerState<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends ConsumerState<ForgotPinScreen> {
  final _code = TextEditingController();
  final _answer = TextEditingController();
  String? _codeError;
  String? _answerError;

  @override
  void dispose() {
    _code.dispose();
    _answer.dispose();
    super.dispose();
  }

  Future<void> _clearPinAndReset() async {
    await ref.read(businessRepositoryProvider).updateBusiness(
          const BusinessesCompanion(
            pinEnabled: drift.Value(false),
            pinHash: drift.Value(null),
            pinSalt: drift.Value(null),
            recoveryCodeHash: drift.Value(null),
            recoverySalt: drift.Value(null),
            securityQuestion: drift.Value(null),
            securityAnswerHash: drift.Value(null),
            biometricEnabled: drift.Value(false),
          ),
        );
    ref.read(currentBusinessProvider.notifier).state =
        await ref.read(businessRepositoryProvider).getBusiness();
    ref.read(routerRefreshProvider).refresh();
    if (mounted) context.go('/pin/create');
  }

  void _verifyCode() {
    final l10n = AppLocalizations.of(context)!;
    final business = ref.read(currentBusinessProvider);
    if (business?.recoveryCodeHash == null ||
        business?.recoverySalt == null) {
      setState(() => _codeError = l10n.recoveryCodeWrong);
      return;
    }
    final ok = verifySecret(
      _code.text.trim(),
      business!.recoverySalt!,
      business.recoveryCodeHash!,
    );
    if (ok) {
      _clearPinAndReset();
    } else {
      setState(() => _codeError = l10n.recoveryCodeWrong);
    }
  }

  void _verifyAnswer() {
    final l10n = AppLocalizations.of(context)!;
    final business = ref.read(currentBusinessProvider);
    if (business?.securityAnswerHash == null ||
        business?.recoverySalt == null) {
      setState(() => _answerError = l10n.recoveryCodeWrong);
      return;
    }
    // The answer was hashed with the recovery salt (same salt pair).
    final ok = verifySecret(
      _answer.text.trim().toLowerCase(),
      business!.recoverySalt!,
      business.securityAnswerHash!,
    );
    if (ok) {
      _clearPinAndReset();
    } else {
      setState(() => _answerError = l10n.recoveryCodeWrong);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final business = ref.watch(currentBusinessProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.forgotTitle)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            l10n.forgotSubtitle,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _code,
            decoration: InputDecoration(
              labelText: l10n.recoveryCodePlaceholder,
              errorText: _codeError,
            ),
            keyboardType: TextInputType.number,
            maxLength: 8,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 12),
          GradientButton(label: l10n.resetPin, onPressed: _verifyCode),
          const SizedBox(height: 28),
          const Divider(),
          const SizedBox(height: 16),
          if (business?.securityQuestion != null) ...[
            Text(
              business!.securityQuestion!,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _answer,
              decoration: InputDecoration(
                labelText: l10n.securityAnswerLabel,
                errorText: _answerError,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _verifyAnswer,
              child: Text(l10n.resetPin),
            ),
            const SizedBox(height: 28),
            const Divider(),
            const SizedBox(height: 16),
          ],
          Text(
            l10n.lostBothTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.lostBothBody,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          TextButton(
            onPressed: () => context.pop(),
            child: Text(l10n.backToPin),
          ),
        ],
      ),
    );
  }
}
