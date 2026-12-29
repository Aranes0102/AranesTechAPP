# Design: Pin Labels, Sales Vendo Variance & One-Tap Diagnose

**Date:** 2026-12-29  
**App:** AranesTech ISP Management App (`com.aranestech.isp_app`)  
**Status:** Approved

## Intent & Why
- **Pin Labels (Name + Today Sales):** Users want to immediately recognize which vendo/node each map pin represents and see today's sales without tapping every pin.
- **Sales Vendo Variance (Admin & Staff):** Users need to spot discrepancies between **System Coins** and **Actual Harvest** (`Short` / `Over`), including date and collector (`by`), both on each vendo's map detail and in a dedicated **Variance** tab inside Sales / Coin Board.
- **One-Tap Diagnose + Auto Status Update:** When a pin turns red/yellow (or even online if a customer reports issues), techs and admins need a single button to check Router health, WAN internet, Vendo ICMP ping, NodeMCU HTTP probe, and Subnet hosts/active users — and immediately update the pin's live status based on the result.

## Approaches Considered
- **Approach A (Selected):** Dedicated `POST /api/isp-app/diagnose` backend endpoint running all 5 checks inside a single MikroTik request + updating `juanfi-offline` directly; reuse existing `/api/harvest` (`harvests[]` already has `systemCoins`, `gross`, `coinDiff`, `by`, `at` on 91/92 records) and `/api/sales/coin-board`.
  - *Trade-off:* One quick backend restart, then pure Shorebird Patch + Web PWA deploy (no APK reinstall). Fast over mobile data (1 HTTP request).
- **Approach B (Rejected):** App-side chaining of existing endpoints. Missing MikroTik `/ping 8.8.8.8` and Vendo ICMP ping.
- **Approach C (Rejected):** 24/7 background polling of all routers. Heavy CPU load on weaker MikroTik routers and stale results during on-site troubleshooting.

## Key Design Decisions
1. **Map Pin Labels:** Show compact pill directly under pins (`Name · ₱Today` or `Name · OFF` for vendos; `Name` for Main/Sub switches).
2. **Sales Variance Visibility:** Accessible to **Admin and Staff** (scoped to allowed routers). Shown both in `TaskDetailSheet` (latest + last 5 harvests) and in `SalesScreen` → **Variance** tab (`All`, `Short Only`, `Over Only`, plus Total Short / Total Over / Net Variance summary).
3. **Diagnose Availability (Option 1):** Highlighted **red/orange `Diagnose`** button at the top of detail sheets for Red/Yellow pins; subtle `Diagnose` button also available for Online vendo/router pins.
4. **5 Live Diagnose Checks (on-demand, read-only on MikroTik):**
   - Router status & health (API latency ms, CPU %, free RAM %, uptime)
   - Router Internet / WAN (`/ping 8.8.8.8 count=3`)
   - Vendo ICMP ping (`/ping <vendoIp> count=3`)
   - Vendo NodeMCU probe (`/tool/fetch` to `/admin/api/dashboard`)
   - Subnet hosts & active hotspot users (`/ip/hotspot/host/print`, `/ip/hotspot/active/print` filtered by `ipBlock` or derived `/24`)
5. **Auto Status Update:**
   - NodeMCU alive → remove from `juanfi-offline`, pin turns **Online (Green)** immediately.
   - NodeMCU down but hosts/active > 0 (or ICMP ping ok) → **Yellow / Warning** (*"Gumagana ang linya/antenna — Vendo / NodeMCU lang ang problema"*).
   - NodeMCU down and 0 hosts (or router down / no internet) → persist `juanfi-offline` timestamp (Yellow < 30m, Red >= 30m).

## Non-Goals / Safety
- No destructive MikroTik commands (reboot/reset/kick) during Diagnose.
- No new SQLite tables (reuses `harvests[]` and `juanfi-offline`).
- No APK reinstall required (Web PWA deploy + Shorebird Patch).
