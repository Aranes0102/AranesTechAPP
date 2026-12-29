# SOA / Payment Acknowledgement PDF Sender & 58mm Thermal Printer Design

**Date:** 2026-12-30
**Project:** AranesTech ISP Management App & Dashboard (`aranestech.com` + `AranesTechAPP`)

## 1. Intent & Why
Give ISP admins, staff, and the super-admin an automatic, customizable **Statement of Account (SOA) / Payment Acknowledgement Receipt** workflow whenever a customer pays via **GCash/QR** (IPoE, PPPoE, and VPN Credit Top-Ups), plus optional toggles for PayMongo and Cash. Customers with an email receive an A4 PDF attachment thanking them for their patronage, and field/office staff can print a **58mm thermal copy** directly from a phone via **Bluetooth ESC/POS (P210 / 58mm)** or **Share to Fun Print**.

## 2. BIR-Safe Standard
- Never label documents as `"Official Receipt"` or use `"OR #"` prefix.
- Default title presets: `PAYMENT ACKNOWLEDGEMENT / SOA`, `STATEMENT OF ACCOUNT`, `PAYMENT ACKNOWLEDGEMENT RECEIPT`.
- Document numbering prefix defaults to `SOA` (`SOA-YYYYMMDD-0001`). Prefixes matching `OR` are rejected.
- Default footer disclaimer: *"This is a computer-generated Statement of Account / Payment Acknowledgement and is not an Official BIR Receipt."*

## 3. Approaches Considered
1. **Approach 1 — Server A4 PDF + 58mm Thermal Image/PDF Share:** Server renders A4 PDF and 384px monochrome PNG; mobile shares to Fun Print / Android Print. Zero Bluetooth pairing complexity, works on iPhone PWA & Android, but requires an extra Share tap.
2. **Approach 2 — Direct In-App Bluetooth ESC/POS + Server A4 PDF + Fun Print Fallback (CHOSEN):** Pure native Kotlin Bluetooth SPP/ESC-POS printer helper (Text & Raster Image modes) inside the Android APK for 1-tap printing on ESC/POS thermal printers, while keeping the server-rendered 384px 58mm PNG share (**Fun Print / RawBT / Android Print**) and A4 PDF email/download so proprietary mini-printers and iPhone PWA work seamlessly too.

## 4. Architecture & Scope
- **Backend (`server-delta/isp-soa-service.js` + `isp-app-routes.js`):**
  - Per-owner KV settings (`isp-soa-settings`), history log (`isp-soa-records`, capped 300/owner), and daily sequence (`isp-soa-seq`).
  - Shared Format Editor APIs accessible from both Web Dashboard session cookies and ISP App Bearer tokens.
  - Separate templates for `ipoe`, `pppoe`, and `vpn` with placeholders (`{{ispName}}`, `{{customerName}}`, `{{accountName}}`, `{{soaNo}}`, `{{amount}}`, `{{serviceType}}`, `{{planLabel}}`, `{{method}}`, `{{refNo}}`, `{{balance}}`, `{{nextDue}}`, `{{creditsAdded}}`, `{{creditsBalance}}`, `{{daysLeft}}`, `{{datePaid}}`).
  - A4 PDF generator (`pdfkit` on Droplet, with minimal valid PDF fallback when `pdfkit` is absent in local unit tests).
  - 384px monochrome 58mm PNG generator (SVG -> `sharp` PNG) + 32-column ESC/POS text line generator.
  - Fire-and-forget Brevo email sender with PDF attachment (`ipadalaAngSulatMayKalakip` in `otp-mail.js`).
  - Hooks: GCash/QR customer payment approval, Cash payment, PayMongo customer bill, and VPN top-up (`pmApplyVpnTopup` — GCash QR & PayMongo).
- **Web Dashboard (`public/soa-editor.js` mounted in `mainTab-payments` of `index.html`):**
  - Header/branding inputs, logo upload, BIR-safe title/prefix/disclaimer, IPoE/PPPoE/VPN tabs with placeholder pills, auto-send & field checkboxes, A4 & 58mm preview, test email, and SOA History table with PDF / 58mm / Resend actions.
- **Flutter App (`AranesTechAPP`):**
  - Native Kotlin `ThermalPrinterHelper.kt` (`BLUETOOTH_CONNECT` runtime permission, paired device list, ESC/POS text & `GS v 0` raster bitmap print, `FileProvider` share).
  - `SoaSettingsScreen` (Format Editor + Bluetooth Printer picker/mode/test print + Fun Print test share + live preview).
  - `SoaHistoryScreen` (filter `All / IPoE / PPPoE / VPN`, 1-tap `Print 58mm`, `Fun Print`, `A4 PDF`, `Resend Email`).
  - Quick `Print 58mm` and `SOA / Email` actions on approved items in `PaymentsScreen`.

## 5. Non-Goals / Anti-Goals
- No BIR-registered Official Receipt numbering or CAS/ATP claims.
- No third-party Flutter Bluetooth plugin dependency (pure native Kotlin avoids Shorebird/Gradle breakage).
- Payment approval MUST NOT fail or block if Brevo email delivery fails.

## 6. Left to Builder
- Exact CSS/spacing details inside `soa-editor.js` and Flutter cards matching existing dashboard and Material 3 theme tokens.
- Fallback SVG wrapping width for long Filipino thank-you messages on 58mm paper.
