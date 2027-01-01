# Biashara POS

Offline-first point-of-sale and receipt app for a Tanzanian business.
Android-first, local-only: SQLite (Drift), no backend, no account, no cloud.
English + Kiswahili, TSh currency.

The client's primary workflow is **Halmashauri payment receipts**
(`STAKABADHI YA MALIPO`), with a regular retail sale flow available alongside it.

**Status: v1.0.6** · `flutter analyze` 0 issues · Fast Mode + preview/draft editor (E1 tap-to-type + E1.5 Muonekano fields) · `flutter test` 275/275 passing · commit `4dd686f`

---

## Features

- **Halmashauri receipts** — `Na.` UUID v4 per sale, `Kumb. Na.` (fixed
  23-character council prefix + 10-digit sequential suffix), `Tarehe`
  `DD/MM/YYYY HH:MM:SS`, Maelezo/Kiasi table, JUMLA, Mpokea Fedha + Mlipaji,
  genuine QR (`KUMB:|TAREHE:|MUDA:|NA:|JUMLA:`), `*** MWISHO WA STAKABADHI ***`.
  VAT and discount are off and hidden; the template and style are frozen per
  sale, so history never changes when settings change.
- **Receipt style editor** — per-section font, size, bold and alignment, plus
  separator character/count, a dotted/dashed/solid rule under Maelezo, slashed
  zero, amount in words (English or Kiswahili, brackets toggle, editable per
  sale), and an editable title. Live thermal-grid preview (exact ESC/POS
  lines at 80/58 mm, real next `Kumb. Na.` and `Na.`, greyed QR) that jumps
  to the tapped line; tap-to-type focuses the matching bidhaa/party/heading
  input, and tapping `Kumb. Na.` opens an emergency manual suffix dialog
  (automatic numbering remains the default). In the draft editor opened from
  the verify sheet, every Muonekano section with a text/numeric value gets a
  live field at its top bound to the same draft data: business name, title,
  Kumb. Na. suffix (same guarded dialog, no free-text bypass), item name,
  qty/rate/amount (JUMLA recomputes), receiver/payer and amount-in-words
  override; separator/divider/QR get no fake field and Na./Tarehe/serial/QR
  stay automatic and non-typeable. Edit the business default from Settings,
  or one sale from the receipt screen. Defaults reproduce the original look
  exactly.
- **Thermal printing** — Bluetooth Classic (SPP) via `pos_universal_printer`,
  ESC/POS, 58 mm and 80 mm (80 mm default). Test print, reprint, honest
  connection errors. No fake success.
- **PDF + share** — genuine PDF receipts (A4, 58 mm, 80 mm), share sheet,
  download, system print.
- **Sales** — products, services, categories, customers, cart, discounts
  (non-Halmashauri), payment methods, tender/change, insufficient-payment
  branch, void with reason.
- **Reports** — 7/30/90 days, profit estimate, top products, CSV export.
- **Data** — local JSON backup/restore, CSV export, demo-data isolation.
- **Security** — optional PIN, recovery code, security question, biometrics.
- **Onboarding** — five-page receipt-focused guide, progress dots, Skip,
  restore-from-backup; PIN remains optional.
- **UI** — light/dark themes, five accent palettes, Reduce Animations,
  EN/SW throughout, custom launcher icon.

---

## Tech stack

| Area | Choice |
|---|---|
| Framework | Flutter 3.50.1 / Dart 3.14.0 |
| State | Riverpod |
| Routing | GoRouter |
| Database | Drift (SQLite), schema **v8** |
| Localization | ARB + `flutter gen-l10n` (en, sw) |
| Printing | `pos_universal_printer` 0.2.11 + local Android fork |
| PDF | `pdf` + `printing` |
| Material | `package:material_ui/material_ui.dart` (Flutter 3.50 package split) |

Android build configuration is intentionally fixed: **AGP 9.3.1, Kotlin
2.4.20, Gradle 9.5.0, Java 21**, with the local plugin
`packages/pos_universal_printer_android` wired through `dependency_overrides`.

---

## Getting started

```sh
flutter pub get
flutter gen-l10n
dart run build_runner build
flutter analyze
flutter test
flutter run
```

The welcome guide appears only before setup. To see it again on an existing
install, clear the app data (Android Settings → Apps → Biashara POS → Storage →
Clear storage).

### Release build

```sh
flutter build apk --release --split-per-abi
```

| ABI | APK |
|---|---|
| armeabi-v7a | ~27.7 MB |
| arm64-v8a | ~30.9 MB (real phones) |
| x86_64 | ~33.2 MB (emulators) |

Release is currently **debug-signed** — fine for sideloading, not for Play
Store distribution.

---

## Printing

- **Bluetooth Classic (SPP/RFCOMM)** is the supported in-app transport.
  Pair the printer in Android first, then Settings → Printer → Scan → Connect →
  Test print. Android 12+ prompts for Bluetooth permissions.
- **Paper width** defaults to **80 mm**; change it in Settings → Printer →
  Paper width (58/80). The PDF preview's A4/58/80 tabs are preview-only and do
  not change the printer setting.
- **USB/OTG** is **not implemented** in the app. A USB printer can only be used
  through the PDF's system-print dialog, and only if the phone has a compatible
  print service. See `usb-otg-printer-plan.md` for the design.
- **iOS** cannot use non-MFi Bluetooth printers; PDF remains available.

Font choice and slashed zero in the style editor apply to the PDF and the
on-screen preview. Thermal printing uses the printer's built-in font —
the UI says so.

---

## Project structure

```
lib/
  core/
    data/        Drift database, repositories, receipt model, style model
    providers/   Riverpod providers, sale state machine, printer state
    routing/     GoRouter (auth gate, shell, settings, style editor)
    services/    ESC/POS, PDF, backup, printer adapter, fiscal stub
    theme/       v3 tokens, light/dark themes
    utils/       money, receipt formatting, PIN hashing
    widgets/     shared UI (shell, cards, dialogs)
  features/
    onboarding/  welcome guide, register, create PIN, loading
    auth/        PIN, recovery, forgot PIN
    dashboard/   stats, recent sales
    sale/        cart → checkout → payment, celebration, success
    products/    products, categories, customers
    receipts/    list, detail, PDF preview, style action
    reports/     7/30/90 days, CSV
    settings/    business, printer, backup, receipt style editor
    templates/   saved templates
  l10n/          ARB sources + generated delegates
packages/
  pos_universal_printer_android/   local Android printer plugin fork
test/                             275 tests
tool/generate_bpos_icons.ps1      launcher icon generator
```

### Database

Schema **v8**. Migrations are additive and tested from v1 → v8:
`businesses.receiptStyleJson` and `sales.receiptStyleJson` were added in v6,
v7 backfills the default style onto any sale still holding NULL, and v8 adds
`businesses.lastPrinterName` / `lastPrinterAddress` for printer memory.

Every sale stores a **frozen, non-NULL style** at creation (business and
standard templates alike). Style resolution is therefore: frozen sale style →
shipped default. A `NULL` is treated as the default, never as "follow the
live business style", so editing the business style can never rewrite a
historical receipt.

---

## Documentation

- [`walkthrough.md`](walkthrough.md) — authoritative project record and decisions
- [`day3-hardware-test-checklist.md`](day3-hardware-test-checklist.md) — real phone + printer pass
- [`usb-otg-printer-plan.md`](usb-otg-printer-plan.md) — USB/OTG design (plan only)
- [`halmashauri-style-customization-understanding.md`](halmashauri-style-customization-understanding.md) — style feature analysis

---

## Known limitations

- Release APK is debug-signed.
- USB/OTG printing is planned, not implemented.
- Font and slashed zero are PDF/on-screen only (thermal uses the printer font).
- Fiscalization is Phase 2; the app never fabricates fiscal data or claims.
- The latest style options still need a 58 mm / 80 mm print check on the
  client's printer (`GS !` size support varies by model).
- Fast Mode remembers the last printer (`businesses.lastPrinterName` /
  `lastPrinterAddress`, schema v8) and reconnects to it before printing; the
  connection is not kept alive in the background across restarts.

---

## License

Private client project. All rights reserved unless agreed otherwise.
