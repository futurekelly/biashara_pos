import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/providers.dart';
import '../../core/utils/pin_security.dart';
import '../../l10n/app_localizations.dart';

/// Lock screen: neumorphic keypad (soft shadows only here, per the design),
/// fingerprint/face option, "Forgot PIN?".
class PinScreen extends ConsumerStatefulWidget {
  const PinScreen({super.key});

  @override
  ConsumerState<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends ConsumerState<PinScreen> {
  String _entered = '';
  String? _error;
  bool _canBiometric = false;

  @override
  void initState() {
    super.initState();
    ref.read(biometricServiceProvider).canCheck.then((v) {
      if (mounted) setState(() => _canBiometric = v);
    });
  }

  void _press(String key) {
    if (_entered.length >= 4) return;
    setState(() {
      _entered += key;
      _error = null;
    });
    if (_entered.length == 4) _submit();
  }

  void _backspace() {
    if (_entered.isEmpty) return;
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  Future<void> _submit() async {
    final business = ref.read(currentBusinessProvider);
    if (business?.pinHash == null || business?.pinSalt == null) return;
    final ok = verifySecret(_entered, business!.pinSalt!, business.pinHash!);
    if (ok) {
      ref.read(authProvider.notifier).setAuthenticated(true);
    } else {
      setState(() {
        _error = AppLocalizations.of(context)!.pinWrong;
        _entered = '';
      });
    }
  }

  Future<void> _biometric() async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await ref
        .read(biometricServiceProvider)
        .authenticate(l10n.pinTitle);
    if (ok) ref.read(authProvider.notifier).setAuthenticated(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final business = ref.watch(currentBusinessProvider);
    final showBiometric =
        _canBiometric && (business?.biometricEnabled ?? false);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              Text(
                l10n.pinTitle,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.pinHint,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (i) {
                  final filled = i < _entered.length;
                  return Container(
                    width: 16,
                    height: 16,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.2),
                    ),
                  );
                }),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 32),
              _Keypad(onPress: _press, onBackspace: _backspace),
              const SizedBox(height: 24),
              if (showBiometric)
                TextButton.icon(
                  onPressed: _biometric,
                  icon: const Icon(Icons.fingerprint),
                  label: Text(l10n.useBiometric),
                ),
              TextButton(
                onPressed: () => context.push('/pin/forgot'),
                child: Text(l10n.forgotPin),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Neumorphic keypad: soft light + dark shadows on a flat surface.
/// This is the only neumorphic surface in the app (design rule).
class _Keypad extends StatelessWidget {
  final void Function(String) onPress;
  final VoidCallback onBackspace;

  const _Keypad({required this.onPress, required this.onBackspace});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', '⌫'];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 1.4,
      ),
      itemCount: keys.length,
      itemBuilder: (context, i) {
        final key = keys[i];
        if (key.isEmpty) return const SizedBox.shrink();
        final isDelete = key == '⌫';
        return Container(
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF16233C) : const Color(0xFFF4F7FB),
            borderRadius: BorderRadius.circular(16),
            boxShadow: dark
                ? [
                    const BoxShadow(
                      color: Colors.black54,
                      blurRadius: 8,
                      offset: Offset(3, 3),
                    ),
                    BoxShadow(
                      color: Colors.white.withValues(alpha: 0.06),
                      blurRadius: 8,
                      offset: const Offset(-3, -3),
                    ),
                  ]
                : [
                    const BoxShadow(
                      color: Color(0xFFD1D9E6),
                      blurRadius: 8,
                      offset: Offset(4, 4),
                    ),
                    const BoxShadow(
                      color: Colors.white,
                      blurRadius: 8,
                      offset: Offset(-4, -4),
                    ),
                  ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: isDelete ? onBackspace : () => onPress(key),
              child: Center(
                child: isDelete
                    ? const Icon(Icons.backspace_outlined)
                    : Text(
                        key,
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(fontSize: 24),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}
