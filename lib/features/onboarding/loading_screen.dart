import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// Static key frame of the loading animation (receipt sliding out of a
/// printer). Real Lottie motion is a Day 4/5 polish — the screen never
/// blocks: the router moves on as soon as the business row is loaded.
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Printer + receipt key frame.
            SizedBox(
              width: 120,
              height: 140,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    top: 44,
                    child: Container(
                      width: 76,
                      height: 88,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            height: 4,
                            width: 40,
                            color: Colors.black12,
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 4,
                            width: 56,
                            color: Colors.black12,
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 4,
                            width: 48,
                            color: Colors.black12,
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 4,
                            width: 56,
                            color: Colors.black12,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    width: 120,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.receipt_long,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Biashara POS',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.loadingSubtitle,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 28),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
