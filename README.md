# Biashara POS

Offline-first point of sale for Tanzanian small shops. Android first, then
iOS. Local-only: SQLite (Drift), no cloud, no Firebase.

## Day 2 scope (this build)

- Flutter skeleton: feature-based architecture, GoRouter (21 routes), Riverpod,
  light + dark themes (v3 tokens, 5 accent palettes), EN + SW localization
  (ARB, `flutter gen-l10n`), Inter + JetBrains Mono fonts.
- Drift database (schema v1, integer minor-unit money everywhere), seed data
  ("Biashara Yangu", 4 products, walk-in + Amina Juma, receipts 0005–0007),
  daily receipt serial, voiding (never deletes).
- New Sale flow implementing the 8 states (empty/populated cart, discount,
  customer, checkout, payment, insufficient-payment branch, success).
- Products + customers CRUD, receipts list/detail, reports (7/30/90 days),
  templates list, settings (business, discount, language, appearance, PIN +
  biometrics, printer mode/paper width, backup/restore/CSV export).
- Services as clean interfaces: `PrinterDriver` (NormalPrinter stub — Day 3),
  `PdfService` (stub — Day 3), `BackupService` (real, local JSON + CSV),
  `FiscalService` (phase 2 only, never returns fiscal data).

## Run

```sh
flutter pub get
flutter gen-l10n
dart run build_runner build
flutter analyze
flutter test
```

Built with Flutter 3.50.1 / Dart 3.14.0. In Flutter 3.50 the Material
library moved to the `material_ui` package (`package:flutter/material.dart`
is deprecated) — this project imports Material widgets from
`package:material_ui/material_ui.dart` (and Cupertino localizations from
`package:cupertino_ui/cupertino_ui.dart`). `flutter gen-l10n` regenerates
`lib/l10n/app_localizations.dart` from the ARB files; the generated code is
excluded from analysis (`analysis_options.yaml` excludes `lib/l10n/**`), so
its two deprecation notices no longer appear — no generated file is
hand-edited any more.

APK builds happen on the owner's PC in Android Studio (no Android SDK in
this VM). `flutter run` on a connected phone, or `flutter build apk`.

## Day 3 (remaining)

Bluetooth thermal printing (`pos_universal_printer`) + test print, and
reprint. Receipt engine (58mm/80mm thermal + A4 PDF), Code 128 barcode and
PDF share/download are done (Day 2 corrections round).

## Day 4–5

Settings polish, templates, auth polish, loading animation, test on a real
phone + real printer, demo video, handover. Phase 2 (fiscal) is weeks of
tax-authority onboarding, not days.
