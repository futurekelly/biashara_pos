# Biashara POS — Hardware Test Checklist

**Build under test:** 1.0.0+1 · arm64-v8a release APK
**Date:** ____________________  **Tester:** ____________________
**Phone model / Android version:** ______________________________________
**Printer model / paper width:** ________________________________________
**Bluetooth type:** Classic SPP / BLE (circle one)  **Printer paired in Android settings:** Yes / No

> This checklist is for the real-phone + real-Bluetooth-printer pass. The
> emulator already passed the automated suite and the x86_64 release smoke test.
> Do not change the app to make a test pass. Record failures exactly as they
> happen; a failed check is data, not a reason to fudge the build.

---

## Severity legend

- **Blocker** — sale, receipt, printing, QR, or data safety is broken.
- **Major** — a core flow works only with a workaround.
- **Minor** — cosmetic or copy issue.

---

## 0. Pre-flight

- [ ] Source backup exists (`biashara-pos-v1-2026-12-04.zip`).
- [ ] Phone is charged and has at least 1 GB free storage.
- [ ] Airplane mode is **ON** for the whole test (offline-first check).
- [ ] Bluetooth is ON and the printer is switched on with paper loaded.
- [ ] Printer is paired in **Android Settings → Bluetooth**.
- [ ] Optional: clear app data before the first launch so the onboarding guide appears.
- [ ] In-app printing is **Bluetooth Classic (SPP) only**; USB is PDF/system-print only (see §8).
- [ ] Default paper width is **80 mm**; change it in Settings → Printer → Paper width.
- [ ] Install the arm64 APK:
  `adb install -r biashara-pos-arm64-v8a-2026-12-04.apk`
  (or copy it to the phone and install from Files).
- [ ] If an older build is installed and the signature differs:
  `adb uninstall com.biashara.pos.biashara_pos` then install again (this clears data).

---

## 1. Install & launch

- [ ] Launcher shows **Biashara POS** with the navy/emerald receipt-check icon (no Flutter logo).
- [ ] App starts without a crash; no debug banner.
- [ ] Cold start is reasonable (record seconds): ______ s.
- [ ] On a clean install, the onboarding guide appears.
- [ ] Re-launching after setup opens the PIN screen or dashboard, never a blank screen.

---

## 2. Onboarding guide

- [ ] Page 1: **Welcome to BPOS**, brand row, five dots, Next, Skip, Restore from backup.
- [ ] Pages 2–5 show: Print receipts fast / Record every sale easily / Share, reprint, keep / Your data stays yours.
- [ ] Swiping and **Next** both advance; dots follow the page.
- [ ] Page 5 CTA is **Start using BPOS** and opens the business setup screen.
- [ ] **Skip** opens business setup from any page.
- [ ] Switching to **Kiswahili** updates the guide (“Karibu kwenye BPOS”, “Endelea”, “Ruka”).
- [ ] Android **back** returns to the previous page; back on page 1 exits.
- [ ] **Restore from backup** opens the file picker (cancel it).
- [ ] Dark mode: readable text, no invisible labels.
- [ ] Small phone (≤360 dp if available): no overflow stripes or clipped text.

---

## 3. Business registration & security

- [ ] Business setup opens with **Halmashauri** selected by default.
- [ ] Business name is required; completing setup with a name works.
- [ ] Optional fields (seller, phone, email, address, TIN) save correctly.
- [ ] Currency and language choices persist.
- [ ] **Create my shop** continues to Create PIN.

### PIN (optional)

- [ ] **Skip for now** goes to the dashboard and leaves the app unlocked.
- [ ] Setting a 4-digit PIN works; mismatch and short-PIN messages appear.
- [ ] Recovery setup shows an 8-digit code; write it down and continue.
- [ ] Turning on biometrics (if available) works; the PIN still works as fallback.
- [ ] Backgrounding and killing the app then reopening shows the PIN lock.
- [ ] Wrong PIN shows an error; correct PIN unlocks.
- [ ] Settings → Security → disable PIN shows the new “Turn off PIN lock?” copy (not “Skip for now”).

---

## 4. Dashboard & navigation

- [ ] Dashboard opens inside the shell with all six tabs visible.
- [ ] Tab labels follow the language:
  EN Home / Sell / Products / Receipts / Reports / Settings
  SW Nyumbani / Uza / Bidhaa / Risiti / Ripoti / Mipangilio
- [ ] No tab label is clipped on the phone.
- [ ] Today’s sales, profit, transaction count, payment breakdown and recent transactions render.
- [ ] Empty states are helpful (no blank panels).

---

## 5. Catalogue (only if the client uses items/services)

- [ ] Add a product with name, price, stock, category; it appears in the Sell grid.
- [ ] Add a service with duration; it appears with the Service chip.
- [ ] Edit and delete a product (delete asks for confirmation).
- [ ] Barcode scan opens the camera, reads a code, and finds/creates the product.
- [ ] Photo picker (gallery and camera) works; the image appears on the product.
- [ ] Customers can be added and selected at checkout.
- [ ] Low-stock pill appears at/below the threshold.

---

## 6. Halmashauri sale (core flow)

- [ ] Sell tab lists products; tapping adds to the cart; quantity changes work.
- [ ] Checkout shows **no discount** and **no VAT** for Halmashauri.
- [ ] Customer is optional; the cart total is correct.
- [ ] Payment: cash, tender amount, change calculation.
- [ ] Tender below total → **insufficient payment** branch; the sale does not complete.
- [ ] Leaving **Mlipaji** or **Mpokea Fedha** blank → the sale is blocked with the required message.
- [ ] Filling both names allows completion.
- [ ] On completion: success screen + particle burst + drawn check.
- [ ] Success shows the receipt number, total, mini-receipt, Kumb. Na., payer/receiver.
- [ ] **Reduce animations** ON (Settings → Appearance) then another sale → static check, no burst.
- [ ] Opening an old receipt from Receipts does **not** play the celebration.

---

## 7. Receipt detail & reprint

- [ ] Receipt detail shows: receipt number, Kumb. Na., Na. (UUID), Tarehe DD/MM/YYYY HH:MM:SS, item lines, JUMLA, Mpokea Fedha, Mlipaji.
- [ ] QR is visible and not truncated.
- [ ] Historical receipts keep the template they were issued with after changing business type/template.
- [ ] Void with a reason works; the receipt stays in records marked voided.
- [ ] Voided receipt numbers are never reused.
- [ ] **Reprint** is offered and uses the saved receipt (same Kumb. Na., Na., QR).

---

## 8. Bluetooth printer (critical)

> Default paper width is **80 mm** for a fresh business (Halmashauri
> registration sets 80 explicitly). The PDF preview's A4/58/80 tabs are
> preview-only and do **not** change the printer setting; use
> Settings → Printer → Paper width for that.

### Permission flow (Android 12+)

- [ ] First **Scan for printers** asks for Bluetooth permissions.
- [ ] Denying shows a clear permission message (not a silent empty list).
- [ ] Android 11 or lower: if scanning finds nothing, check the app's
      **Location** permission in Android settings — Bluetooth discovery on
      older Android can require it. Record the Android version.
- [ ] Allowing then scanning finds the paired printer.
- [ ] Bluetooth OFF → scan reports a useful “no printers” message.
- [ ] Printer OFF but Bluetooth ON → scan reports a useful message.
- [ ] Connect → connected state shows the printer name/address.
- [ ] Disconnect returns to the idle state.

### Test print

- [ ] **Test print** on the connected printer produces a readable page.
- [ ] No-printer state: Test print is disabled or fails honestly (no fake success).

### 58 mm receipt

- [ ] Settings → Printer → paper width **58 mm**.
- [ ] Print a Halmashauri sale receipt.
- [ ] Header, Kumb. Na., Na., Tarehe, items, JUMLA, names, QR and footer fit.
- [ ] No text is cut off at the right edge; Kumb. Na. may wrap but must remain complete.
- [ ] QR is scannable.
- [ ] **14-character receipt-number barcode** (standard receipt) fits or is reported as too wide.

### 80 mm receipt

- [ ] Switch to **80 mm** and print another Halmashauri sale.
- [ ] Kumb. Na. stays on one line if possible; totals and QR are correct.
- [ ] Paper width setting persists after restart.

### Reprint / reconnect

- [ ] Reprint from Receipt Detail after app restart.
- [ ] Reconnect the printer and print again without restarting the app.
- [ ] Printing with no connection never claims success; the receipt remains available as PDF.

### USB / network (expected limitations)

- USB is **not** an in-app ESC/POS transport. The bundled plugin supports
  Bluetooth Classic and TCP 9100; the app only exposes Bluetooth scanning.
- A USB printer can only be used through the PDF preview's **Print** button
  (Android system print service, e.g. Mopria or a vendor service). It prints
  the PDF, not raw ESC/POS, and support depends on the printer's Android print
  service — most thermal roll printers do not provide one.
- TCP 9100 exists in the plugin but is not exposed in the app UI in this build.
- [ ] If the client requires USB printing, record it as a scope gap; do not
      report USB as supported.

## 9. QR scan-back (off paper)

Scan the printed QR with another phone or a barcode app. The payload must be:

`KUMB:<33-char Kumb. Na.>|TAREHE:DD/MM/YYYY|MUDA:HH:MM:SS|NA:<UUID>|JUMLA:<integer>`

- [ ] KUMB matches the printed Kumb. Na. exactly.
- [ ] TAREHE and MUDA match the printed date/time.
- [ ] NA matches the printed Na. UUID.
- [ ] JUMLA equals the printed total (no separators).
- [ ] Re-scanning a reprint returns the identical payload.
- [ ] No “verified”, TRA, EFD, or fiscal claim appears near the QR.

---

## 10. PDF, share, download

- [ ] PDF preview opens for the sale; A4 / 80 mm / 58 mm tabs work.
- [ ] Halmashauri defaults to the business paper-width thermal layout.
- [ ] Thermal preview is readable and larger than the old 244 px version.
- [ ] **Share** opens the system share sheet; send to WhatsApp and open the PDF.
- [ ] **Download** writes a real `.pdf` file; find it in Files.
- [ ] System **Print** opens the Android print dialog.
- [ ] Share/Download/Print are available from both the success screen and Receipt Detail.
- [ ] PDF page dimensions are true 58 mm / 80 mm / A4 (check print preview).

---

## 11. Barcode

> Halmashauri receipts have **no barcode** — the QR is the only machine code.
> This section applies to the **standard** template only.

- [ ] Standard receipt shows a Code 128 barcode of the full receipt number.
- [ ] Barcode encodes the full `YYYYMMDD-NNNN` value.
- [ ] On 58 mm paper, the barcode is not clipped; if it is, record printer model + width.
- [ ] Barcode scans with a separate scanner or phone.

---

## 12. Backup, restore, CSV

- [ ] Settings → Data → Backup & restore → **Back up now** → share sheet → save the JSON.
- [ ] The backup file opens and contains business/products/customers/sales/sale items/templates/categories/counters/payment parties.
- [ ] Restore from file replaces the data after the warning; business, receipts, Kumb. Na. counter and payer names survive.
- [ ] Restoring a non-backup file fails with a clear message.
- [ ] **Export sales (CSV)** produces a file with `receipt_no,kumb_no,na_ref,date,customer_id,subtotal,vat,total,payment,status`.
- [ ] Reports export is labelled **Export all sales (CSV)** and contains all sales.
- [ ] “Last backup” resets to “Never” after an app restart — record as a known limitation, not a blocker.

---

## 13. Reports & settings polish

- [ ] 7 / 30 / 90-day chips change the report.
- [ ] Sales, profit and transaction totals are correct for the period.
- [ ] Daily chart and top products render without clipping.
- [ ] Large totals scale down instead of truncating.
- [ ] Language switch updates nav, settings, reports, templates and receipts.
- [ ] Light/dark/system theme; all five accent colours; text remains readable.
- [ ] Reduce animations updates page transitions and suppresses the sale celebration.
- [ ] Printer mode **Fiscal** shows the “Phase 2” dialog; no fiscal data is created or shown.
- [ ] Templates list shows localized recurrence labels and asks before deleting.
- [ ] Version tile shows 1.0.0+1.
- [ ] Demo data load/remove only affects demo rows (if exercised).

---

## 14. Stability & release checks

- [ ] Airplane mode: every core flow still works.
- [ ] Background/foreground during a sale and after printing.
- [ ] Cold start after a reboot.
- [ ] Rotate the phone (if rotation is enabled) without losing a draft sale.
- [ ] Long product/customer/receipt lists scroll smoothly.
- [ ] No ANR, crash, or RenderFlex overflow appears on any screen.
- [ ] APK installs from a file manager (not just adb).
- [ ] Release APK starts faster than the debug build; record any regressions.
- [ ] Note: release is **debug-signed** — fine for sideloading, not for Play Store.

---

## 15. Results log

| ID | Section | Expected | Actual | Severity | Evidence |
|----|---------|----------|--------|----------|----------|
| 1 | Install | Launcher icon/label | | | |
| 2 | Onboarding | 5 pages + Skip | | | |
| 3 | Registration | Halmashauri default | | | |
| 4 | PIN | Optional + lock | | | |
| 5 | Sale | Parties required | | | |
| 6 | Celebration | Burst + reduce off | | | |
| 7 | Printer 58 | Fits + QR | | | |
| 8 | Printer 80 | Fits + QR | | | |
| 9 | QR scan | Exact payload | | | |
| 10 | PDF share | WhatsApp PDF | | | |
| 11 | Barcode 58 | Not clipped | | | |
| 12 | Backup | Restore round-trip | | | |
| 13 | Reports | Totals + CSV | | | |
| 14 | Theme/lang | No clipping | | | |
| 15 | Stability | No crash/ANR | | | |

**Bug report format**

```
ID:
Screen / step:
Expected:
Actual:
Severity (Blocker/Major/Minor):
Printer model / paper:
Screenshot / logcat:
Reproducible: always / sometimes / once
```

Useful commands:

```sh
# screenshots
adb shell screencap -p /sdcard/bpos-test.png
adb pull /sdcard/bpos-test.png .

# logs while reproducing
adb logcat -s flutter

# clear app data for a fresh onboarding run
adb shell pm clear com.biashara.pos.biashara_pos
```

---

## 16. Sign-off

- Blockers found: ______
- Major issues found: ______
- Minor issues found: ______
- Hardware result summary:

> Tested build 1.0.0+1 on ____________________ with printer
> ____________________ on 58 mm / 80 mm. Sales, receipts, printing, QR,
> PDF share and backup passed/failed as logged above.

**Tester signature:** ______________________  **Date:** ____________

### Known limitations to expect (not regressions)

- iOS cannot use non-MFi Bluetooth printers; PDF remains available.
- Fiscalization is Phase 2; the app never fabricates fiscal data.
- Release APK is debug-signed.
- “Last backup” is session-only in the current build.
- Amber accent contrast and Share-vs-Download distinction are deferred
  design items recorded in `walkthrough.md`.
