import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/halmashauri.dart';
import '../../l10n/app_localizations.dart';

/// Emergency manual Kumb. Na. suffix dialog.
///
/// The prefix is fixed; only the suffix is editable. Returns the accepted
/// suffix, -1 to restore automatic numbering, or null on cancel.
class _KumbSuffixDialog extends StatefulWidget {
  final AppLocalizations l10n;
  final String automaticKumbNo;
  final int? manualSuffix;
  final Future<bool> Function(int suffix) isUsed;

  const _KumbSuffixDialog({
    required this.l10n,
    required this.automaticKumbNo,
    required this.manualSuffix,
    required this.isUsed,
  });

  @override
  State<_KumbSuffixDialog> createState() => _KumbSuffixDialogState();
}

class _KumbSuffixDialogState extends State<_KumbSuffixDialog> {
  late final TextEditingController _suffixCtrl;
  int? _autoSuffix;
  String? _error;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    if (widget.automaticKumbNo.startsWith(kumbNoPrefix)) {
      _autoSuffix = int.tryParse(
        widget.automaticKumbNo.substring(kumbNoPrefix.length),
      );
    }
    final initial = widget.manualSuffix ?? _autoSuffix ?? 0;
    _suffixCtrl = TextEditingController(text: '$initial');
  }

  @override
  void dispose() {
    _suffixCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_working) return;
    final l10n = widget.l10n;
    final raw = _suffixCtrl.text.trim();
    final suffix = int.tryParse(raw);
    if (raw.isEmpty || suffix == null || suffix < 0 || suffix > 9999999999) {
      setState(() => _error = l10n.kumbInvalidSuffix);
      return;
    }
    if (_autoSuffix != null && suffix == _autoSuffix) {
      Navigator.of(context).pop(-1);
      return;
    }
    setState(() {
      _working = true;
      _error = null;
    });
    final used = await widget.isUsed(suffix);
    if (!mounted) return;
    if (used) {
      setState(() {
        _working = false;
        _error = l10n.kumbNoInUse;
      });
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (confirmContext) => AlertDialog(
        title: Text(l10n.kumbManualConfirmTitle),
        content: Text(l10n.kumbManualConfirmBody(formatKumbNo(suffix))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(confirmContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const ValueKey('kumb-manual-confirm'),
            onPressed: () => Navigator.of(confirmContext).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed == true) {
      Navigator.of(context).pop(suffix);
    } else {
      setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      title: Text(l10n.kumbEditTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SelectableText(
              kumbNoPrefix,
              key: const ValueKey('kumb-prefix-display'),
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('kumb-suffix-field'),
              controller: _suffixCtrl,
              autofocus: true,
              enabled: !_working,
              maxLength: 10,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: l10n.kumbSuffixLabel,
                hintText: _autoSuffix?.toString().padLeft(10, '0'),
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _submit(),
            ),
            Text(
              l10n.kumbAutomaticNext(widget.automaticKumbNo),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        if (widget.manualSuffix != null)
          TextButton(
            key: const ValueKey('kumb-use-automatic'),
            onPressed: _working ? null : () => Navigator.of(context).pop(-1),
            child: Text(l10n.kumbUseAutomatic),
          ),
        TextButton(
          onPressed: _working ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const ValueKey('kumb-suffix-continue'),
          onPressed: _working ? null : _submit,
          child: Text(l10n.continueLabel),
        ),
      ],
    );
  }
}

Future<int?> showKumbSuffixDialog({
  required BuildContext context,
  required AppLocalizations l10n,
  required String automaticKumbNo,
  required int? manualSuffix,
  required Future<bool> Function(int suffix) isUsed,
}) =>
    showDialog<int>(
      context: context,
      builder: (_) => _KumbSuffixDialog(
        l10n: l10n,
        automaticKumbNo: automaticKumbNo,
        manualSuffix: manualSuffix,
        isUsed: isUsed,
      ),
    );
