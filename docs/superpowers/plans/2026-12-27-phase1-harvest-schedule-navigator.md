# AranesTech ISP Management App (Phase 1) Implementation Plan

1. Initialize `C:\Users\Admin\Desktop\AranesTechAPP` repo, docs, and Flutter Android/Web scaffold (`com.aranestech.isp_app`, display name `AranesTech`).
2. Build, unit-test, and deploy isolated backend delta (`isp-app-routes.js` + minimal `server.js` hook) to `/opt/aranestech` with timestamped `.bak` backup and live health checks.
3. Implement Flutter core: config, `IspUser` permissions, map/schedule/netmap/GPS models, secure auth storage, offline cache, Dio API client, OSRM routing service, compass & external Google Maps launcher.
4. Implement AuthController, LoginScreen, Light/Dark theme controller, role-aware 5-tab AppShell, and ProfileScreen.
5. Implement MapState, MapController (4s GPS polling, Android foreground location service, OSRM navigation, GPS pinning, Harvest submit), TaskDetailSheet, LogHarvestSheet (UUID `reqId` idempotency), TaskListSheet, NavigationHud, and MapScreen.
6. Run backend tests, live Droplet checks, `flutter analyze`, full `flutter test`, and verify both repos' git status.
