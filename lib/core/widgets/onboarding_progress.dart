import 'package:material_ui/material_ui.dart';

/// Page indicator for the first-run guide carousel.
///
/// The guide is a carousel, not a setup wizard: these dots show "page x of
/// n" only. PIN setup remains optional and is not represented here.
class OnboardingDots extends StatelessWidget {
  final int count;
  final int current;

  /// Localized accessibility label, e.g. "Page 2 of 5".
  final String semanticsLabel;

  const OnboardingDots({
    required this.count,
    required this.current,
    required this.semanticsLabel,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final inactive = primary.withValues(alpha: 0.25);
    return Semantics(
      label: semanticsLabel,
      container: true,
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(count, (i) {
            final active = i == current;
            return Container(
              width: active ? 22 : 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: active ? primary : inactive,
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
      ),
    );
  }
}
