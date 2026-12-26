# AranesTech ISP Management App — Design Document

## 1. Layunin at Phased Roadmap (Approach A — Selected)
Bagong standalone **Flutter App (Android APK + Web/iPhone PWA)** na direktang nakakonekta sa live `aranestech.com` server (`/opt/aranestech`) — walang double encoding.
- **Phase 1 (V1):** Admin/Staff Login + Live Harvest & Schedule Map (Harvest, Trabaho Install/Repair/Backjob, Billing, Unbind, NetMap) + Admin-only live Staff GPS tracking + In-App Road Navigator + 1-tap GPS Pinning + 1-tap Harvest Logging + 5-tab ISP Shell.
- **Phase 2:** Native screens para sa Routers, JuanFi Devices, at Clients (PPPoE & Hotspot).
- **Phase 3:** Issues/Tickets, Staff Pay, Push Notifications.

## 2. Decisions
- **1B (GPS Visibility):** Admin / Super-Admin sees all live staff under their `owner`; Staff sees ONLY their own GPS status (never peer staff).
- **2A (Split Permissions):** Staff with `taskmap`, `schedule`, or `harvest` privilege can open Map, navigate, and pin/update GPS; ONLY Admin or Staff with `harvest` privilege can log harvests (enforced both on server and in Flutter UI).
- **Schedule Tasks Included in Phase 1:** `harvest`, `trabaho` (Install/Repair/Backjob), `billing`, and `unbind` from `GET /api/schedule`, with GPS pinning for `trabaho` jobs via `POST /api/isp-app/jobs/:jobId/coord`.
- **Multi-Tenant Isolation:** Every GPS ping, GPS query, and coord update is scoped strictly by `owner = routerListOwner(req)` and `routerAllowed(req, routerId)`.
- **No Offline Harvest POST Queue:** Harvest triggers live JuanFi reading and router counter reset; offline mode keeps read-only cache only.

## 3. Backend Delta (`/opt/aranestech`)
- Isolated module `/opt/aranestech/isp-app-routes.js` + minimal hook in `/opt/aranestech/server.js`.
- Revocable HMAC-SHA256 Bearer auth (`/api/isp-app/login`, `/api/isp-app/logout`, `/api/isp-app/me`).
- Live GPS (`/api/isp-app/gps/ping`, `/api/isp-app/gps/stop`, `/api/isp-app/gps/live`).
- Scoped coord pinning (`/api/isp-app/customers/:username/coord`, `/api/isp-app/jobs/:jobId/coord`).
- 2A server guard blocking `POST /api/customers/:username/harvest` for `req.ispAppUser` staff without `harvest` privilege.
- `GET /api/schedule` exposes `j.mapCoord || ''` for `trabaho` jobs.
