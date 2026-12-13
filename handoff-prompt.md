# Biashara POS — Handoff prompt (paste into Claude CLI, Gemini in Android Studio, Codex, or Antigravity)

You are helping me finish a Flutter app. Read the files listed under "Files to read first" before changing anything, and work through the walkthrough in order. Ask me before any consequential choice you cannot resolve from the files.

Scope note: the Wonder design work is OUT of scope for this prompt — the user handles that separately. Do not redesign anything in Wonder and do not change the design system. Your job is the app itself: phone + printer verification, the finishing touches below, the Day 4 polish, and a light release build.

## The project

Biashara POS is an offline-first Flutter POS and receipt app for a small Tanzanian business — my first freelance client job. Android-first. No backend, no account, no monthly cost for v1. Language: English + Kiswahili. Currency: TSH (Tanzanian shillings).

## Where we are (3 Dec 2026) — current stage

- The app is built through Stage 2 (Halmashauri-first) and verified: `flutter analyze` clean (0 issues), `flutter test` 149/149 passing.
- Latest build: `biashara-pos-halmashauri.zip` (236 files) — this is the v1 candidate.
- v1 is due Friday 4 Dec 2026.
- The project folder is `app/` — a standard Flutter project (`lib/`, `test/`, `android/`, `ios/`, `assets/`, `pubspec.yaml`, `l10n.yaml`).

What is already built (do not redo it):

- Full sales flow: products, cart, discount, customer, payment, receipt success. Receipts in 58mm/80mm thermal + A4 PDF. Bluetooth thermal printing (`pos_universal_printer`), PDF share/download, reprint, void with reason, settings, printer/backup screens, templates, PIN + recovery + biometrics, reports, dashboard, onboarding (register, create PIN, welcome, loading).
- Halmashauri-first (Stage 2): Halmashauri is the first/default business type at registration. STAKABADHI YA MALIPO thermal receipt with Na. (a per-sale UUID v4), Kumb. Na. (fixed prefix `MC135356202300026202425` + 10-digit sequential suffix starting at `0000000000`), Tarehe in DD/MM/YYYY HH:MM:SS, Maelezo/Kiasi, JUMLA, Mpokea Fedha + Mlipaji (blank per transaction, mandatory, saved to a searchable names directory, never auto-reused), and a genuine QR with a pipe-delimited Swahili payload (`KUMB:|TAREHE:|MUDA:|NA:|JUMLA:`). VAT and discount are off and hidden for Halmashauri. The receipt template is stored and frozen per sale, so old receipts never follow a later template change. Receipt numbers are `YYYYMMDD-NNNN` (e.g. `20261201-0005`); voided numbers are never reused. 80mm is the default paper width for new Halmashauri registrations. Database is at v5.

## What is remaining — current stage vs. what is left

Mainly phone + printer (this is the priority — nothing below it counts until the app is proven on a real phone and a real printer):

1. Real-phone check: run the app on a real Android phone, not just the emulator. Confirm the full journey works end to end: register → dashboard → new sale → payment → receipt success → receipt detail → print/share.
2. Real-printer check: pair a real Bluetooth thermal printer and print a sale receipt on 58mm and on 80mm. Confirm the receipt fits, the totals and the QR are correct, and the reprint works from Receipt Detail.
3. QR off paper: scan the printed QR with a phone camera and confirm it reads back the Kumb. Na., date, time, Na., and total.
4. Bluetooth permission flow on a real phone (Android 12+): pairing, connecting, and the "no printer paired" state must all behave.
5. PDF share on a real phone (share sheet → WhatsApp) and image picking, both untested on hardware so far.
6. The 14-character receipt-number barcode on 58mm paper — it may print too wide on some printers at their default width. Only a real-printer test proves it.

Finishing touches (do these after the phone + printer checks pass):

7. App icon / logo: the app still ships with the default Flutter launcher icon. Give it a proper Biashara POS icon (navy + emerald, matching the v3 palette in `style-guide-v3-merged.md`) for all Android densities, and confirm it shows on the phone.
8. Welcoming screen with progress and skip: the welcome/onboarding screen exists but has no progress indicator and no skip. Add a clear progress indicator through the onboarding steps (Welcome → Register → Create PIN) and a Skip option, in EN + SW.
9. Success check + particle eruption after a successful transaction: the receipt success screen currently shows only a pure-Flutter scale-pop green check. Add the particle eruption + check draw on payment success (the intended approach — Lottie + confetti, with a pure-Flutter fallback — is described in `flutter-handoff.md`). It must respect the "Reduce animations" setting.
10. Day 4 polish: the scope is in `flutter-handoff.md` §10 — polish the settings / printer / backup screens, recurring templates, PIN + recovery + biometrics, Reports + CSV export, a dark-mode contrast pass, and the loading animation. Audit each screen first (every button wired, no dead controls, no placeholder text, EN + SW strings everywhere), then fix only what is actually incomplete.

Release (only after everything above works fine):

11. Build a LIGHT application for release: a release APK that is as small as sensible (release build, resource shrinking, per-ABI splits where appropriate), installs cleanly on a real phone, and starts fast. Confirm the release build still passes `flutter analyze` and `flutter test`, and report the final APK size.

## The walkthrough (do these in order)

### Step 1 — Phone + printer verification (do this first)

1. On Windows: `flutter pub get`, then `flutter analyze` (must be clean), `flutter test` (must pass), `flutter run -d emulator-5554` (smoke test).
2. Install on a real Android phone and run the full journey end to end (register → sale → payment → receipt → print/share).
3. Pair the real Bluetooth thermal printer. Print on 58mm and on 80mm. Scan the printed QR. Test reprint, PDF share, Bluetooth permissions, and image picking.
4. Write down every hardware result (what passed, what failed, printer model + paper width). Do not change the app to make a test pass — only fix genuine errors, and report anything you could not test.

### Step 2 — Finishing touches

Do items 7, 8, and 9 above (app icon/logo, welcome screen progress + skip, success particle eruption). Verify each one on the phone as you go: icon visible on the launcher, onboarding progress + skip working, particles playing on a successful payment and staying off when "Reduce animations" is on.

### Step 3 — Day 4 polish

Do item 10 above (the Day 4 scope in `flutter-handoff.md` §10). Verify with `flutter analyze` (0 issues) and `flutter test` (no regressions) before finishing.

### Step 4 — Light release build

Do item 11 above. Only after Steps 1–3 are done and verified. Report the final APK size and confirm it installs and runs on a real phone.

## Hard rules (never break these)

- Never fabricate TRA/fiscal data: no verification codes, no QR payloads, no "valid fiscal receipt" claims unless they came from an approved TRA integration. The fiscal preview is a layout demo only.
- Never change the Halmashauri Stage 2 behaviour (receipt numbers, Kumb. Na., Na., QR payload, template freeze, VAT/discount off for Halmashauri).
- Do not modify `android/` Gradle settings or the printer plugin setup (`pos_universal_printer ^0.2.11`). APK builds happen on Windows, not in a Linux sandbox.
- Do not change the database schema without a proper migration + a migration test.
- Every user-visible string in EN and SW (add keys to both `app_en.arb` and `app_sw.arb`).
- Sample business stays "Biashara Yangu" until the client provides real details. Client questions (printer model, business details/TIN, product list) are still unanswered — build against the sample data and keep every one of those a Settings value, not a hardcoded constant.
- Verify before you finish: `flutter analyze` clean and `flutter test` passing. Then export a ZIP of the whole `app/` folder (excluding `build/` and `.dart_tool/`) and write a short summary of changes, verification results, and known issues.

## Files to read first

1. `flutter-handoff.md` (the build spec — start here; it has the screens, tokens, data model, receipt engine, and the Day 4 scope)
2. `style-guide-v3-merged.md` (the design system: palette, type, components, motion)
3. `app/lib/core/theme/app_colors.dart` (the tokens in code — use these, do not invent new colours)
4. `app/lib/core/data/halmashauri.dart` (the Halmashauri rules)
5. `day3-hardware-test-checklist.md` (the phone + printer test list)
6. `previews/halmashauri-receipt-preview-80mm.pdf` and `previews/halmashauri-receipt-preview-58mm.pdf` (the real Halmashauri receipts — check your receipt output against these)

## How to work

Read the files above and the existing code before changing anything. Work in small, verified steps: change one thing, run `flutter analyze` + the affected tests, then move on. Test on a real phone and a real printer wherever a step says so — the emulator alone does not prove it. Report what changed, the verification results (including the hardware results), and known issues at the end.
