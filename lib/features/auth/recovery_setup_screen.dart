import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' as drift;
import 'package:go_router/go_router.dart';

import '../../core/data/app_database.dart';
import '../../core/providers/providers.dart';
import '../../core/utils/pin_security.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// 8-digit recovery code shown ONCE + security question.
/// Losing the PIN *and* the code means wipe + restore from backup.
class RecoverySetupScreen extends ConsumerStatefulWidget {
  const RecoverySetupScreen({super.key});

  @override
  ConsumerState<RecoverySetupScreen> createState() =>
      _RecoverySetupScreenState();
}

class _RecoverySetupScreenState extends ConsumerState<RecoverySetupScreen> {
  late final String _code = generateRecoveryCode();
  late final TextEditingController _question;
  final _answer = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _question = TextEditingController();
    _answer.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_question.text.isEmpty) {
      _question.text = AppLocalizations.of(context)!.securityQuestionDefault;
    }
  }

  @override
  void dispose() {
    _question.dispose();
    _answer.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    // One salt for the whole recovery pair: it verifies both the code and
    // the security answer (both are stored as hashes only).
    final salt = generateSalt();
    await ref.read(businessRepositoryProvider).updateBusiness(
          BusinessesCompanion(
            recoveryCodeHash: drift.Value(hashSecret(_code, salt)),
            recoverySalt: drift.Value(salt),
            securityQuestion: drift.Value(_question.text.trim()),
            securityAnswerHash: drift.Value(
              hashSecret(_answer.text.trim().toLowerCase(), salt),
            ),
          ),
        );
    ref.read(currentBusinessProvider.notifier).state =
        await ref.read(businessRepositoryProvider).getBusiness();
    ref.read(routerRefreshProvider).refresh();
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.recoveryTitle)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            l10n.recoverySubtitle,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          Text(l10n.recoveryCodeLabel,
              style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Theme.of(context).dividerColor,
              ),
            ),
            alignment: Alignment.center,
            child: MonoText(
              _code,
              size: 28,
              weight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.recoveryCodeHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _question,
            decoration:
                InputDecoration(labelText: l10n.securityQuestionLabel),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _answer,
            decoration: InputDecoration(labelText: l10n.securityAnswerLabel),
          ),
          const SizedBox(height: 28),
          GradientButton(
            label: _saving ? l10n.loading : l10n.recoveryDone,
            onPressed: _saving || _answer.text.trim().isEmpty
                ? null
                : _save,
          ),
        ],
      ),
    );
  }
}
