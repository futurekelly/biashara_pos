# USB / OTG Receipt Printer — Implementation Plan

**Status:** **Plan only — not implemented.**
**Date:** 5 December 2026
**Trigger:** Start only after the Bluetooth printer pass is complete and either
Bluetooth is proven insufficient or the client explicitly requires USB/OTG.

---

## 1. Current state (verified)

| Transport | In-app ESC/POS | Notes |
|---|---|---|
| Bluetooth Classic (SPP/RFCOMM) | **Yes** | Implemented through `pos_universal_printer`; the app scans and connects |
| TCP 9100 | No UI | The plugin supports it; the app adapter only calls `scanBluetooth()` |
| USB / OTG | **No** | No USB transport in the app or the local Android plugin |
| PDF system print | Yes | `Printing.layoutPdf`; USB may appear only if a compatible Android print service is installed |

Relevant code:
- `lib/core/services/pos_printer_adapter.dart` — Bluetooth-only adapter.
- `lib/core/services/printer_driver.dart` — `NormalPrinter`; `PrinterDevice.type`
  already allows `'usb'` but nothing produces it.
- `packages/pos_universal_printer_android/` — local Kotlin plugin fork
  (Bluetooth controller + TCP client; no USB controller).
- `lib/features/settings/printer_settings_screen.dart` — Bluetooth scan/connect UI.

**Do not modify AGP 9.3.1, Kotlin 2.4.20, Gradle 9.5.0, Java 21, or the
existing Bluetooth/TCP paths to add USB.**

---

## 2. Goal and non-goals

**Goal:** plug a USB thermal printer into the phone with an OTG adapter, grant
the Android USB permission once, then scan/connect/test/print from the existing
Printer settings and receipt screens — using the same ESC/POS receipt bytes and
the same 58/80 mm paper-width setting.

**Non-goals for the first pass:**
- No auto-print on plug-in.
- No USB-to-serial vendor protocol reverse-engineering beyond standard bulk-out.
- No changes to Halmashauri receipt content, Kumb. Na., Na., QR payload, or the
  frozen template.
- No new hosted Flutter dependency unless the local-plugin route fails.
- No schema changes.

---

## 3. Recommended architecture

### Extend the local Android plugin fork

Add a USB transport beside `BluetoothController.kt`:

```
packages/pos_universal_printer_android/
  android/src/main/kotlin/dev/posuniversal/printer/
    UsbPrinterController.kt        (new)
    PosUniversalPrinterPlugin.kt   (extend method channel)
```

`UsbPrinterController` responsibilities:

1. Enumerate devices with `UsbManager.deviceList`.
2. Prefer interface class `USB_CLASS_PRINTER` (7); fall back to vendor-specific
   devices that expose a bulk OUT endpoint.
3. Request permission with `UsbManager.requestPermission()` and a
   `PendingIntent` broadcast; handle allow/deny and unplug.
4. `openDevice()` → claim the interface → locate the bulk OUT endpoint.
5. Write ESC/POS bytes in chunks (e.g. 4 KB) with `bulkTransfer()`, with a
   timeout; flush/close on completion.
6. Emit state/errors through the existing event channel so the Dart side gets
   honest failures, never fake success.

Suggested plugin API additions:

| Method | Purpose |
|---|---|
| `scanUsb` | Return attached USB printer descriptors (id, name, vendor/product) |
| `requestUsbPermission` | Show the Android per-device permission dialog |
| `connectUsb` | Open the device and claim the interface |
| `printEscPosUsb` | Write the same byte payload the Bluetooth path uses |
| `disconnectUsb` | Release the interface and close |
| `isUsbConnected` | Report the true connection state |

Device identity: `usb:<vendorId>:<productId>:<deviceId>`; display name from
`manufacturerName` / `productName`, with a safe fallback.

### Manifest

In `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-feature
    android:name="android.hardware.usb.host"
    android:required="false" />
```

No runtime manifest permission exists for USB; Android shows a per-device
permission dialog. Optionally add a device-attached intent filter later for
hot-plug discovery; not required for the first pass.

### Dart side

1. Extend `PosPrinterAdapter` with `scanUsb`, `registerUsbDevice`,
   `printEscPosUsb`, `disconnectUsb`, `isUsbConnected` — or add a sibling
   `UsbPrinterAdapter` behind the same seam for tests.
2. `NormalPrinter.discoverPrinters()` merges Bluetooth and USB devices; map USB
   entries to `PrinterDevice(type: 'usb')`.
3. `PrinterNotifier` gains USB scanning/connecting states; keep
   `PrinterStatus` and the error-code → ARB mapping.
4. Printer settings gets two sections:
   - **Bluetooth** (unchanged)
   - **USB / OTG**: scan, permission pending, connected device, connect,
     disconnect, test print.
5. `printReceipt()` chooses the transport from the connected device type; the
   ESC/POS builder and paper-width sync stay identical.
6. Localization: new EN/SW keys for USB states and errors.

### Receipt output

Reuse `buildEscPosReceipt(receipt, paperWidthMm: ...)` unchanged:
- 58 mm → 32 characters per line
- 80 mm → 48 characters per line
- Halmashauri → QR-only STAKABADHI YA MALIPO
- Standard → Code 128 barcode

USB is a byte transport; it must not change receipt content.

---

## 4. Compatibility questions to answer during the spike

Before writing production code, dump the target printer's USB descriptors:

- Vendor ID / product ID / manufacturer/product strings.
- Interface class: printer (7), vendor-specific (0xFF), or CDC.
- Bulk OUT endpoint address, max packet size, transfer type.
- Whether the printer accepts raw ESC/POS over bulk-out (most 58/80 mm
  thermal printers do) or needs a vendor protocol.

The spike can be a small Kotlin/Android snippet or a throwaway app; it must run
on the real phone with the real OTG adapter and printer. The emulator cannot
test USB host.

Known variables:
- Some phones need OTG enabled in settings; some do not.
- The printer must be powered; phones may not supply enough current.
- USB permission is per device and can be revoked by unplugging.
- OEM Android builds differ in `UsbManager` behaviour.
- Not every USB thermal printer exposes a bulk OUT endpoint.

---

## 5. Implementation phases

### Phase 0 — Bluetooth validation (current)

Complete `day3-hardware-test-checklist.md` on the Bluetooth printer. Do not
start USB work until this is signed off.

### Phase 1 — USB discovery spike

- Dump descriptors for the client's USB printer.
- Confirm bulk OUT + raw ESC/POS.
- Print a test page from a minimal harness.
- **Gate:** if no bulk OUT or vendor protocol is required, stop and reassess
  (vendor SDK or OS print service may be the only option).

### Phase 2 — Plugin transport

- Add `UsbPrinterController.kt`.
- Extend the method channel and event errors.
- Add the `usb.host` uses-feature.
- No Gradle/AGP/Kotlin version changes.

### Phase 3 — Dart adapter + UI

- Extend the adapter seam; fake USB transport for tests.
- Merge USB devices into the existing scan list.
- Add the USB section to Printer settings (EN/SW).
- Reuse the same ESC/POS builder, test print, paper width, and error handling.

### Phase 4 — Tests and hardware matrix

Automated:
- Fake USB adapter: scan → connect → print → disconnect states.
- Permission denied, no device, unplug during print, partial write failure.
- Receipt bytes are identical to the Bluetooth path for the same sale.
- 58/80 mm line widths.

Hardware:
- OTG + printer: scan, permission allow/deny, test print, 58/80 mm, QR scan,
  reconnect, unplug/replug, long receipt, print while app is backgrounded.

### Phase 5 — Release

- Full `flutter analyze` + `flutter test`.
- Debug and split release APKs; install on the real phone.
- Update `walkthrough.md` and the hardware checklist.

---

## 6. Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Printer has no bulk OUT interface | USB path impossible without vendor SDK | Descriptor spike before code; stop gate |
| Vendor-specific protocol | Raw ESC/POS won't print | Reassess with vendor docs; do not hack blindly |
| OTG power insufficient | Printer resets mid-print | Powered printer / powered hub; test |
| Per-device permission UX | Not truly “plug and boom” | Clear in-app state + Android dialog; document it |
| OEM USB differences | Works on one phone, fails on another | Test matrix; honest unsupported state |
| Hot-plug not detected | User must rescan | Add device-attached receiver later if needed |
| Build-config drift | Breaks the working APK | No Gradle/AGP/Kotlin changes; local plugin only |
| Receipt content drift | Halmashauri rules broken | Reuse the existing ESC/POS builder unchanged |

---

## 7. Decision gates

Proceed only if **all** are true:

1. Bluetooth hardware testing is complete and signed off.
2. The client either requires USB or Bluetooth is proven insufficient.
3. The target printer exposes a usable bulk OUT endpoint and accepts ESC/POS.
4. The work can stay inside the local plugin without changing Gradle/AGP.

If any gate fails, keep PDF/system printing as the fallback and record USB as a
known limitation rather than a promised feature.

---

## 8. What the user will experience when implemented

1. Plug the printer into the phone with an OTG adapter.
2. Open Settings → Printer → **USB / OTG**.
3. Tap **Scan for USB printers**.
4. Android shows “Allow Biashara POS to access this USB device?” → Allow.
5. Select the printer → **Connect** → **Test print**.
6. Print a sale from the success screen or Receipt Detail, exactly like
   Bluetooth.
7. Unplugging the cable returns the state to “not connected”; replugging
   requires a rescan (and possibly a fresh permission dialog).
