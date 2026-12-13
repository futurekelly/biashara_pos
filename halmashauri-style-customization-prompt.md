# Biashara POS — Halmashauri receipt per-section style customization

Paste this whole prompt into DeepSeek inside Claude CLI, with the
project open. Work in the existing project folder on the Windows PC
(the permanent folder; do not create a new project). Read
`walkthrough.md` first — it is the authoritative project record —
and `halmashauri-style-customization-plan.md` in the same folder for
the full review, the two reference photos
(`tra_halmashauri.jpeg` = our printed receipt,
`tra2.jpeg` = a real council receipt), and the reasoning behind
every decision below.

## Project context

- Flutter 3.50.1 / Dart 3.14.0. Android-first, local-only, SQLite +
  Drift, Riverpod, GoRouter, EN/SW. `flutter analyze` is 0 issues
  and `flutter test` is 160/160 on the current v1 — keep both green.
- The client printed a real Halmashauri receipt on 06/12/2026
  (Mahindi, 2,000 TZS, QR, MWISHO footer), so Bluetooth pairing and
  ESC/POS printing are PROVEN on the real printer. Do not change the
  printer connection code or the Bluetooth flow.
- The Halmashauri template is `STAKABADHI YA MALIPO`: business name,
  title, Na. (UUID v4 per sale), Kumb. Na. (fixed prefix
  `MC135356202300026202425` + 10-digit sequential suffix, 33 chars),
  Tarehe `DD/MM/YYYY HH:MM:SS`, Maelezo / Kiasi (TZS), the
  Number | Kiwango | Kiasi table, JUMLA, Mpokea Fedha, Mlipaji,
  genuine QR (`KUMB:|TAREHE:|MUDA:|NA:|JUMLA:`), `*** MWISHO WA
  STAKABADHI ***`. No VAT/discount rows, no Code 128 barcode, no
  fiscal data, no verification claim.
- The template is frozen per sale: a sale renders with its stored
  `receiptTemplate`, falling back to the business template only when
  the sale has none. The v3→v4 migration froze 'standard' on every
  pre-v4 sale. NEVER change a historical receipt by changing a later
  setting — the same rule applies to styles (below).
- Current styling is hardcoded in exactly two places:
  - `lib/core/services/escpos_receipt.dart` —
    `_buildHalmashauriEscPosReceipt`. Star line is `'*' * width`
    (32 chars on 58mm, 48 on 80mm). Bold is hardcoded on business
    name, title, VOIDED, footer. No size control. Na./Kumb. Na. are
    left-aligned via `pairWrapped`.
  - `lib/core/services/pdf_service.dart` — `_halmashauriContent`.
    One mono size for the whole receipt (8pt thermal, 11pt A4),
    JetBrains Mono regular/bold only. Star line is `'*' * wrapChars`
    (capped at 48). No dotted line, no amount in words, no slashed
    zero.
- Thermal printing uses `pos_universal_printer` 0.2.11 (pub.dev).
  Its `EscPosBuilder.text()` supports ONLY `bold` and `align` —
  there is no text-size and no font selection in the builder
  (methods: init / text / setAlign / feed / cut / barcode / qrCode /
  raster; no GS ! character-size command). Do not assume otherwise.
- The print flow already has a preview (receipt detail screen +
  PDF preview screen, thermal preview with zoom). Hang the style
  editor off that existing preview.
- Never modify the working Android/Gradle settings (AGP 9.3.1,
  Kotlin 2.4.20, Gradle wrapper 9.5.0, Java 21) and never change
  the local printer plugin's build script. Do not touch the QR
  payload, the Kumb. Na. rule, or the frozen-template logic except
  as described below.

## What to build

### 1. Style model + migration v6
- New model `ReceiptStyle`: a map of section -> settings, stored
  as JSON. Sections (Halmashauri): `businessName`, `title`,
  `reference` (Na./Kumb. Na.), `date` (Tarehe), `voided`,
  `separator` (star lines), `itemsHeader` (Maelezo/Kiasi),
  `maelezoDivider` (dotted line under Maelezo), `itemRows`,
  `numbers` (Kiwango/Kiasi/JUMLA values), `total` (JUMLA line),
  `parties` (Mpokea Fedha/Mlipaji), `qr`, `footer` (MWISHO).
- Settings per section: `font` (`mono` = JetBrains Mono, `sans` =
  Inter — PDF only; thermal uses the printer font),
  `size` (pt for PDF; thermal maps to GS ! steps),
  `bold` (bool), `align` (left/centre/right).
- Section-specific settings:
  - `separator`: `char` ('*', '-', '=', '.'), `count` (number of
    characters, e.g. 38 or 41; 0 = full paper width), `bold`.
  - `maelezoDivider`: `style` (none/dotted/dashed/solid),
    `char`, `count`, `bold`.
  - `numbers`: `slashedZero` (bool).
  - `total`: `amountInWords` (bool, default off).
- Store the style JSON on the business (new column, e.g.
  `receiptStyleJson`) AND freeze it on the sale (new column
  `receiptStyleJson` on sales). Migration v6: add both columns,
  backfill the business column with the DEFAULT style (the current
  hardcoded look), backfill sales with NULL (NULL = fall back to
  the business style at render time, exactly like the template
  fallback). Defaults must reproduce the current output exactly —
  nothing changes for the client until he edits a style.
- Add a "Reset to default" that restores the default style.

### 2. Renderers read the style
- `pdf_service.dart` (`_halmashauriContent`): apply EVERYTHING —
  font, size, bold, align, star count/char, dotted line under
  Maelezo, slashed zero (render a zero with a slash; use a font
  variant or draw the slash — do not fake it with a different
  character), amount in words on the JUMLA line when the toggle is
  on (English words, e.g. `668,000 (SIX HUNDRED SIXTY-EIGHT
  THOUSAND)`), centred reference block when `reference.align` is
  centre (label on its own line, value centred below it, like
  tra2).
- `escpos_receipt.dart` (`_buildHalmashauriEscPosReceipt`): apply
  bold, align, star count/char, dotted line, and the centred
  reference block. Font and slashed zero are recorded in the model
  but the thermal path renders with the printer font — do not
  pretend otherwise in code or UI.
- The on-screen receipt detail preview renders with the same style
  so what he sees is what prints.
- Keep the default output byte-identical to today until a style is
  edited (prove it with a test: default style renders the same
  lines as the current hardcoded layout).

### 3. Thermal size — GS ! extension (the one printer-layer change)
- Add character-size support to the thermal path so headings can
  be larger like tra2 (double-height / double-width / 2x2 via
  GS ! `0x1D 0x21`). The `pos_universal_printer` Dart builder has
  no size support, so fork the small Dart builder into the repo
  (copy the package, add a `size` parameter to `text()`, point
  pubspec at the local copy with a path dependency) — do NOT fork
  the Android plugin, only the Dart builder, and keep every other
  builder method unchanged. If the fork proves fragile, fall back
  to leaving thermal size at normal and note it clearly; do NOT
  silently switch the whole receipt to raster/image printing
  (that is a phase-2 decision for the client, not this build).
- Map the style `size` to GS ! steps on thermal (normal /
  double-height / double-width / 2x2). A larger heading wraps
  sooner — re-run the existing wrap logic at the effective width
  and never truncate the Kumb. Na. or the names.

### 4. Style editor screen — preview, then customize, then print
- New screen "Receipt style" (EN + SW copy), reachable two ways:
  1. Settings -> Receipt style: edits the BUSINESS default;
     future sales use it.
  2. From the receipt preview before printing ("Style" button):
     edits the style for THIS print. Saving there freezes the
     style on that sale (so a reprint uses it) and offers a toggle
     "Use as default for future receipts" (off by default).
- The screen shows a LIVE preview of the Halmashauri receipt
  (rendered from the current style + a sample sale) at the top,
  at the business's real paper width (58mm or 80mm, from the
  business setting), and the per-section controls below it: bold
  switch, size stepper, align picker, star-count stepper,
  separator-style picker, slashed-zero switch, amount-in-words
  switch. Every control updates the preview immediately. Nothing
  is saved until Save; Cancel discards.
- The UI must state plainly, next to the font and slashed-zero
  controls, that those two apply to the PDF (and the on-screen
  preview) while the thermal print uses the printer's built-in
  font. Do not promise what thermal cannot do.
- Changing the business style NEVER changes a historical receipt
  (frozen-style rule). Re-styling from the print preview updates
  ONLY that sale's frozen style (and the business default only if
  the toggle is on).

### 5. Tests and verification
- Add unit tests for: the style model (defaults, JSON round-trip,
  unknown/missing fields fall back to defaults), the star-count
  rendering (38 and 41 stars on both paper widths), the dotted
  line under Maelezo, the frozen-style rule (a sale keeps its
  frozen style after the business style changes), and the default
  output being identical to today's hardcoded layout.
- Run `flutter pub get`, `flutter analyze` (must be 0 issues),
  `flutter test` (all passing, including the new tests).
- Then build the APK on the Windows PC
  (`flutter build apk --release --split-per-abi`) and do a
  real-printer test at 58mm AND 80mm: print a Halmashauri receipt
  with a custom star count (38), a bold centred title, a dotted
  line under Maelezo, and a slashed-zero number field; check the
  stars count, the dotted line, and that the Kumb. Na. never
  wraps wrong. Also open the PDF and check the same styles there.
- Write a short summary of what changed, what the client should
  test, and any known limitations (especially anything thermal
  could not do).

## Out of scope — do not add
- No fiscal data, no verification code, no claim of fiscal
  validity, no change to the QR payload or the Kumb. Na. rule
  (fixed prefix + 10-digit counter).
- Halmashauri only. Do not change the standard receipt template.
- Do NOT change the Code 128 barcode on standard receipts to a QR
  (that is a separate, blocked item — do not bundle it here).
- No new printer plugin, no Android/Gradle changes, no USB
  printing (plan-only).
- Do not invent TRA/Halmashauri data. Star count, dotted line and
  amount in words are STYLE, not data.

## Deliverables
1. Updated Flutter source (style model, migration v6, both
   renderers, GS ! extension, editor screen, tests).
2. `flutter analyze` 0 issues, `flutter test` all passing.
3. Release APKs (split per ABI) built on the Windows PC.
4. A short summary: what changed, how the client customizes a
   style (step by step), what to test on the real printer, and
   known limitations.
