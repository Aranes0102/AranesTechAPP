# Design: Push Notifications (Android FCM + iPhone/Web PWA VAPID)

**Date:** 2026-12-29  
**App:** AranesTech ISP Management App (`com.aranestech.isp_app`)  
**Status:** Approved

## Intent & Why
Admin and field Staff need timely alerts without keeping the app open:
1. **7:00 AM PH Daily Schedule Reminder** — due/overdue Harvest, Trabaho, Billing, and Unbind counts scoped to each user's role/routers.
2. **Bagong Trabaho** — Install / Repair / Backjob pushed straight to the assigned staff (and admin when added by staff).
3. **Bagong Customer Payment Proof (GCash/Maya)** — pushed to Admin and staff with `payments` / `customers` / `schedule`.
4. **Bagong Support Ticket / Customer Reply** — pushed to Admin and staff with `support` / `issues`.

## Approaches Considered
- **Approach A (Selected):** Android FCM (`firebase-admin` reusing existing `preaching-app-db218` service account on Droplet) + Native W3C Web Push (`web-push` with dedicated VAPID keys) for iPhone Safari *Add to Home Screen* & Chrome PWA.
  - *Trade-off:* Two backend libraries, but matches the proven PTA App pattern and is the most reliable setup for iOS Safari PWAs.
- **Approach B (Rejected):** Pure Firebase Web SDK for both Android and Web/iPhone. Heavier bundle and less reliable on iOS Safari PWAs.

## Backend API & Storage (`/opt/aranestech`)
- SQLite `kv_store` keys:
  - `isp-push-subs`: per-user `{ prefs: { enabled, dailySchedule, jobs, payments, tickets }, fcmTokens[], webSubs[] }`.
  - `isp-push-meta`: `{ lastDailyPushYmd }`.
- Endpoints (authenticated via Bearer token):
  - `GET /api/isp-app/push/config`
  - `POST /api/isp-app/push/register`
  - `POST /api/isp-app/push/unregister`
  - `POST /api/isp-app/push/prefs`
  - `POST /api/isp-app/push/test`
- Auto-prunes dead FCM tokens (`registration-token-not-registered` / `invalid-registration-token`) and dead Web Push endpoints (`404` / `410`).
- All event notifications are non-blocking and tenant-scoped by `owner`.

## Client & CI/CD
- **Android APK:** `firebase_core`, `firebase_messaging`, `flutter_local_notifications` with channel `aranestech_alerts`; Gradle plugin guarded by `if (file("google-services.json").exists())`.
- **Web / iPhone PWA:** `app/web/isp_push_sw.js` + `app/web/web_push.js` (`window.ispWebPush`, scope `/isp-app/isp-push/`).
- **Profile Screen:** **Push Notifications** card with master switch, iOS Home Screen hint, 4 per-event toggles, and **Send Test Notification** button.
- **CI/CD:** `shorebird-release.yml` and `shorebird-patch.yml` optionally write `app/android/app/google-services.json` from GitHub secret `GOOGLE_SERVICES_JSON`.

## Firebase Console Setup (1 minute)
1. Open `https://console.firebase.google.com/project/preaching-app-db218/settings/general`.
2. Add Android app with package name `com.aranestech.isp_app`, download `google-services.json`.
3. Add as `GOOGLE_SERVICES_JSON` in GitHub Secrets and run **Shorebird Release** (`1.0.1`, build `2`).

## Non-Goals / Safety
- No Vendo Offline spam push in this phase (user requested items 1, 2, 4, 5 only).
- Push delivery failures never block saving jobs, payments, or tickets.
- Web/iPhone PWA Push works immediately even before `google-services.json` is uploaded for Android.
