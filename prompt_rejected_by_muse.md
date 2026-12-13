# Biashara POS — Mandatory Pre-Export Build Preparation

Before creating or exporting the next Biashara POS ZIP, inspect and preserve the Android build configuration that currently works in the existing project.

## 1. Preserve the printer-plugin fix

The project uses `pos_universal_printer_android`.

Include the corrected local plugin implementation at:

`packages/pos_universal_printer_android/`

Ensure the root `pubspec.yaml` contains the correct dependency override:

```yaml
dependency_overrides:
  pos_universal_printer_android:
    path: packages/pos_universal_printer_android
```

The local plugin's Android Gradle configuration must retain the working AGP 9-compatible implementation. Do not restore the original hosted plugin's incompatible Gradle configuration.

## 2. Preserve compatible Android build versions

Do not downgrade Gradle to 8.x.

Preserve the currently working configuration:
- Android Gradle Plugin: 9.3.1
- Kotlin: 2.4.20
- Gradle wrapper: 9.5.0
- Java: 21
- Current Flutter-compatible Android configuration.

Do not introduce unnecessary Gradle or Kotlin changes.

## 3. Validate before ZIP export

Run these commands from the project root:

```powershell
flutter clean
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Resolve all errors caused by the changes before exporting.

Do not claim tests passed unless they actually completed successfully.

## 4. Preserve existing functionality

Do not remove or replace working features while implementing new UI changes.

Preserve:
- 80mm thermal printing as the default.
- 58mm thermal printing as an available alternative.
- Bluetooth printer discovery and connection.
- Receipt formatting and barcode/QR functionality.
- Halmashauri receipt references and their existing behavior.
- Existing sales, VAT, transaction and receipt functionality.

## 5. ZIP requirements

The exported ZIP must contain the complete working project, including the local printer plugin and all required assets.

Do not export a project that requires the user to manually repair Gradle files or printer dependencies after extraction.

The expected workflow after extraction is:

```powershell
flutter pub get
flutter analyze
flutter test
flutter run
```

The project must be ready for Android emulator and physical-device testing.

Provide a short build-validation report listing commands actually executed, their results, and any remaining issues.

2. The new application experience
   I agree that the current welcome screen should become a proper introduction rather than displaying demo information.

Here is the direction I suggest:










A. Interactive welcome guide

Replace the demo information with a short onboarding experience:
- Welcome to Biashara POS.
- How to register or manage a business.
- How to add products and make sales.
- How to print receipts.
- How to view sales and reports.
  Include progress indicators, Next and Skip buttons.













B. Animated application logo/apk icon(i want it to be last feature untill wonder design fit with all we need)

Introduce the final logo and use it consistently on the splash screen, login, navigation/settings and receipt branding where appropriate.(not on receipt itself  and this feature is optional with low priority)

A subtle animation could include a gentle glow, scale transition or rotating brand element. Avoid making the application feel slow so if it will be slow you can leave it for now.













C. Successful-sale celebration

After a transaction is successfully saved:
- Show a verification check.
- Trigger a short particle-explosion/confetti effect.
- Show the transaction success message(should sychronize with current lang eg swahili).
- Offer receipt preview and printing.
  The animation must only happen after a genuinely successful transaction, never before saving.

then after you can tell me where to proceed  with but after great analysis and walkthough generation + design enhancement on wonder