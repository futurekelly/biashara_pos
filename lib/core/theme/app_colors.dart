import 'package:material_ui/material_ui.dart';

/// Design tokens from the approved Wonder v3 file
/// ("Biashara POS — App Design", 20 tokens, verified live 30 Nov 2026).
abstract final class AppColors {
  static const navy = Color(0xFF172B4D);
  static const emerald = Color(0xFF10B981);
  static const teal = Color(0xFF14B8A6);
  static const royal = Color(0xFF3B82F6);
  static const purple = Color(0xFF8B5CF6);
  static const amber = Color(0xFFF59E0B);
  static const background = Color(0xFFF4F7FB);
  static const card = Color(0xFFFFFFFF);
  static const ink = Color(0xFF0F1B2D);
  static const caption = Color(0xFF5B6B82);
  static const muted = Color(0xFF94A3B8);
  static const danger = Color(0xFFEF4444);
  static const night = Color(0xFF0B1526);
  static const rule = Color(0xFFE2E8F0);

  /// Success is the same emerald as the primary accent (design decision).
  static const success = emerald;
  static const green = emerald;

  /// Dark-mode text: the Wonder mirrors' smallest muted captions fell below
  /// 4.5:1 contrast, so Flutter uses these brightened values on night grounds.
  static const captionOnDark = Color(0xFFB8C4D6);
  static const mutedOnDark = Color(0xFF8FA0B8);

  /// Dark-mode card surface: navy at 60% over the night ground,
  /// PRE-COMPOSITED to a fully opaque colour (0xFF12223D).
  ///
  /// The old value (0x99172B4D — 60% alpha) looked identical on the opaque
  /// scaffold, but `cardColor` is also the surface of bottom sheets,
  /// dialogs and text-field fills, and the surface of the dark
  /// ColorScheme: every dark-mode card, sheet, dialog and field rendered
  /// semi-transparent, so the content underneath (product grid, dashboard)
  /// showed through and text became unreadable. A surface colour must be
  /// opaque; the intended look is preserved exactly on the night ground
  /// (60% navy 0x172B4D over 40% night 0x0B1526 = R18 G34 B61).
  /// Glass/overlay tints elsewhere (GlassHeroCard gradient, chip tints)
  /// are intentional design tints and are NOT surfaces — leave them.
  static const cardOnDark = Color(0xFF12223D);

  /// Brightened danger/amber for text on dark grounds.
  static const dangerOnDark = Color(0xFFF87171);
  static const amberOnDark = Color(0xFFFBBF24);
}
