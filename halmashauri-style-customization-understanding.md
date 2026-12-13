# Halmashauri Receipt Style Customization — Understanding & Build Plan

**Date:** 13 December 2026
**Source prompt:** `halmashauri-style-customization-prompt.md`
**Status:** Plan for approval — no code changed yet

---

## 1. What I understand you want

The client printed a real Halmashauri receipt (Mahindi, 2,000 TZS, QR, MWISHO footer) at 58 mm and 80 mm — Bluetooth and ESC/POS printing are **proven**. He now wants to **customize how each section of the receipt looks** (not what it says), and choose from a style editor that previews the change before printing.

So: the receipt **content** stays legally identical (Kumb. Na., Na., Tarehe, JUMLA, QR, MWISHO). Only the **appearance** is configurable:

| Section | Configurable |
|---|---|
| `businessName` | font, size, bold, align |
| `title` (STAKABADHI YA MALIPO) | font, size, bold, align |
| `reference` (Na. / Kumb. Na.) | font, size, bold, align (incl. centred block, like the real council receipt) |
| `date` (Tarehe) | font, size, bold, align |
| `voided` | font, size, bold, align (only on voided receipts) |
| `separator` (star lines) | char `* - = .`, count (0 = full width), bold |
| `itemsHeader` (Maelezo / Kiasi) | font, size, bold, align |
| `maelezoDivider` (line under Maelezo) | none / dotted / dashed / solid, char, count, bold |
| `itemRows` | font, size, bold, align |
| `numbers` (Kiwango / Kiasi / JUMLA values) | font, size, bold, align + **slashed zero** |
| `total` (JUMLA line) | font, size, bold, align + **amount in words** (default off) |
| `parties` (Mpokea Fedha / Mlipaji) | font, size, bold, align |
| `qr` | font, size, bold, align |
| `footer` (MWISHO) | font, size, bold, align |

`font` = mono (JetBrains Mono) or sans (Inter) — **PDF only**; thermal always uses the printer's built-in font.

**Critical rule — frozen per sale.** A change to the business style never alters a historical receipt. Exactly like the existing frozen template. Defaults must reproduce today's output **byte-for-byte**, so nothing changes for the client until he edits something.

**Two entry points:** Settings → Receipt style (business default) and a **Style** button on the receipt preview (this print only, with an optional "use as default").

---

## 2. Verified facts from the current codebase

I checked these before planning; they change two of the prompt's implementation details.

| # | Fact | Evidence |
|---|---|---|
| 1 | Current star line is `'*' * width` → **32 stars on 58 mm, 48 on 80 mm** | `escpos_receipt.dart:169` |
| 2 | PDF star line is capped at 48 chars, not tied to the star count | `pdf_service.dart:308` |
| 3 | PDF has **no `fontFeatures`** — slashed zero must be **drawn**, not a font feature | `pdf 3.13.1` `text_style.dart:105` |
| 4 | The plugin can print **raw ESC/POS bytes**: `printRawAndWait(role, bytes)` | `pos_universal_printer.dart:153` |
| 5 | A full fork of the Dart builder is **not necessary** for GS ! — we can emit the size bytes ourselves and use `printRawAndWait` | facts 4 + builder is byte-only |
| 6 | Migration pattern is additive: `if (from < N) m.addColumn(...)` + backfill | `app_database.dart:302-373` |
| 7 | `Receipt` is a plain DTO built per render; frozen-style lookup fits naturally in `buildReceipt` | `receipt.dart:112-170` |
| 8 | `tra_halmashauri.jpeg` (our printed receipt) and `tra2.jpeg` (real council receipt) are now in the project root; `halmashauri-style-customization-plan.md` is still missing | `ls` on 13 Dec 2026 |

The photos are available and analysed in §2.1. The missing `-plan.md` does not
block: the prompt itself contains the full decision list.

### 2.1 What the two photos actually show

**`tra2.jpeg` — the target style (real council receipt)**

| Element | Observed |
|---|---|
| Business name | centred, bold, normal size |
| Separator | full-width `*` line (~48 chars), repeated 5× |
| Title | **STAKABADHI YA MALIPO — bold, centred, double-height** |
| `Na.` | label **centred on its own line**, bold; value **centred below, hard-wrapped mid-token across two lines** (the UUID breaks after ~38 chars) |
| `Kumb. Na.` | label centred bold on its own line; 33-char value centred below |
| `Tarehe:` | centred, normal |
| `Maelezo` | **bold, larger (double-height), left** |
| Divider under Maelezo | **dashed/dotted rule spanning the width** |
| Item header | `Sack   Kiwango   Kiasi` — the first column carries the unit of measure, not the word “Number” |
| Item values | `334.0   2,000   668,000` right-aligned under the headers |
| `JUMLA` | **bold, double-height**, `JUMLA:668,000 (SIX HUNDRED SIXTY-EIGHT THOUSAND)` wrapping to two lines, words in uppercase |
| Parties | `Mpokea Fedha:` / `Mlipaji:` left, normal |
| QR | centred, large, bare (no text under it) |
| Footer | `*** MWISHO WA STAKABADHI ***` centred |

**`tra_halmashauri.jpeg` — our current printed output**

| Element | Observed | Verdict |
|---|---|---|
| Business name | top line appears **clipped at the right paper edge** | **Bug to verify** — likely the printer fits fewer chars per line than our assumed 48, so text is cut instead of wrapped |
| Title | bold but normal height | Style delta |
| `Na.` / `Kumb. Na.` | left-aligned label+value pairs | Style delta |
| `Tarehe` | left | Style delta |
| Separator | `*` line, shorter than the real receipt | Style delta |
| Maelezo divider | none | Style delta |
| `JUMLA` | bold, normal height, no words | Style delta |
| QR | centred, scannable | OK |
| Footer | present | OK |

This confirms the prompt's feature list is exactly the visual gap: centred
reference block, double-height headings, dotted divider, amount in words,
configurable separator.

**One observation that is not a style issue:** the clipped business name on our
print suggests the effective characters-per-line is lower than 48 on that
printer. The style work must re-wrap at the *printer's real* width, and the
hardware pass must confirm it. I will not guess the value; the test will
measure it.

---

## 3. Two decisions I need from you before coding

### Decision A — thermal font size (prompt says "fork the builder")

The prompt asks to copy `pos_universal_printer` into the repo, add a `size` parameter, and add a `dependency_overrides` path. I recommend **against the fork**:

- The builder only produces bytes; the printer interprets them.
- The plugin already exposes `printRawAndWait(role, bytes)`.
- We can emit `GS !` (`1D 21 nn`) ourselves around text and keep the official builder untouched.

**Recommended:** keep `pos_universal_printer` as a hosted dependency and emit the size bytes locally. Fewer moving parts, no second fork, no risk to the proven Bluetooth flow. The prompt allows the fallback ("if the fork proves fragile") — this is cleaner than the fallback.

**Alternative:** follow the prompt literally and fork the Dart builder.

### Decision B — the reference photos (resolved)

Both photos are present and analysed in §2.1. The target is `tra2.jpeg`: bold
double-height title, centred `Na.`/`Kumb. Na.` blocks with the UUID wrapped
mid-token, double-height bold `Maelezo`, a dashed rule under it, and
double-height `JUMLA` with amount in words.

One extra item the photos revealed: our own print (`tra_halmashauri.jpeg`) shows
the business name clipped at the paper edge. I will treat that as a **wrap-width
bug to confirm on hardware**, not a style preference.

---

## 4. Proposed build plan

### Phase 0 — Baseline + backups (before any edit)

- Source ZIP: `biashara-pos-BACKUP-2026-12-13-pre-style.zip`
- Confirm `flutter analyze` 0 issues and `flutter test` 160/160 on today's code.

### Phase 1 — Style model (`lib/core/data/receipt_style.dart`)

- `ReceiptStyle` + `SectionStyle` value classes, `toJson`/`fromJson` with **strict defaults on missing/unknown fields** (`copyWith`).
- `ReceiptStyle.halmashauriDefault()` — must equal today's look exactly.
- Section enums: the fourteen Halmashauri sections listed above.
- `amountInWords(int wholeTsh)` in English (`SIX HUNDRED SIXTY-EIGHT THOUSAND`), pure Dart, unit-tested.
- JSON round-trip test + defaults test.

### Phase 2 — Database v6

- `businesses.receiptStyleJson TEXT NULL`
- `sales.receiptStyleJson TEXT NULL`
- Migration: business backfilled with the default JSON; sales stay `NULL` (= fall back to the business style).
- `recordSale` freezes the business style JSON on the new sale (same transaction as the template).
- `buildReceipt` resolves: sale style → business style → default, and exposes it on `Receipt`.
- `migration_test.dart` gains a v5→v6 case.
- **No other column changes.**

### Phase 3 — Renderers read the style

**`escpos_receipt.dart`**
- `separator`: char + count (0 = full width), bold, align.
- `maelezoDivider`: dotted/dashed/solid line under the Maelezo header.
- `reference`: centred block mode (label line, value centred below).
- bold/align per section.
- `GS !` size steps: normal (0x00), double-height (0x01), double-width (0x10), 2×2 (0x11) — emitted through `printRawAndWait`.
- Wrap logic re-run at the **effective** width when a section is double-width, so Kumb. Na. and names never truncate.
- Font and slashed zero are ignored on thermal, with a comment and UI note.

**`pdf_service.dart` (`_halmashauriContent`)**
- font (Inter/JetBrains Mono), size, bold, align for every section.
- separator char/count; `maelezoDivider`.
- slashed zero **drawn** (a `pw.CustomPaint` slash over the zero, or a small vector overlay) — not a different glyph.
- amount-in-words suffix on the JUMLA line when enabled.
- default style must produce the same visual output as today (test).

**On-screen `HalmashauriReceiptCard`**
- Same style values so the preview matches the print (font falls back to mono styling where the app has no Inter/Mono distinction in that card).

### Phase 4 — Style editor screen

`lib/features/settings/receipt_style_screen.dart`:

```
AppBar: Receipt style
├─ Live preview (Halmashauri card at real paper width 58/80)
├─ Section list (expandable)
│   ├─ font picker        [PDF only badge]
│   ├─ size stepper
│   ├─ bold switch
│   ├─ align picker
│   └─ section extras (star count/char, divider style, slashed zero,
│       amount in words)
├─ Reset to default
└─ Save / Cancel
```

- Entry 1: Settings → **Receipt style** (business default).
- Entry 2: Receipt preview → **Style** button (this sale; Save freezes on the sale; "Use as default for future receipts" off by default).
- Every control updates the preview immediately; nothing is saved until Save.
- Plain-language note next to font and slashed zero: *"PDF only — thermal printing uses the printer's built-in font."*
- All new copy in **EN + SW** (`app_en.arb`, `app_sw.arb`), then `flutter gen-l10n`.

### Phase 5 — Tests

| Test | Covers |
|---|---|
| `receipt_style_test.dart` | defaults, JSON round-trip, unknown/missing fields, amount in words |
| `escpos_receipt_style_test.dart` | 38 and 41 stars at 58/80, divider styles, centred reference, GS ! size bytes present, default bytes unchanged |
| `pdf_receipt_style_test.dart` | default PDF equals current output, styled PDF renders all sections |
| `migration_test.dart` | v5→v6 adds both columns, business default backfilled, sales NULL |
| `frozen_style_test.dart` | sale keeps frozen style after the business style changes; reprint uses the frozen style |
| editor widget test | preview updates, Cancel discards, Save persists, reset works |

Then: `flutter gen-l10n` → `flutter analyze` (0) → `flutter test` (all green).

### Phase 6 — Build, emulator, then hardware

1. `flutter build apk --release --split-per-abi`.
2. Emulator: open Settings → Receipt style, change stars to 38, bold centred title, dotted divider, slashed zero, amount in words; confirm preview + PDF.
3. Real printer, **58 mm and 80 mm**: star count, divider, centred reference, double-height title, Kumb. Na. wrapping, QR still scannable.
4. Re-export the ZIP and update `walkthrough.md`.

---

## 5. Guardrails I will keep

- Halmashauri only; the standard template is untouched.
- QR payload, Kumb. Na. rule (fixed prefix + 10-digit counter), and Na. UUID unchanged.
- No fiscal data, verification codes, or "valid receipt" claims. Stars, dividers and words are **style**, not data.
- No Android/Gradle/Kotlin changes; no printer-plugin build changes; no USB work.
- Historical receipts never change when a style changes.
- Default output byte-identical to today.
- Every user-visible string in EN and SW.
- Backup before edits; verify after each phase.

---

## 6. Risk register

| Risk | Likelihood | Mitigation |
|---|---|---|
| Default style drifts from today's output | Medium | Byte-comparison test against the current layout |
| GS ! size bytes unsupported by the client's printer | Medium | Feature-detect by testing; fall back to normal size, never rasterise silently |
| Double-width wrapping truncates Kumb. Na. | Medium | Re-wrap at effective width; test 33-char reference |
| pdf 3.13.1 cannot do font features | Confirmed | Draw the slashed zero with a vector overlay |
| Style JSON grows without a version field | Low | Include a `version` key in the JSON from day one |
| Editor too complex for the client | Medium | One collapsed section at a time, live preview, reset button |
| Missing reference photos | Confirmed | Written spec; ask for the JPEGs to refine |

---

## 7. What I need from you

1. **Decision A:** keep the hosted plugin and emit GS ! bytes (recommended), or fork the Dart builder as the prompt says?
2. **Decision B:** can you add `tra_halmashauri.jpeg` and `tra2.jpeg` to the project folder?
3. **Approval** to start with Phase 0 (backup + baseline) once the above are answered.

Nothing will be edited until you confirm.
