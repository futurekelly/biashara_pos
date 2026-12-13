import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/onboarding_progress.dart';
import '../../l10n/app_localizations.dart';

/// First-run guide: five short, receipt-focused pages, then business setup.
///
/// PIN setup stays optional — Create PIN keeps its own "Skip for now" and
/// Settings → Security can add a PIN later. This screen therefore shows only
/// carousel progress, never a "step 3 of 3" PIN requirement.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  static const _pageCount = 5;

  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final l10n = AppLocalizations.of(context)!;
    final result = await FilePicker.platform.pickFiles();
    if (result == null || result.files.single.path == null) return;
    final file = File(result.files.single.path!);
    try {
      await ref.read(backupServiceProvider).restoreJson(
            await file.readAsString(),
          );
      final business =
          await ref.read(businessRepositoryProvider).getBusiness();
      ref.read(currentBusinessProvider.notifier).state = business;
      ref.read(routerRefreshProvider).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.restoreDone)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.restoreFailed)),
      );
    }
  }

  void _goNext(bool reduceAnimations) {
    if (_page >= _pageCount - 1) {
      // Skip/CTA both land on business setup. The guide never blocks access
      // to restoring a backup or to the app's only required setup step.
      context.go('/register');
      return;
    }
    final target = _page + 1;
    if (reduceAnimations) {
      _controller.jumpToPage(target);
    } else {
      _controller.animateToPage(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _goPrevious(bool reduceAnimations) {
    if (_page <= 0) return;
    final target = _page - 1;
    if (reduceAnimations) {
      _controller.jumpToPage(target);
    } else {
      _controller.animateToPage(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = ref.watch(localeProvider);
    final reduceAnimations = ref.watch(themeProvider).reduceAnimations;

    final pages = <_GuidePage>[
      _GuidePage(Icons.receipt_long, l10n.welcomeTitle, l10n.welcomeSubtitle),
      _GuidePage(
        Icons.print_outlined,
        l10n.onboardingPrintTitle,
        l10n.onboardingPrintBody,
      ),
      _GuidePage(
        Icons.point_of_sale_outlined,
        l10n.onboardingRecordTitle,
        l10n.onboardingRecordBody,
      ),
      _GuidePage(
        Icons.qr_code_2,
        l10n.onboardingShareTitle,
        l10n.onboardingShareBody,
      ),
      _GuidePage(
        Icons.shield_outlined,
        l10n.onboardingDataTitle,
        l10n.onboardingDataBody,
      ),
    ];

    return PopScope(
      // On pages 2–5, system back returns to the previous page instead of
      // leaving the app; on page 1 it exits normally.
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _page > 0) _goPrevious(reduceAnimations);
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _BrandRow(),
                const SizedBox(height: 12),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: pages.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (context, i) =>
                        _GuidePageView(page: pages[i]),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ChoiceChip(
                      label: const Text('English'),
                      selected: locale.languageCode == 'en',
                      onSelected: (_) => ref
                          .read(localeProvider.notifier)
                          .setLocale(const Locale('en')),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Kiswahili'),
                      selected: locale.languageCode == 'sw',
                      onSelected: (_) => ref
                          .read(localeProvider.notifier)
                          .setLocale(const Locale('sw')),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                OnboardingDots(
                  count: pages.length,
                  current: _page,
                  semanticsLabel: l10n.onboardingPageOf(
                    _page + 1,
                    pages.length,
                  ),
                ),
                const SizedBox(height: 16),
                GradientButton(
                  label: _page == pages.length - 1
                      ? l10n.welcomeSetup
                      : l10n.onboardingNext,
                  onPressed: () => _goNext(reduceAnimations),
                ),
                const SizedBox(height: 4),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    TextButton(
                      onPressed: () => context.go('/register'),
                      child: Text(l10n.skip),
                    ),
                    TextButton(
                      onPressed: _restore,
                      child: Text(l10n.welcomeRestore),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The persistent brand row. The app name stays visible while the pages
/// change, so the guide never loses the product identity.
class _BrandRow extends StatelessWidget {
  const _BrandRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            Icons.receipt_long,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          l10n.appTitle,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ],
    );
  }
}

class _GuidePage {
  final IconData icon;
  final String title;
  final String body;

  const _GuidePage(this.icon, this.title, this.body);
}

/// One guide page in the existing design language: a GlassHeroCard holding a
/// tinted icon tile, a title and body copy. The page scrolls independently so
/// long Swahili copy and large text scaling cannot overflow.
class _GuidePageView extends StatelessWidget {
  final _GuidePage page;

  const _GuidePageView({required this.page});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: SizedBox(
              width: double.infinity,
              child: GlassHeroCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        page.icon,
                        color: Theme.of(context).colorScheme.primary,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      page.title,
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(fontSize: 22),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      page.body,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
