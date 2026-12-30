# Per-Vendo Dedicated Shop Button & Live Menu Preview

**Date:** 2026-12-30  
**Status:** Approved

## Intent & Why
Operators with multiple PisoWiFi vendos want to attach a **dedicated shop card/button** (for example, *Meryendahan Ni Johanna* at `https://shop.aranestech.com/pancitan`) to a specific vendo inside `settings.json`, while keeping it **hidden** on all other vendos. Colors and menu info should be fetched automatically from `shop.aranestech.com` so setup takes zero manual color picking and automatically follows any theme update the shop makes.

## Goals
- Per-vendo `shop` entry inside `VendoAddresses` in `settings.json` (only `enabled`, `slug`, `url`, `showMenuPreview`).
- Auto-brand the portal card & CTA button with the shop's live `primary_color` and `secondary_color` from `https://shop.aranestech.com/api/public/stores/:slug` (already CORS-enabled with `access-control-allow-origin: *`).
- Display live **BUKAS / SARADO** status, operating hours, optional **+Free WiFi minutes** badge, and top 4 available menu items with prices, all clickable straight to the real `shop.aranestech.com/:slug` storefront.
- Match active vendo via `<body data-interface="$(interface-name)">` vs `VendoAddresses[].interfaceName` (case-insensitive). Hidden when disabled or unmatched.
- Preview per vendo directly inside the Config tab's `375×667` Cellphone View.
- 1-click **Push `portal.html` to MikroTik** and **Walled Garden** support for `shop.aranestech.com` so customers can browse and order even without active WiFi time.

## Non-Goals / Anti-Goals
- No full checkout/cart/wallet form inside `portal.html` (would bloat MikroTik flash and break HTTPS wallet/Google sign-in cookies).
- No manual color override inputs required in `settings.json`.
- No changes to `pisowifi-store.service` (reuses existing public APIs).

## Simplified `settings.json` Schema (per Vendo)
```json
{
  "ssid": "AranesTech Pisowifi",
  "vendoName": "Meryendahan Vendo",
  "vendoIp": "10.10.20.5",
  "interfaceName": "Bridgehotspot",
  "shop": {
    "enabled": true,
    "slug": "pancitan",
    "url": "https://shop.aranestech.com/pancitan",
    "showMenuPreview": true
  }
}
```
When disabled on a vendo, the `shop` key is omitted cleanly so legacy/other vendos remain untouched.

## Components
1. `server-delta/portal-shop-widget.js` — ES5-compatible self-contained widget & idempotent `patchPortalHtmlWithShopWidget(html)` helper.
2. `server-delta/public/pisowifi-config-editor.js` — Store dropdown (live from `shop.aranestech.com/api/public/stores`), custom URL/slug input, `showMenuPreview` toggle, automatic color swatch preview, **Preview Vendo** selector in Cellphone View, **Push `portal.html` to MikroTik**, and **Buksan Walled Garden** buttons.
3. `/opt/aranestech/portal-mock.js` — Pass through `GET https://shop.aranestech.com/api/public/...` to real `fetch` so preview renders live shop branding and menu.
4. `/opt/aranestech/server.js` — Add `shop.aranestech.com` to `HS_WALLED_IP_HOSTS` (and `HS_WALLED_HOSTS`), and add `POST /api/files/pisowifi/push-portal`.
5. Portal templates (`ARCADE` and `CYBER` `portal.html`) — Patched cleanly via `patchPortalHtmlWithShopWidget`.
