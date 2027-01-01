# Biashara POS — Architecture Map

**Status:** v1.0.5 · schema v8 · Fast Mode + preview/draft editor (tap-to-edit preview; tap-to-type focus + manual Kumb. Na. override; real preview identifiers; thermal-grid preview with font slashed zero; E1.5 text/numeric field at the top of every Muonekano section) · Flutter 3.50.1 / Dart 3.14
**Purpose:** the map every session reads first. Paths are relative to the repo root.
Update this file when a structural fact changes (new table, new renderer, new gate).

---

## 1. What it is

Offline-first point-of-sale and receipt app. Android-first, SQLite (Drift),
no backend. English + Kiswahili. The client's primary workflow is
**Halmashauri payment receipts** (`STAKABADHI YA MALIPO`) with a retail sale
flow alongside it. Business type decides which flow is primary — see §3.

---

## 2. Data layer

**Database:** `lib/core/data/app_database.dart` — `AppDatabase`, schema **v8**
(`:311`). `businesses.lastPrinterName` / `lastPrinterAddress` were added in
v8 (NULL = no saved printer). **v9 is reserved for the receipt-designer
layout freeze** (Phase 3), kept separate on purpose. Tables
(`@DriftDatabase` at `:282`):

`businesses`, `products`, `categories`, `customers`, `sales`, `sale_items`,
`templates`, `audit_logs`, `counters`, `payment_parties`.

- Money is **integer minor units** everywhere (`lib/core/utils/money.dart`).
- Receipt numbers: `YYYYMMDD-NNNN` daily serial.
- Kumb. Na.: fixed 23-char prefix + 10-digit counter (`counters.next_suffix`).
  Automatic by default; an emergency manual suffix (verify-preview tap or the
  draft editor's Kumb. Na. field, both opening `showKumbSuffixDialog`) must be
  unused across issued + voided sales and advances/leaves the counter inside
  `recordSale`'s transaction (30 Dec rule amendment, extended to the editor
  field in E1.5 without adding a free-text bypass).
- Na.: UUID v4 per sale (`receipt_format.dart:generateNaRef`).
- `sales.receiptTemplate` and `sales.receiptStyleJson` are **frozen** on each
  sale. `NULL` style is never written by normal paths (v7); `decode(null)`
  returns the shipped default.
- Migrations are **additive** (`:300-430`): `if (from < N) m.addColumn(...)` +
  backfill. Never delete rows. Every change needs a `migration_test.dart` case.
- Backups: `lib/core/services/backup_service.dart:48-62` exports business,
  products, customers, sales, saleItems, templates, auditLogs, categories,
  counters, paymentParties. Restore (`:85-94`) deletes and re-inserts all,
  including `counters` (so numbering continues).

**Style model:** `lib/core/data/receipt_style.dart` — 14 sections + optional
header block + `wordsLanguage`/`wordsInBrackets`/`wordsOverride`/`titleText`
+ `businessNameText` (optional receipt-specific business-name override,
resolved by `resolvedBusinessName`; null/blank keeps the business profile
name). Unknown/missing JSON always falls back to the shipped default. Amounts
in English and Kiswahili live here (`amountInWords`, `amountInWordsSwahili`).

**Repositories:** `lib/core/data/repositories.dart` — all DB access.
`SaleRepository.recordSale` (`:362-465`) is the only sale writer;
`PaymentPartyRepository` (`:566`) stores and suggests Mpokea/Mlipaji names;
`SaleRepository.setReceiptStyle` (`:336`) re-styles one sale.

---

## 3. Business-type branching points

Stored on `businesses.businessType` (`app_database.dart:43`); Halmashauri key
is `halmashauriBusinessType` (`lib/core/data/halmashauri.dart:15`).

| Where | What it does |
|---|---|
| `halmashauri.dart:38,60` | `effectiveBusinessTemplate`, `isHalmashauriBusiness` |
| `settings_screen.dart:294` | hides VAT/discount sections |
| `sale_screen.dart:256,366,465` | hides discount, requires Mpokea/Mlipaji |
| `repositories.dart:46,76` | registration defaults; switching type flips VAT/discount |
| `register_screen.dart:40` | fresh registration defaults Halmashauri |

There is a **central gate** now: `halmashauriModeProvider`
(`providers.dart`). Fast Mode screens read it; older call sites still call
`isHalmashauriBusiness` directly and can be migrated.

**Halmashauri Fast Mode (Phase 1+2, v1.0.3):**
- `features/halmashauri/halmashauri_home_screen.dart` — bidhaa grid on `/home`
  (search, price, print button → `/fast-print/:id`, ⋮ edit/delete, + Sajili
  bidhaa, most-used first from non-voided sales).
- `features/halmashauri/fast_print_screen.dart` ? verify sheet: kiwango,
  idadi (typeable + steppers), kiasi (+ override), editable item name
  (`fast-name-<i>`), Mpokea prefilled last-used,
  Mlipaji recent chips + search, optional "+ bidhaa", **thermal-grid live
  preview** (the ESC/POS line list: real next Kumb. Na. + receipt serial
  peeked read-only via `peekNextKumbNo()` / `nextReceiptNo()`, the sale's Na.
  generated at sheet open, greyed QR, "HAKIKI ? si risiti" label, preview-only
  80/58 mm toggle, field-target taps that focus bidhaa/party inputs, Kumb. Na.
  tap ? suffix dialog). The verify body is a `SingleChildScrollView` so all
  focus anchors stay mounted. "Receipt appearance" ? editor in draft mode,
  **printer row**, sticky Chapisha button. Saves first (draft style as
  `styleOverride`, previewed Na. as `naRefOverride`, optional manual suffix as
  `kumbSuffixOverride`), then prints. `ReceiptDraftLine`/`ReceiptDraftBinding`
  expose the verify sheet's live controllers to the draft editor
  (`draftBinding:`); the sheet snapshots and restores lines, parties and the
  manual suffix if the editor is cancelled. `kumb_suffix_dialog.dart` holds
  the shared `showKumbSuffixDialog` used by both surfaces.
- `features/settings/receipt_style_screen.dart` — live preview pinned at
  the top in all three modes (draft, Settings default, per-sale), height-
  capped on small screens and collapsible. It renders the thermal-grid
  `ThermalReceiptPreview` with a preview-only 80/58 mm
  `PreviewPaperWidthToggle` (defaults to business paper width; never writes
  `paperWidth` or the style). Tapping a printed line expands, scrolls to and
  briefly highlights its section. A heading tap expands Title and focuses
  `style-title-field`. Sections are listed in printed top-to-bottom order
  (`ReceiptStyleSection` in `receipt_style.dart`). `initialSection:` lets the
  verify sheet open the draft editor landed on the tapped region;
  each preview line is a tap target keyed `style-preview-region-<section>`
  (repeated sections: first occurrence canonical, then `-<n>`). Per-sale mode
  loads the ACTUAL sale (`buildReceipt` + `Receipt.copyWith(style:)`); draft
  mode uses `previewBuilder` and starts from `initialStyle` (the sheet's
  current `_draftStyle`); Settings default keeps the canned sample. In draft
  mode each relevant section gets a live text/numeric field at its top bound
  to the verify-sheet draft controllers: business name (`businessNameText`),
  title, read-only Kumb. Na. suffix opening `showKumbSuffixDialog`, item
  names, qty/rate/amount (JUMLA recomputes), receiver/payer, and the existing
  amount-in-words override. Separator, divider and QR get no fake field, and
  Na./Tarehe/receipt serial/QR stay automatic and non-typeable. Without a
  `draftBinding` (Settings default, saved-sale re-style) those sale-only
  fields are omitted so historical data stays frozen.
- `features/receipts/thermal_receipt_preview.dart` — `ThermalReceiptPreview`
  renders `buildHalmashauriThermalLines` as monospace lines at the exact
  chars-per-line of the paper (48 @ 80 mm, 32 @ 58 mm), greyed QR
  placeholder in preview mode, greyed/real QR otherwise. Every line uses
  `TextScaler.noScaling` inside a `FittedBox(scaleDown)` aligned to the
  line's alignment, so a full-width row never clips off the right edge at
  any phone font scale. When `style.slashedZero` is on it applies the
  font's own `FontFeature.slashedZero()` to amount lines only (numbers
  values row + JUMLA line, like the Risiti card `_numericStyle`); Kumb.
  Na. / Na. / Tarehe stay plain. The Maelezo divider line is centred on
  the paper width; `triple()` keeps a 3-space gap before the Kiasi column
  at both widths. Optional `onTargetTap` field targets (Kumb., parties, item
  name, and the three numbers-row value zones) power the verify sheet's
  tap-to-type behaviour; `onSectionTap` remains the editor/section fallback.
- `app_shell.dart` — 3 tabs for Halmashauri (`/home`, `/receipts`,
  `/settings`); `app_router.dart` redirects `/sale` and `/receipt-success`
  to `/home` **after** the PIN gate.

---

## 4. Routing and navigation

`lib/core/routing/app_router.dart` — `routerProvider` (`GoRouter`), PIN-gate
redirect at `:38-93`. `ShellRoute` (`:122-139`) wraps
`/home /sale /products /receipts /reports /settings`.

`lib/core/widgets/app_shell.dart` — `_tabs` (`:19`) defines the six bottom
destinations (`:40-68`); the shell is hard-wired to those six.

Hard-coded jumps worth knowing before changing tabs:
- `dashboard_screen.dart:95` → `/sale`
- `receipts_screen.dart:63` → `/sale` (empty state)
- `receipt_success_screen.dart:174` → `/sale` (new sale again)
- `sale_screen.dart:636` → `/receipt-success?sale=..&celebrate=1`
- `create_pin_screen.dart:129`, `recovery_setup_screen.dart:68` → `/home`

Other routes of interest: `/settings/printer`, `/settings/backup`,
`/settings/receipt-style`, `/receipts/:id/style`, `/products/add`,
`/products/:id/edit`, `/receipts/:id/pdf`.

---

## 5. Sale flow

`lib/features/sale/sale_screen.dart` — three steps (`:79-81`):
`SaleStep.cart → checkout → payment`. Cart adds products; checkout has
customer + discount; payment (`:454`) has Mpokea/Mlipaji, method chips,
tendered/change and **Kiasi kilichopokelewa**.

State: `SaleDraft` / `SaleNotifier` in `lib/core/providers/providers.dart`
(`:590-815`). `completeSale()` (`:771`) validates tendered ≥ total and the
Halmashauri party names, then calls `recordSale`.

**`recordSale` (`repositories.dart`)** ? one transaction:
1. `receiptNo` via `_nextReceiptNoFor`
2. `kumbNo` ? automatic via `_nextKumbNo` (reads + increments the single
   `counters` row inside the transaction; rollback rolls the counter back),
   or emergency manual via `_applyManualKumbNo` (verify-preview tap only):
   the suffix must be unused across issued + voided sales (else
   `KumbNoInUseException`), and the counter advances past only when the
   manual value is >= the next automatic value (gap-fill leaves it unchanged).
   `peekNextKumbNo()` is the read-only preview peek (never mutates).
3. `naRef` = `naRefOverride` when supplied (Fast Mode verify sheet generates
   it at sheet open so previewed Na. == saved Na.), else `generateNaRef()`
4. template frozen, style frozen
5. insert sale, sale items, audit log, save party names

`paymentMethod` and `amountTenderedMinor` are **NOT NULL**. `customerId` is
nullable. `voidSale` (`:501`) sets `status='voided'` and never deletes, so
numbers are never reused.

---

## 6. Receipt rendering and style resolution

Three renderers, same `Receipt` DTO (`lib/core/data/receipt.dart`):

| Surface | File |
|---|---|
| Thermal ESC/POS | `lib/core/services/escpos_receipt.dart` — `buildEscPosReceipt` (`:42`), Halmashauri line builder `buildHalmashauriThermalLines` + writer; `ThermalReceiptPreview` consumes the same lines |
| PDF (A4 / 58 / 80) | `lib/core/services/pdf_service.dart` — `_halmashauriContent` (`:246`) |
| On-screen card | `lib/features/receipts/receipt_detail_screen.dart` — `HalmashauriReceiptCard` (`:472`) |
| Thermal-grid preview | `lib/features/receipts/thermal_receipt_preview.dart` — `ThermalReceiptPreview`, `PreviewPaperWidthToggle` |

**Thermal layout single source:** `escpos_receipt.dart`
`buildHalmashauriThermalLines(receipt, paperWidthMm:)` returns
`ThermalLine`s (text, `ReceiptStyleSection`, align, bold, size, isQr);
`buildEscPosReceipt` writes them as ESC/POS and the preview renders the same
list — never duplicate the thermal layout in the preview.

**Style resolution is frozen-sale-only:** `receipt.dart:182`
`ReceiptStyle.decode(sale.receiptStyleJson)`. There is deliberately no
`?? business.receiptStyleJson` in any read path. The business style is read
only by the editor and by `recordSale` when freezing. The editor is
`lib/features/settings/receipt_style_screen.dart`.

Default style: 38-char separator (capped 32 at 58 mm / 48 at 80 mm);
`STAKABADHI YA MALIPO`; mono; no divider; slashed zero off; words off
(English, brackets on); header block off.

---

## 7. Printing path

`PrinterDriver` (`lib/core/services/printer_driver.dart`): `NormalPrinter`
overrides `discoverPrinters`, `connect`, `printReceipt`, `testPrint`,
`fontTestPrint` (font A + font B diagnostic). `FiscalPrinter` is a phase-2
stub. `PosUniversalPrinterAdapter`
(`lib/core/services/pos_printer_adapter.dart`) wraps the plugin.

- Bluetooth Classic (SPP) only in-app; TCP 9100 exists in the plugin but is
  not exposed; USB is plan-only (`usb-otg-printer-plan.md`).
- **ESC/POS seam:** the hosted builder has no size API. `GS !`
  (`1D 21 nn`) is appended via `b.raster([...])`, which in the plugin is
  literally `_bytes.addAll(...)` — unwrapped, proven by
  `test/receipt_style_render_test.dart`. Same seam is used for `ESC M`
  (font B) and the pre-QR `GS ! 0` reset.
- QR: `b.qrCode(payload)` — model 2, ECC M, module size 4 (fixed).
- Thermal state: `PrinterNotifier` (`providers.dart`) now persists the last
  printer (`businesses.lastPrinter*`, written on a successful connect) and
  `printWithReconnect()` auto-connects from it on Fast Mode print
  (`PrintAttempt.printed / needsPrinter / failed`). Disconnected print with
  no saved printer → picker fallback; the sale is already saved.
- `SaleLineInput.lineTotalOverrideMinor` lets Fast Mode’s kiasi override
  become the stored line total; JUMLA sums it.
- Paper width: `businesses.paperWidth` (default 80), used by the driver and
  the PDF preview.

---

## 8. Providers (`lib/core/providers/providers.dart`)

One file. Infrastructure providers (`databaseProvider`, repositories,
`currentBusinessProvider`), theme/locale, auth, printer state machine,
`productsSearchProvider`/`productsProvider`/`lowStockProductsProvider`,
`dashboardStatsProvider` (`:463`), `reportsProvider` (`:524`),
`SaleDraft`/`SaleNotifier` (`:590-815`), `receiptProvider`.

---

## 9. Test map (275 tests)

| Area | File(s) |
|---|---|
| Style model / JSON / words | `test/receipt_style_test.dart` |
| Frozen-style rule (v7) | `test/receipt_style_freeze_test.dart` |
| Renderers, GS ! bytes, title, words, font test, PDF slashed zero | `test/receipt_style_render_test.dart` |
| Editor save/cancel/per-sale/reset, sticky live preview, tap-to-section, section order, business-name field, no fake fields | `test/receipt_style_editor_test.dart` |
| Fast Mode: shell gating, verify sheet, preview, tap-to-type focus, Kumb. Na. override, draft editor + bound text/numeric fields, region tap | `test/fast_mode_test.dart` |
| Migrations v1→v8 | `test/migration_test.dart` |
| Thermal receipt text / QR / barcode, Kumb. Na. peek + Na. override | `test/escpos_receipt_test.dart`, `test/halmashauri_receipt_test.dart` |
| Thermal-grid preview: golden lines vs ESC/POS, 80/58 widths, tags, toggle | `test/thermal_preview_test.dart` |
| PDF / fonts | `test/pdf_receipt_test.dart`, `test/pdf_fonts_test.dart` |
| Printer service/state | `test/printer_service_test.dart` |
| Sale flow + nav + non-regression | `test/widget_test.dart`, `test/sell_overflow_test.dart`, `test/remove_demo_data_test.dart`, `test/settings_discount_test.dart`, `test/dashboard_currency_test.dart` |
| Overflows | `test/onboarding_overflow_test.dart`, `test/printer_settings_overflow_test.dart` |

Run: `flutter analyze` (0 issues) · `flutter test` (275).

---

## 10. Traps to remember

- Never write `NULL` into `sales.receiptStyleJson`; never fall back to the
  **live** business style at read time. History is frozen (v6→v7 lesson).
- Counter generation and sale insert must stay in **one** transaction.
- Preview identifiers (28 Dec rule amendment): the verify-sheet/draft preview
  **peeks** the next Kumb. Na. (`peekNextKumbNo`) and receipt serial
  (`nextReceiptNo`) read-only and shows the Na. generated at sheet open
  (`recordSale(naRefOverride:)` stores it verbatim). A preview must NEVER
  advance or insert a counter row. The greyed QR and the "HAKIKI ? si risiti"
  / "Preview ? not a receipt" label stay.
- Kumb. Na. manual override (30 Dec rule amendment, editor field added in
  E1.5): automatic remains the default; only the verify-preview Kumb. Na. tap
  or the draft editor's read-only Kumb. Na. field opens the shared
  `showKumbSuffixDialog` (fixed prefix, unused suffix across issued + voided
  sales, confirmation dialog). The editor field has no free-text bypass.
  Counter advance/leave happens inside `recordSale`'s transaction; the final
  value is stored on the sale and used by QR/reprint. Saved receipts stay
  immutable and Na. stays automatic.
- Thermal layout has ONE source: `buildHalmashauriThermalLines`. The ESC/POS
  writer and `ThermalReceiptPreview` both consume it; never re-implement the
  layout in the preview. The preview-only 80/58 toggle must never write
  `businesses.paperWidth` or the saved style.
- `paymentMethod` / `amountTenderedMinor` are NOT NULL.
- Do not change AGP 9.3.1 / Kotlin 2.4.20 / Gradle 9.5.0 / Java 21 or the local
  printer plugin build.
- ARB → run `flutter gen-l10n` after every string change. Three dead keys
  remain: `styleFontNote`, `styleSlashedZeroNote`, `styleThermalNote`
  (unused in UI; scheduled for deletion).
- No client-facing technical warnings in UI (standing rule).
- `style` and `template` are frozen per sale; a business edit must never
  alter a historical receipt.
