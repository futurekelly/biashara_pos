# Biashara POS — Walkthrough

**Date:** 4 December 2026
**Build state:** v1 candidate · Android-first · offline-only (SQLite/Drift)
**Primary client use:** Halmashauri-style payment receipts (STAKABADHI YA MALIPO)
**Current release:** v1.0.6+12 (`4dd686f`) — E1 tap-to-type preview + E1.5 Muonekano text/numeric fields
**Current verification:** `flutter analyze` 0 issues · `flutter test` 275/275 passing

---

## 1. Where the project stands

Biashara POS is an offline-first Flutter POS/receipt app for a Tanzanian
business. There is no backend, no account and no cloud dependency. The client
primarily uses it for **Halmashauri (council) payment receipts**, though the
regular retail sale flow still exists.

The app is already built through Stage 2 (Halmashauri-first) and includes:

- Full sale flow: products, cart, discount (hidden for Halmashauri), customer,
  payment, receipt success.
- Halmashauri receipts: `Na.` UUID v4, `Kumb. Na.` (fixed prefix + 10-digit
  counter), DHH/MM/YYYY HH:MM:SS dates, Maelezo/Kiasi, JUMLA, Mpokea Fedha +
  Mlipaji, genuine QR payload, frozen template per sale.
- Thermal 58 mm / 80 mm and A4 PDF receipts, Bluetooth printing, reprint, void,
  share/download.
- Products, customers, categories, receipts, reports (7/30/90 days), settings,
  printer settings, backup/restore/CSV.
- PIN + recovery code + biometrics, onboarding (welcome, register, create PIN,
  loading).
- Database schema **v8** with migrations and demo-data isolation.

### Working build configuration (must be preserved)

| Component | Version / setting |
|---|---|
| Flutter / Dart | 3.50.1 / 3.14.0 (per README) |
| Android Gradle Plugin | 9.3.1 |
| Kotlin | 2.4.20 |
| Gradle wrapper | 9.5.0 |
| Java | 21 (app compiles with Java 17 compatibility) |
| Printer plugin | local fork `packages/pos_universal_printer_android` + `dependency_overrides` |

Do **not** downgrade Gradle/Kotlin or replace the local printer plugin.

---

## 2. This session — what was done

### 2.1 Source backup

A full source backup was created before any edit:

- **File:** `C:\Users\FutureTech\biashara-pos-BACKUP-2026-12-04.zip`
- **Size:** 1,697,785 bytes (~1.62 MB)
- **Excluded:** `build/`, `.dart_tool/`, `.gradle/`, `.idea/`
- **Staging copy:** `C:\Users\FutureTech\bpos-backup-stage` (safe to delete)

A second snapshot, `biashara-pos-BACKUP-2026-12-04-postC.zip` (1,712,732
bytes), was created after Feature C and before the final four packages.

Important: the release APK on the Desktop is **not** a source backup. This ZIP
is the rollback point.

### 2.2 Baseline verification (before changes)

| Command | Result |
|---|---|
| `flutter analyze` | No issues found |
| `flutter test` | 149/149 passed |

### 2.3 Feature A — Interactive welcome guide (handoff item 8)

The old welcome screen displayed a fake receipt (“Isinya Feeds 90kg”,
“Mchele 5kg”, `TSH 19,234`) and had no guide or progress. It was replaced with
a five-page, receipt-focused onboarding carousel.

**Pages (EN / SW):**

| # | English | Kiswahili |
|---|---|---|
| 1 | Welcome to BPOS | Karibu kwenye BPOS |
| 2 | Print receipts fast | Chapisha risiti kwa haraka |
| 3 | Record every sale easily | Rekodi kila mauzo kwa urahisi |
| 4 | Share, reprint, keep | Shiriki, chapisha tena, hifadhi |
| 5 | Your data stays yours | Data yako inabaki kwako |

**Behavior**

- Swipe or tap **Next** to move through the pages.
- Five progress dots, with a localized accessibility label (“Page x of 5”).
- **Skip** jumps to business setup from any page.
- The final CTA changes to **Start using BPOS** and opens `/register`.
- **Restore from backup** remains available on every page, so an existing user
  is never trapped in the guide.
- System back returns to the previous page; from page 1 it exits normally.
- Page transitions are instant when **Reduce animations** is on.
- Each page scrolls independently, so long Swahili copy and large text scaling
  cannot overflow.
- The English/Swahili chips and the existing design system were preserved:
  `GlassHeroCard`, `GradientButton`, `ChoiceChip`, Inter, navy/emerald tokens.

**PIN stays optional.** Create PIN keeps its existing “Skip for now”, and a PIN
can still be added later in Settings → Security. No PIN step was added to the
guide (this intentionally relaxes the handoff’s “Welcome → Register → Create
PIN” progress wording, per the owner’s decision).

**Files changed / added**

| File | Change |
|---|---|
| `lib/features/onboarding/welcome_screen.dart` | Rewritten as a five-page `PageView` guide |
| `lib/core/widgets/onboarding_progress.dart` | New `OnboardingDots` widget |
| `lib/l10n/app_en.arb` | Guide copy + updated welcome title/subtitle/CTA |
| `lib/l10n/app_sw.arb` | Swahili guide copy |
| `lib/l10n/app_localizations*.dart` | Regenerated with `flutter gen-l10n` |
| `test/widget_test.dart` | Updated welcome assertions; added paging, Skip, SW tests |
| `test/onboarding_overflow_test.dart` | New 360×800 overflow test (EN + SW, all pages) |

**Not touched:** database/schema, routing, receipt engine, Halmashauri rules,
Android Gradle, printer plugin, backup service.

### 2.4 Verification after Feature A

| Check | Result |
|---|---|
| `flutter gen-l10n` | Completed, no ARB errors |
| `flutter analyze` | No issues found |
| `flutter test` | **160/160 passed** (149 baseline + 11 new) |
| Emulator smoke check | Owner confirmed the updated guide looks good |

The 11 new tests cover:

1. Five-page navigation to the final CTA.
2. Skip opening business setup.
3. Swahili copy (`Karibu kwenye BPOS`, `Endelea`, `Ruka`).
4. No overflow at 360×800 in English.
5. No overflow at 360×800 in Swahili.
6. Celebration appears when `celebrate=1` is present.
7. No celebration when opening a receipt without the flag.
8. Reduce Animations suppresses the celebration.
9. Wide-screen thermal preview caps (300/414).
10. Swahili bottom-nav labels fit at 360×800.
11. Swahili success actions fit at 360×800.

### 2.5 Feature C — Successful-sale celebration (handoff item 9)

Implemented 4 December 2026.

- `lib/features/sale/sale_celebration.dart` — pure-Flutter particle burst and
  a drawn check (one `AnimationController`, two `CustomPainter`s). No Lottie or
  confetti package, no assets, no build changes.
- `receipt_success_screen.dart` — renders the celebration only when the
  `celebrate` flag is set; otherwise keeps the previous static/scale-pop check.
- Both the app's **Reduce animations** setting and Android's system animation
  setting suppress the burst.
- `app_router.dart` reads `celebrate=1`; `sale_screen.dart` adds it only after
  `completeSale()` returns a saved sale. Opening an old receipt never
  celebrates.
- `test/receipt_success_celebration_test.dart` covers all three paths.

The Desktop APK `biashara-pos-FeatureA-2026-12-04-release.apk` was built
**before** Feature C. Rebuild it later if a post-C binary backup is wanted.

### 2.6 Final four packages (4 December 2026)

**Thermal preview zoom.** `receipt_pdf_preview_screen.dart` now caps the
58 mm preview at 300 px and 80 mm at 414 px (was 244/336), preserving the
80:58 ratio on wide screens; PDF and print dimensions are untouched. The
preview tests were updated and a 500 px wide-screen assertion added.

**Day 4 quick wins.** PIN-disable confirmation copy, localized "Try again",
localized "Phase 2" chip, localized bottom navigation (EN/SW, verified at
360×800), responsive success actions in Swahili, localized template
recurrence + delete confirmation, honest "Export all sales (CSV)" label, and
scale-down report stat values.

Deferred by design (documented, not forgotten): amber accent contrast (a
Wonder v3 design decision), Share-vs-Download distinction, PIN attempt
limiting, and persisting the last-backup timestamp.

**App icon / logo.** Navy + emerald receipt/check mark generated for all five
legacy densities plus a 432 px adaptive foreground
(`drawable-nodpi/ic_launcher_foreground.png`,
`mipmap-anydpi-v26/ic_launcher.xml`). Launcher label changed from
`biashara_pos` to **Biashara POS**. Generator:
`tool/generate_bpos_icons.ps1` (System.Drawing, no dependencies).

**Light release build.** `flutter build apk --release --split-per-abi`:

| ABI | APK size |
|---|---|
| armeabi-v7a | 27.7 MB |
| arm64-v8a | 30.8 MB |
| x86_64 | 33.0 MB |

The x86_64 APK was installed on the Pixel emulator with `adb install -r`
(Success); the launcher icon and **Biashara POS** label were confirmed.

Previous universal APK: 83.4 MB. Release remains debug-signed (sideload).

### 2.7 Halmashauri receipt style customization (13 December 2026)

The client can now change how each section of the Halmashauri receipt looks —
never what it says. Kumb. Na., Na., Tarehe, totals, the QR payload and the
MWISHO footer are untouched by styling.

**Model and storage**
- `lib/core/data/receipt_style.dart`: `ReceiptStyle` with 14 sections
  (`businessName`, `title`, `reference`, `date`, `voided`, `separator`,
  `itemsHeader`, `maelezoDivider`, `itemRows`, `numbers`, `total`, `parties`,
  `qr`, `footer`). Per section: font (mono/sans, PDF only), size (4 thermal
  steps), bold, align. Extras: separator char/count/bold, divider
  none/dotted/dashed/solid, slashed zero, amount in words.
- JSON with a `version` key; missing/invalid fields fall back to that section's
  shipped default (a corrupt style can never break a print).
- **Schema v6**: `businesses.receiptStyleJson` and `sales.receiptStyleJson`.
  The business is backfilled with the default; sales stay `NULL` and fall back
  to the business style. A Halmashauri sale **freezes** its style at
  `recordSale`; changing the business style later never rewrites history.
- Backup/restore carries both columns.

**Renderers**
- Thermal (`escpos_receipt.dart`): bold/align per section, separator char/count,
  dividers, centred reference block, amount in words, `GS !` size bytes emitted
  through the builder's raw-byte seam. Default style emits **no** `GS !` bytes,
  so the un-customised output is byte-identical to before.
- PDF (`pdf_service.dart`): font, size, bold, align, separator, divider,
  centred reference, amount in words, and a **drawn** slashed zero (the `pdf`
  package has no font-feature support).
- On-screen card (`HalmashauriReceiptCard`): applies the same style, so the
  screen, PDF and print agree.
- Fixed defects found during the audit: clipped business name (now wrapped),
  dashed/solid dividers rendering identically (now distinct), and the
  on-screen card ignoring the style entirely.

**Editor**
- `lib/features/settings/receipt_style_screen.dart`, reachable from
  **Settings → Receipt style** (business default) and the **tune** action on a
  Halmashauri receipt (that sale only, with “use as default”).
- Live preview at the business paper width, per-section expansion tiles, reset
  to default, Save/Cancel. Font and slashed zero are labelled “PDF/on-screen
  only — thermal uses the printer's font”.

**Tests added**: style model/JSON/words (10), frozen-style rule (4), renderer
behaviour including default-byte identity (14), editor save/cancel/per-sale
(5), v5→v6 migration (1).

**Not in scope**: font/slashed zero on thermal (printer font), section labels
and column names (wording, not styling), QR payload/Kumb. Na./Na. (frozen
data), business address/phone/TIN on Halmashauri receipts (awaiting client
decision).

### 2.8 Frozen-style correction (schema v7)

A late correction exposed a real defect in the first v6 implementation: v6
backfilled the business style but left `sales.receiptStyleJson` **NULL**, and
NULL meant "fall back to the business style at render time". Editing the
business style would therefore have rewritten every historical receipt — the
same class of bug as the old v3→v4 template issue.

Fixed by:

1. v6 now backfills the **default style onto every existing sale**, not just
   the business row.
2. A **v6→v7** step re-runs that backfill, idempotently, so a device that
   already ran the buggy v6 build (the emulator) is repaired. It only touches
   NULL rows and never overwrites a frozen style.
3. `recordSale` freezes a **non-NULL** style on **every** sale, including
   standard-template sales that ignore styling.
4. Demo seed sales write an explicit default style.
5. Backup restore defaults a missing style to the shipped default, never NULL.
6. `buildReceipt` still resolves frozen style → shipped default; the business
   style is no longer a fallback that history depends on.

Tests: a v5 database migrates with every sale frozen; a backfilled sale keeps
the default after a business-style edit; new Halmashauri and standard sales
both freeze a non-NULL style.

**Verification:** `flutter analyze` 0 issues · `flutter test` **194/194**.

### 2.9 Style corrections round (14 December 2026)

Five defects reported from real use, plus the frozen-path review:

1. **Amount in words** now supports **English and Kiswahili**, a brackets
   toggle (ON `50,000 (FIFTY THOUSAND)`, OFF `50,000 FIFTY THOUSAND`), and a
   per-sale editable wording frozen on the sale. Kiswahili uses LAKI / ELFU /
   MIA grouping: 50,000 → `ELFU HAMSINI`; 668,000 → `LAKI SITA NA ELFU SITINI
   NA NANE`.
2. **Editable title** (`titleText`), printed by thermal, PDF and the on-screen
   card and frozen per sale; blank falls back to `STAKABADHI YA MALIPO`.
3. **Slashed zero in the PDF rewritten.** The old version computed the slash
   from the container, so right-aligned numbers got stray slashes and the
   columns shifted. The new one uses an exact-width box (length × 0.6 em) and
   places each slash at `index × digitWidth` from the text origin. No
   character is inserted, so text width, spacing and column alignment are
   identical to slashed-zero-off. Mono only.
4. **Default rule count is 38** for the separator and divider, capped at the
   paper width (32 at 58 mm, 48 at 80 mm) so a rule can never wrap.
5. **No technical warnings in the client UI.** The "PDF and on-screen only"
   notes were removed; fonts are labelled Typewriter/Plain with `Aa 123`
   samples. The limitation remains documented here and in code comments.

Additional changes this round:

- **`buildReceipt` no longer falls back to the business style.** The style
  resolves from the sale only; `decode(null)` returns the shipped default.
- **GS ! seam proven by test:** bytes appear unwrapped, before the text they
  size, reset after every sized section, and a reset precedes the QR. On
  58 mm, double-width is degraded to double-height so a 33-char Kumb. Na.
  never wraps to four lines.
- **Optional company header** (address, phone, TIN), default OFF, prints only
  fields that exist.
- **Printer font test** (Settings → Printer): prints digits and the sample
  amounts in font A, then font B, so the owner can see on paper whether the
  client's printer draws slashed zeros. The app cannot install a font into
  the printer, so this is the only honest answer for the hardware.
- Editor: grouped sections, consequence copy for "This receipt only" vs
  "This and future receipts", reset confirmation, and Save Undo via the
  returned previous style.

**Note for Kelvin:** the v6→v7 repair changes one receipt once — a sale
printed under the buggy v6 build renders with the default style after v7.
That is the intended repair, not a regression.

**Open:** the real 58/80 mm printer run for `GS !`, the printer-font result,
and the client's decision on the optional address/TIN block.

### 2.10 Halmashauri Fast Mode — Phase 1+2 (24 December 2026, schema v8)

Halmashauri businesses now get a smaller, faster app; standard businesses
keep the full POS untouched.

- **Central gate** `halmashauriModeProvider`; 3-tab shell (Items, Receipts,
  Settings); `/sale` and `/receipt-success` redirect to `/home` **after** the
  PIN gate. Reports tab hidden but reachable from Settings.
- **Items home** (`features/halmashauri/halmashauri_home_screen.dart`): search,
  price, print button, ⋮ edit/delete, + Register item; most-used first from
  non-voided sales, alphabetical fallback; no stock counts. Deleting a product
  with sales history is blocked (receipts are snapshots; the product is kept
  so history stays meaningful).
- **Verify & print** (`fast_print_screen.dart`): kiwango editable, idadi
  stepper, kiasi computed + overridable (override stored as the line total;
  JUMLA = sum of kiasi), Mpokea prefilled last-used (editable, mandatory),
  Mlipaji blank with recent chips + search, optional “+ item”. No cart, no
  method chips, no tendered/change: `recordSale` gets `paymentMethod: 'cash'`
  and `tendered = total`. One `_busy` guard: a double-tap never creates two
  sales; printing never creates a sale.
- **Printer memory** (v8): last printer saved on a successful connect;
  `printWithReconnect` auto-connects on print; missing/failed → sale saved,
  snackbar, picker fallback. Sale is saved first, always.
- **Settings trim** for Halmashauri: hides VAT/discount, seller-on-receipt,
  fiscal card, demo data; adds Reports tile.
- **Prefill rule updated openly:** Mpokea may prefill last-used; Mlipaji
  always blank (`halmashauri_receipt_test.dart` updated).
- **l10n:** dead keys `styleFontNote`, `styleSlashedZeroNote`,
  `styleThermalNote` removed; 20 new EN/SW keys.
- **Tests:** +17 Fast Mode tests (`test/fast_mode_test.dart`), v7→v8 migration
  test, existing 206 kept green.

**v9 is reserved for the receipt-designer layout freeze.**

**Open:** Kelvin builds the APK and validates on the emulator before the
client sees it; real-printer check of `GS !` and printer-font still pending.

### 2.11 Fast Mode Phase 2.5 — live preview + draft style editor (25 December 2026)

The verify sheet now shows a live receipt preview built from the current
draft (rate, qty, amount, receiver, payer) and a **Receipt appearance** entry
(opening the existing 14-section editor in draft mode).

- Preview uses **placeholders** for receipt number / Kumb. Na. / Na. and a
  **greyed QR**; it never reads the counter, so previewing cannot change
  numbering. Card labelled “Preview — not a receipt” / “HAKIKI — si risiti”.
  *(28 Dec 2026: superseded — see §2.13; the preview now peeks the real
  next Kumb. Na. / receipt serial read-only and shows the sale's own Na.
  The greyed QR and the “HAKIKI — si risiti” label stay.)*
- **Draft style editor**: edits a draft initialised from the business style;
  Save returns the style to the verify sheet; Cancel discards. Nothing
  persists except “this and future receipts”, which writes the business
  default on editor Save.
- **`recordSale(styleOverride:)`**: when supplied, that style is frozen on
  the sale instead of the business style. Omitted = previous behaviour
  exactly.
- **Printer row** in the verify sheet: connected printer name or “No printer”,
  tap → printer settings; test print uses the existing printer font test.
  The after-the-fact snackbar fallback stays.
- **Sticky Print button** in the bottom bar so it is always reachable.
- Tests: 7 new Phase 2.5 tests (placeholders + counter untouched; live
  preview; draft save; override frozen; use-as-default; printer row;
  recordSale override). Fast Mode file: 24 tests.

**Version:** 1.0.4+10. Schema stays v8.

---

### 2.12 Tap-to-edit preview -- Kelvin's 27 Dec item 1 (27 December 2026)

The receipt style editor now pins a live preview at the top and lets the
user tap the receipt to jump straight to the section they want to change.

- **Sticky live preview** (`receipt_style_screen.dart`): pinned above the
  scrolling section list in all three modes (Settings default, per-sale
  tune, draft from the verify sheet). It updates on every draft change,
  is height-capped (28% of screen height, 150-260 px) and can be collapsed
  to one header row ("Hide preview" / "Show preview") when it eats the
  screen on a phone.
- **Tappable regions**: `HalmashauriReceiptCard` takes an optional
  `onSectionTap`. Each region (header, business name, separator, title,
  reference, date, voided, items header, divider, item rows, numbers,
  total, parties, QR, footer) reports its `ReceiptStyleSection`
  (`receipt_style.dart`, printed top-to-bottom order). Read-only cards
  pass no callback, so their widget tree is unchanged.
- **Jump behaviour**: tapping a region expands that section's tile,
  scrolls it into view and flashes a brief highlight (about 1.4 s).
  From the verify sheet, tapping a preview region opens the draft editor
  with `initialSection:` set, landed on that section; taps on margins
  still open the editor at the top.
- **Receipt order**: editor tiles are ordered top-to-bottom like the
  printed receipt. The old "Lines" group is gone (separator sits after
  business name, divider after the Maelezo header); groups are Header,
  Reference, Items, Totals, Footer.
- **Semantics unchanged**: draft/freeze/use-as-default logic, Save/Cancel,
  per-sale freezing and the greyed QR were untouched here (the preview
  placeholder identifiers were amended on 28 Dec — see §2.13). No schema change.
- **l10n:** +3 keys EN/SW (`stylePreviewTapHint`, `stylePreviewHide`,
  `stylePreviewShow`); dead `styleGroupLayout` removed.
- **Tests:** +6 -- 5 in `receipt_style_editor_test.dart` (sticky preview +
  live update, tap-to-section scroll/expand/highlight, collapse/show,
  per-sale entry point, section-order invariant) and 1 in
  `fast_mode_test.dart` (verify-sheet region tap opens the draft editor
  landed on that section). Existing editor/Fast Mode tests now target the
  editor scroll view by key (`style-editor-scroll`).
- **Verification:** `flutter analyze` 0 issues, `flutter test` 237/237.

---

### 2.13 Preview identifiers: real peeked Kumb. Na., receipt serial and sale Na. — Kelvin's 28 Dec Commit A (28 December 2026)

Kelvin's device smoke test of item 1 found Kumb. Na. and Na. showing the
PREVIEW / HAKIKI placeholder in the verify-sheet and draft preview. The
placeholder rule from §2.11 is **amended openly** here.

- **Rule amendment:** the live preview now shows the REAL identifiers the
  sale will carry instead of the word PREVIEW / HAKIKI:
  - the **next Kumb. Na.**, peeked read-only from `counters` via
    `SaleRepository.peekNextKumbNo()` — never creates or advances the
    counter row (a fresh DB previews suffix 0);
  - the **next receipt serial** (`YYYYMMDD-NNNN`), peeked read-only via the
    existing `SaleRepository.nextReceiptNo()`;
  - the sale's **Na. UUID**, generated once when the verify sheet opens
    (`_naRef` in `fast_print_screen.dart`) and passed to `recordSale` as
    `naRefOverride:` — so **previewed Na. == saved Na.**; omitted/blank
    keeps the old generate-inside-the-transaction path for every other
    caller.
  - **Unchanged safety markers:** the QR stays greyed (`preview: true`) and
    the card stays labelled “Preview — not a receipt” / “HAKIKI — si risiti”.
    Previewing still never consumes the Kumb. Na. counter or receipt serial.
- **Per-sale editor preview loads the actual sale:**
  `ReceiptStyleScreen(saleId:)` now builds the real receipt
  (`buildReceipt`, via `Receipt.copyWith(style:)`) and applies the draft
  style on top, instead of the canned `Mahindi` sample. The Settings
  default (`/settings/receipt-style`) keeps the sample.
- **l10n:** dead `fastPreviewPlaceholder` key removed (EN + SW); the
  HAKIKI label key stays.
- **Tests:** +3 — `fast_mode_test.dart` placeholder test replaced with
  “preview shows the next real identifiers without consuming the counter”
  (real Kumb. Na. + UUID + receipt serial + saved Na. == previewed Na.);
  `halmashauri_receipt_test.dart` +2 (`peekNextKumbNo` read-only predictor;
  `recordSale(naRefOverride:)` verbatim/blank fallback);
  `receipt_style_editor_test.dart` +1 (per-sale editor preview shows the
  actual sale's data and still updates live). Suite: 240 tests.
- **Not in this commit:** the thermal-look preview and the 80/58 mm preview
  option (Kelvin's 28 Dec items 2 and 3) stay open for the next commits.
- **Verification:** `flutter analyze` 0 issues, `flutter test` 240/240.

---

### 2.14 Thermal-grid live preview + preview-only 80/58 toggle — 28 Dec Commit B (29 December 2026)

The style editor's live preview (Settings default, per-sale tune, draft from
the verify sheet) and the verify-sheet preview now render the **thermal
grid** — the exact character lines the ESC/POS printer receives — instead of
the document-style card.

- **Single source of truth:** `escpos_receipt.dart` now exposes a pure
  `buildHalmashauriThermalLines(receipt, paperWidthMm:)` returning
  `ThermalLine`s tagged with `ReceiptStyleSection` (text, section, align,
  bold, size, isQr). `buildEscPosReceipt` writes those lines as ESC/POS
  commands and `ThermalReceiptPreview` renders the same list, so preview and
  paper cannot diverge. Default-style ESC/POS output stays byte-identical
  (golden line-list test).
- **Thermal grid preview** (`lib/features/receipts/thermal_receipt_preview.dart`):
  monospace (JetBrains Mono) at the paper's exact characters per line —
  48 at 80 mm, 32 at 58 mm — with star separator lines capped to the paper
  width, the dotted/dashed/solid Maelezo divider, real
  Number | Kiwango | Kiasi columns, wrapping, JUMLA (+ amount in words),
  parties, footer, and a greyed QR placeholder in preview mode.
- **Tap-to-edit preserved:** each printed line is a tap target tagged by its
  `ReceiptStyleSection`; repeated sections (the separator rule prints four
  times) carry the canonical key `style-preview-region-<section>` on the
  first occurrence and `style-preview-region-<section>-<n>` after that.
  Tapping jumps/expands/highlights the editor section; from the verify sheet
  it opens the draft editor landed on that section.
- **Preview-only 80/58 toggle** (`PreviewPaperWidthToggle`): segmented
  control in the editor preview panel and under the verify-sheet preview,
  defaulting to the business paper width. Toggling redraws the preview
  (`paperWidthMm` 58 or 80) only — it never writes `businesses.paperWidth`,
  the draft style or the saved style.
- **l10n:** no new keys — reuses `paper58` / `paper80` / `paperWidth`.
- **Tests:** +10 — `test/thermal_preview_test.dart` (9: golden line list vs
  ESC/POS emitted text at 80 and 58 mm; default 80 mm golden lines, tags and
  48-char columns; 58 mm caps/wrapping; divider + separator styles; JUMLA
  words; widget monospace metrics both widths; tap tags + unique repeated
  keys + greyed QR; editor toggle default + preview-only; 58 mm business
  default) and 1 in `fast_mode_test.dart` (verify-sheet toggle preview-only).
  Suite: 250 tests.
- **Not in this commit:** the 27 Dec items 2 (paired Bluetooth devices
  sheet) and 3 (crossed zero) remain open.
- **Verification:** `flutter analyze` 0 issues, `flutter test` 250/250.

---

### 2.15 Thermal preview fixes from Kelvin's device test — 28 Dec Commit C (29 December 2026)

Three fixes from the 29 Dec device smoke test of Commit B:

- **Column gap:** `triple()` in the shared line builder now puts a
  **3-space gap** before the right-aligned Kiasi column (was 1 space), at
  both widths (48 cols @ 80 mm, 32 @ 58 mm). Preview and print share the
  same rows, so both get the wider spacing.
- **Centred divider:** the Maelezo divider line (`dividerText`) is now
  **centred on the paper width** (`ReceiptAlign.center`) at 80 mm and
  58 mm — dashed (vistari), dotted and solid all sit centred under the
  header instead of hugging the left edge. Shared line builder, so the
  ESC/POS writer and the preview both centre it.
- **Crossed zero in the thermal preview (CORRECTED 30 Dec — see §2.16):**
  the Commit C version hand-painted a diagonal stroke with a
  `CustomPainter` over the text; that looked like a forged backslash in the
  wrong direction. The preview now uses the font's own slashed-zero glyph
  (`FontFeature.slashedZero()`) on amount lines only (the Kiwango/Kiasi
  values row and the JUMLA line); Kumb. Na., Na., Tarehe and all other
  lines stay plain.
- **Not changed:** the thermal preview is NOT replaced by the PDF
  preview; the "Pakua" (download PDF) path stays the way to check print
  alignment.
- **Tests:** +4 in `test/thermal_preview_test.dart` (exact Kiwango/Kiasi
  rows at 80 and 58 mm; divider centred at 80 and 58 mm with exact
  content; widget: dashed divider renders `TextAlign.center`; widget:
  slashed-zero on/off, amount lines only, Kumb. Na./Na./Tarehe plain).
  Golden line-list test updated for the new spacing. Suite: 254.
- **Verification:** `flutter analyze` 0 issues, `flutter test` 254/254.

---

### 2.16 Thermal preview: natural crossed zero + aligned columns — Kelvin's device test fix (30 December 2026)

Second device pass on the thermal-grid preview found two remaining defects:

- **Crossed zero looked forged:** §2.15 painted a diagonal stroke in a
  `CustomPainter` (top-right → bottom-left). The preview now applies the
  font's own `FontFeature.slashedZero()` to the amount lines (the
  Kiwango/Kiasi values row and the JUMLA line) — exactly what the Risiti
  card's `_numericStyle` does — so the crossed zero is the natural glyph,
  the same as the Risiti page and Pakua. Kumb. Na./Na./Tarehe stay plain.
  The painter is deleted.
- **Kiwango/Kiasi misaligned and clipped off-screen:** lines were laid out
  at a fixed 48-column monospace size computed from a 0.6 em advance and
  ignored the phone's font scale, so the right-hand columns ran past the
  card edge. Every line is now rendered with `TextScaler.noScaling` inside
  a `FittedBox(fit: BoxFit.scaleDown)` aligned to the line's own
  alignment — the full 48-column row (and 32 at 58 mm) fits inside the
  paper width at any font scale, with the columns in the same positions
  as the printed line (3-space Kiwango/Kiasi gap, centred divider).
- **Tests:** the slashed-zero widget test now asserts the
  `FontFeature.slashedZero()` feature on amount lines only (and its
  absence on Kumb. Na./Na./Tarehe), and checks every text line stays
  inside the preview bounds at font scales 1.0 / 1.5 / 2.0. Suite: 254.
- **Verification:** `flutter analyze` 0 issues, `flutter test` 254/254.
- **Version:** **1.0.5+11** (bumped for the v1.0.5 client release; schema
  stays v8). Open after this: the PDF thermal look (Risiti → thermal 58/80)
  still shows the crossed zero in the inverted/backslash direction — to fix
  after the client's review (27 Dec item 3).

---

### 2.17 Tap-to-type preview + emergency Kumb. Na. override (30 December 2026)

- **Verify-sheet preview taps focus inputs:** tapping Idadi / Kiwango / Kiasi
  focuses the matching bidhaa field; Mpokea/Mlipaji focus their inputs; bidhaa
  focuses its rate field. Idadi is directly typeable beside the steppers.
- **Style-editor heading tap:** expands Title, scrolls it into view and
  focuses `style-title-field`; typing updates the live preview.
- **Kumb. Na. rule amended openly:** automatic remains the default; manual
  suffix edit is reachable only by tapping the Kumb. Na. line in the verify
  preview. Prefix is fixed; suffix must be unused across issued and voided
  sales or saving is blocked with plain EN/SW copy; a free value requires a
  confirmation dialog. Inside `recordSale`'s transaction the counter advances
  past a manual value that is >= the next automatic value, while a gap-fill
  below the counter leaves it unchanged. The final Kumb. Na. is stored on the
  sale and used by the QR payload and reprints. Saved receipts are never
  editable; Na. stays automatic.
- **PDF slashed-zero:** `section(...)` now has the same zero-free guard as
  `tableRow`; zero-free numeric content stays byte-identical to
  `slashedZero: false` (test normalizes only volatile `/CreationDate` and
  `/ID`).
- **Tests (+14 total in this commit):** `halmashauri_receipt_test.dart` +5
  (issued/voided suffix blocked, counter jump, gap-fill, manual value in
  sale + final QR); `fast_mode_test.dart` +4 (preview tap-focus targets,
  Kumb suffix edit/save, automatic default + restore, verify heading focus);
  `receipt_style_editor_test.dart` +1 (editor heading focus);
  `thermal_preview_test.dart` +1 (field target routing; Na. stays
  section-only); `receipt_style_render_test.dart` +3 (PDF slashed-zero
  geometry, forward-slash painter, all-layout byte change; zero-free content
  stays identical after normalizing volatile `/CreationDate` and `/ID`).
  Suite: 268.
- **Verification:** `flutter analyze` 0 issues, `flutter test` 268/268.
- **Schema:** unchanged at v8.

### 2.18 Commit E1.5 - text/numeric field in every Muonekano section (31 December 2026)

- **Draft editor fields at the top of each relevant section:** the style
  editor opened from the verify sheet now binds its leading fields to the
  same draft controllers as the verify sheet, so editing either side updates
  the other and the preview live.
- **Fields covered:** Jina la biashara (`businessNameText`, receipt-style
  override), Kichwa (`titleText`, kept), Kumb. Na. suffix (read-only field
  opening the shared guarded dialog), Bidhaa/Maelezo item names,
  Kiwango/Idadi/Kiasi numeric fields (JUMLA recomputes), Mpokea
  Fedha/Mlipaji names, and the existing JUMLA amount-in-words override (kept
  visible when words are on). Separator, divider and QR get no fake
  placeholder field; Na., Tarehe, receipt serial and QR stay automatic and
  non-typeable.
- **Kumb. Na. same guarded flow as E1:** the suffix dialog moved to
  `lib/features/halmashauri/kumb_suffix_dialog.dart` (`showKumbSuffixDialog`)
  so both the verify preview and the draft editor open one dialog. Fixed
  prefix; suffix must be unused across issued and voided sales; manual values
  confirm first; `recordSale` still advances the counter past a higher manual
  suffix inside its transaction; the final value is stored and used by QR.
  No free-text bypass: the editor field is read-only and opens the dialog.
- **Business-name text override:** `ReceiptStyle.businessNameText` (optional,
  in `receiptStyleJson`, schema stays v8) resolves through
  `ReceiptStyle.resolvedBusinessName` and `buildReceipt`; frozen on the sale
  like `titleText`/`wordsOverride`. `Receipt.copyWith` accepts a
  `businessName` override for the per-sale preview. Verify-sheet item names
  are editable too (`fast-name-$i`) and share the line's controller.
- **Draft semantics unchanged:** draft editor Save still applies to this
  receipt only unless the this-and-future option is on; cancel/back restores
  the verify-sheet snapshot (lines, parties, manual suffix). Reopening the
  draft editor now starts from the current `_draftStyle` (`initialStyle`) so
  earlier section edits are not reverted to the business default. Saved
  receipts keep sale data frozen: sale-only fields appear only when a
  verify-sheet draft is bound (`draftBinding`), and Na./Tarehe/serial/QR
  remain automatic.
- **EN/SW labels:** no new ARB keys were needed; every new field reuses the
  existing localized labels (`businessNameLabel`, `kumbSuffixLabel`,
  `productLabel`, `fastQty`, `fastPrice`, `fastAmount`, `fastReceiver`,
  `fastPayer`, `styleWordsCustom`), so English and Kiswahili stay in sync.
- **Tests (+7 total in this commit):** `fast_mode_test.dart` +4 (editor text
  fields update preview live and sync the verify sheet; editor numeric
  fields recompute JUMLA and sync; editor Kumb. field blocks used/voided
  suffixes, confirms manual values and advances the counter; JUMLA words
  override updates preview and verify sheet); `receipt_style_editor_test.dart`
  +1 (settings editor business-name field persists, sale-only fields absent
  without draft binding, separator/divider/QR have no fake field);
  `receipt_style_test.dart` +1 (`businessNameText` JSON round-trip, fallback
  and clear); `receipt_style_freeze_test.dart` +1 (business-name override
  stays frozen on a historical sale). Suite: 275.
- **Verification:** `flutter analyze` 0 issues, `flutter test` 275/275.
- **Schema:** unchanged at v8.

---

## 3. Decisions locked in

- The client’s primary workflow is **Halmashauri payment receipts**, not generic
  goods retail. Onboarding copy is receipt-focused and general enough for both.
- **BPOS** is used as the short product name in the guide; the app remains
  “Biashara POS”.
- **PIN is optional** and remains settable in Settings → Security.
- Welcome guide copy is owned/reviewed by the project owner; Swahili wording can
  be adjusted without code changes beyond the ARB files.
- Missing reference documents (`flutter-handoff.md`, the style guide, hardware
  checklist, preview PDFs) are intentionally ignored for this stage.

---

## 4. What’s next (recommended order)

### 4.1 Feature C — Successful-sale celebration (done)

Implemented — see §2.5. Remaining for this item: a visual check on the
emulator (make a sale, confirm the burst + check draw) and, later, a
Reduce-Animations check on a real phone.

### 4.2 Thermal preview zoom (done)

Implemented — see §2.6. Preview caps are now 300 px (58 mm) and 414 px
(80 mm), preview-only. A tap-to-zoom/fullscreen view remains a future polish
option.

### 4.3 Day 4 quick wins — done (three items deferred)

Status: rows 1, 2, 4, 5, 6 and 7 below are implemented (row 4 was verified;
no layout change was needed). Rows 3, 8 and 9 are deferred by design.

| Priority | Issue | Location | Fix |
|---|---|---|---|
| High | Disabling PIN shows “Skip for now” as the confirmation body | `settings_screen.dart:255-260` | Proper “Turn off PIN lock?” copy in EN/SW |
| High | Bottom-nav labels, `ErrorState` “Try again”, printer “Phase 2” chip are hardcoded English | `app_shell.dart`, `common_widgets.dart:427`, `printer_settings_screen.dart:145` | Use existing `nav*`/`retry` keys; add a Phase 2 key |
| High | White text on amber accent (~2.1:1 contrast) | `app_theme.dart`, `GradientButton`, success check | Luminance-aware `onPrimary` or darker amber |
| Medium | Success action row may squeeze in Swahili on narrow phones | `receipt_success_screen.dart:128-154` | Wrap / 2×2 fallback |
| Medium | Reports CSV ignores the 7/30/90 selection — exports all sales | `reports_screen.dart:120-129`, `backup_service.dart:291-316` | Label “all sales” or add a range parameter |
| Medium | Report stat tiles truncate large totals | `reports_screen.dart:54-75` | `FittedBox` or 2-column layout |
| Medium | Templates show raw recurrence and delete without confirm | `templates_screen.dart:31-44` | Localized labels + confirm |
| Medium | “Last backup” resets to “Never” after restart | `backup_screen.dart:14-16` | Derive latest file from documents dir (no schema change) |
| Low | Share and Download open the same PDF preview | `receipt_success_screen.dart:131-144` | Rename or make actions distinct |

### 4.4 Feature B — App icon / logo (done)

Implemented — see §2.6. Navy + emerald mark, legacy and adaptive icons, and
the Biashara POS launcher label.

- Replace the default Flutter launcher icon with a navy + emerald BPOS mark.
- Generate legacy densities and an adaptive icon (`mipmap-anydpi-v26`).
- Optionally change the launcher label from `biashara_pos` to **Biashara POS**.
- Do **not** brand the receipt itself (per the client instruction).
- No new packages; icon assets are generated offline.

### 4.5 Hardware verification (owner, real device)

Step-by-step: **`day3-hardware-test-checklist.md`**.

Still required before release:

1. Full journey on a real Android phone: register → dashboard → new sale →
   payment → receipt success → receipt detail → print/share.
2. Real Bluetooth thermal printer: 58 mm and 80 mm, totals/QR correct, reprint
   from Receipt Detail.
3. Scan the printed QR and confirm Kumb. Na., date, time, Na., total.
4. Android 12+ Bluetooth permission flow (pairing, connect, “no printer” state).
5. PDF share sheet → WhatsApp, and image picking.
6. 14-character receipt-number barcode width on 58 mm paper.

### 4.6 Release + clean ZIP

Light release built — see §2.6. Remaining: install the arm64 APK on the real
phone. Final ZIP: `biashara-pos-v1-2026-12-04.zip`.

1. `flutter clean`
2. `flutter pub get`
3. `flutter gen-l10n`
4. `dart run build_runner build`
5. `flutter analyze`
6. `flutter test`
7. `flutter build apk --debug` (build-validation step)
8. Release build + report APK size
9. Export a ZIP of the whole project excluding `build/` and `.dart_tool/`

Note: the release build is currently **debug-signed** (`android/app/build.gradle.kts`),
which is fine for sideloading but not for store distribution.

---

## 5. Guardrails (never break these)

- Never fabricate TRA/fiscal data or “verified receipt” claims.
- Never change Halmashauri Stage 2 behavior: receipt numbers, `Kumb. Na.`,
  `Na.`, QR payload, frozen template, VAT/discount off for Halmashauri.
- Do not change the database schema without a migration **and** a migration test.
- Every user-visible string in both `app_en.arb` and `app_sw.arb`.
- Do not modify Android Gradle settings or the local printer-plugin setup.
- Keep a source backup before large changes.
- Verify with `flutter analyze` + `flutter test` before calling a step done.

---

## 6. How to run and verify

```sh
flutter pub get
flutter gen-l10n
dart run build_runner build
flutter analyze
flutter test
flutter run
```

The welcome guide only appears **before setup**. To see it again on an existing
emulator install, clear the app data:

- Emulator Settings → Apps → `biashara_pos` → Storage → Clear storage, or
- Android Studio Device Manager → Wipe Data.

---

## 7. Known notes / limitations

- `README.md` and `handoff-prompt.md` still describe the earlier plan; this file
  records the current state and decisions.
- Launcher icon and label are now **Biashara POS** (Feature B).
- Release signing is still the debug key.
- Light APK sizes (13 Dec, with the style editor): armeabi-v7a 27.7 MB,
  arm64-v8a 30.9 MB, x86_64 33.2 MB.
- In-app ESC/POS printing is **Bluetooth Classic only**. USB is available only
  through the Android PDF print service; TCP 9100 exists in the plugin but is
  not exposed in the app UI.
- Halmashauri receipts are **QR-only** (no Code 128 barcode). The standard
  template keeps its Code 128 barcode. Halmashauri QR size: 96 pt in PDF,
  144 px on screen; the ESC/POS printed QR remains the plugin's module size 4
  until a real printer/scanner test proves a smaller module is safe.
- USB/OTG printing is **planned, not implemented** — see
  `usb-otg-printer-plan.md`.
- Missing spec files referenced by `handoff-prompt.md` are not present in this
  folder and are intentionally out of scope for now.
- My shell tool is intermittently blocked in this environment; verification
  commands were run through the session’s `!` shell and their outputs recorded
  above.

---

## 8. Quick status

- [x] Source backup created
- [x] Baseline analyze/tests green
- [x] Feature A — welcome guide, progress, Skip, EN/SW, PIN optional
- [x] Automated tests green (275/275)
- [x] Emulator smoke check of the update
- [ ] Full manual walkthrough of all five pages / dark mode / back behavior
- [x] Feature C — celebration
- [ ] Emulator visual check of the celebration
- [x] Thermal preview zoom
- [x] Day 4 quick wins (three items deferred by design)
- [x] Feature B — icon/logo
- [ ] Hardware (phone + printer) verification
- [x] Light release build (split-per-ABI: 27.7 / 30.9 / 33.2 MB, 13 Dec)
- [x] x86_64 release installed on the Pixel emulator (icon + label confirmed)
- [ ] Install the arm64 release on the real phone
- [x] Clean ZIP export (biashara-pos-v1-2026-12-04.zip)
- [x] 27 Dec item 1 -- tap-to-edit preview (sticky preview, tappable regions, receipt-order sections)
- [x] 30 Dec -- tap-to-type preview + emergency Kumb. Na. override (rule amended)
- [x] 31 Dec -- Commit E1.5: text/numeric field at the top of every Muonekano section
