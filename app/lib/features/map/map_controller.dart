import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../core/api/isp_api.dart';
import '../../core/location/device_compass.dart';
import '../../core/location/routing_service.dart';
import '../../core/models/map_models.dart';
import '../../core/models/ops_models.dart';
import '../../core/models/soa_models.dart';
import '../../core/offline/offline_queue.dart';
import '../../core/storage/offline_cache.dart';
import '../auth/auth_controller.dart';
import 'map_state.dart';

class MapController extends Notifier<MapState> {
  StreamSubscription<Position>? _posSub;
  StreamSubscription<double>? _compassSub;
  Timer? _livePollTimer;
  DateTime _lastPingAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _routeDirtyForPing = false;

  @override
  MapState build() {
    ref.onDispose(() {
      _posSub?.cancel();
      _compassSub?.cancel();
      _livePollTimer?.cancel();
    });
    return const MapState();
  }

  IspApi get _api => ref.read(ispApiProvider);
  OfflineCache get _cache => ref.read(offlineCacheProvider);
  RoutingService get _routing => ref.read(routingServiceProvider);

  String get _username => ref.read(currentUserProvider)?.username ?? '';

  Future<void> loadAll() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final results = await Future.wait([
        _api.getHarvest(),
        _api.getSchedule(),
        _api.getNetmapData().catchError((_) => const NetMapData()),
        _api.getOfflineVendos().catchError(
              (_) => (
                offline: const <NetMapOfflineDevice>[],
                pending: const <NetMapOfflineDevice>[],
              ),
            ),
        _api.getSalesCoinBoard().catchError((_) => const CoinBoardSnapshot()),
      ]);
      final vendos = results[0] as List<HarvestVendo>;
      final tasks = results[1] as List<ScheduleTask>;
      final netmap = results[2] as NetMapData;
      final offlinePair = results[3] as ({
        List<NetMapOfflineDevice> offline,
        List<NetMapOfflineDevice> pending,
      });
      final salesSnap = results[4] as CoinBoardSnapshot;
      final salesByKey = <String, double>{};
      for (final row in salesSnap.rows) {
        final name = row.vendoName.trim().toLowerCase();
        if (name.isEmpty) continue;
        final rid = row.routerId.trim().toLowerCase();
        salesByKey['$rid|$name'] = row.today.amount;
        salesByKey.putIfAbsent(name, () => row.today.amount);
      }
      final nowIso = DateTime.now().toUtc().toIso8601String();
      if (_username.isNotEmpty) {
        unawaited(_cache.saveSnapshot(
          username: _username,
          vendos: vendos,
          tasks: tasks,
          netmapNodes: netmap.nodes,
          netmapLinks: netmap.links,
          netmapRoles: netmap.roles,
        ));
      }
      state = state.copyWith(
        loading: false,
        offlineMode: false,
        lastLoadedAtIso: nowIso,
        vendos: vendos,
        tasks: tasks,
        netmapNodes: netmap.nodes,
        netmapLinks: netmap.links,
        netmapRoles: netmap.roles,
        offlineDevices: offlinePair.offline,
        pendingDevices: offlinePair.pending,
        todaySalesByKey: salesByKey,
        clearError: true,
      );
      unawaited(refreshLiveGps());
      if (ref.read(offlineQueueControllerProvider).hasPending) {
        unawaited(
          ref.read(offlineQueueControllerProvider.notifier).syncNow().then((r) {
            if (r.synced > 0) loadAll();
          }),
        );
      }
    } on IspApiException catch (e) {
      await _fallbackToCache(e.message);
    } catch (_) {
      await _fallbackToCache('Walang internet connection. Offline cache ang gamit.');
    }
  }

  Future<void> _fallbackToCache(String errorMessage) async {
    final snap = _username.isNotEmpty
        ? await _cache.loadSnapshot(_username)
        : const CachedMapSnapshot();
    if (snap.hasAny) {
      state = state.copyWith(
        loading: false,
        offlineMode: true,
        lastLoadedAtIso: snap.savedAtIso,
        vendos: snap.vendos,
        tasks: snap.tasks,
        netmapNodes: snap.netmapNodes,
        netmapLinks: snap.netmapLinks,
        netmapRoles: snap.netmapRoles,
        error: 'Offline mode — huling saved data ang nakikita.',
      );
    } else {
      state = state.copyWith(
        loading: false,
        offlineMode: true,
        error: errorMessage,
      );
    }
  }

  void startLivePolling() {
    _livePollTimer?.cancel();
    unawaited(refreshLiveGps());
    _livePollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => unawaited(refreshLiveGps()),
    );
    _compassSub ??= deviceCompassStream().listen((deg) {
      if ((state.mySpeed ?? 0) < 1.5) {
        state = state.copyWith(myHeading: deg);
      }
    });
  }

  void stopLivePolling() {
    _livePollTimer?.cancel();
    _livePollTimer = null;
  }

  Future<void> refreshLiveGps() async {
    if (ref.read(currentUserProvider) == null) return;
    try {
      final pings = await _api.getLiveGps();
      state = state.copyWith(staffPings: pings);
    } catch (_) {
      // Keep last known staff pings on transient network errors.
    }
  }

  void setFilter(MapFilter filter) {
    state = state.copyWith(filter: filter);
  }

  void toggleNetmapLayer() {
    state = state.copyWith(showNetmapLayer: !state.showNetmapLayer);
  }

  void followStaff(String? username) {
    if (username == null || username.isEmpty || state.followedStaffUsername == username) {
      state = state.copyWith(clearFollowedStaff: true);
    } else {
      state = state.copyWith(followedStaffUsername: username);
    }
  }

  void beginPickOnMap(MapTarget target) {
    state = state.copyWith(pickingPinFor: target);
  }

  void cancelPickOnMap() {
    state = state.copyWith(clearPickingPin: true);
  }

  Future<bool> _ensureLocationPermission() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        state = state.copyWith(gpsError: 'I-ON muna ang GPS / Location ng phone.');
        return false;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        state = state.copyWith(gpsError: 'Kailangan ng Location permission.');
        return false;
      }
      state = state.copyWith(clearGpsError: true);
      return true;
    } catch (_) {
      state = state.copyWith(gpsError: 'Hindi ma-access ang GPS ng device.');
      return false;
    }
  }

  Future<LatLng?> acquireCurrentPosition() async {
    if (!await _ensureLocationPermission()) return null;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final ll = LatLng(pos.latitude, pos.longitude);
      state = state.copyWith(
        myPosition: ll,
        myHeading: pos.heading.isFinite && pos.heading >= 0 ? pos.heading : state.myHeading,
        mySpeed: pos.speed.isFinite && pos.speed >= 0 ? pos.speed : 0,
        myAccuracy: pos.accuracy.isFinite ? pos.accuracy : null,
      );
      return ll;
    } catch (_) {
      state = state.copyWith(gpsError: 'Hindi makuha ang current GPS fix.');
      return null;
    }
  }

  Future<void> toggleGpsSharing(bool enabled) async {
    if (!enabled) {
      await _posSub?.cancel();
      _posSub = null;
      state = state.copyWith(gpsSharingEnabled: false, clearGpsError: true);
      await _api.stopGps();
      await refreshLiveGps();
      return;
    }

    if (!await _ensureLocationPermission()) {
      state = state.copyWith(gpsSharingEnabled: false);
      return;
    }

    final LocationSettings settings;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
        intervalDuration: const Duration(seconds: 4),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'AranesTech GPS Active',
          notificationText: 'Nagse-share ng live field location sa Admin.',
          enableWakeLock: true,
        ),
      );
    } else {
      settings = const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      );
    }

    state = state.copyWith(gpsSharingEnabled: true, clearGpsError: true);
    await _posSub?.cancel();
    _posSub = Geolocator.getPositionStream(locationSettings: settings).listen(
      _onPositionUpdate,
      onError: (_) {
        state = state.copyWith(gpsError: 'Naputol ang GPS signal.');
      },
    );

    final initial = await acquireCurrentPosition();
    if (initial != null) {
      await _sendPing(initial, force: true);
    }
  }

  void _onPositionUpdate(Position pos) {
    final ll = LatLng(pos.latitude, pos.longitude);
    final heading = (pos.heading.isFinite && pos.heading >= 0 && pos.speed > 1.0)
        ? pos.heading
        : state.myHeading;
    state = state.copyWith(
      myPosition: ll,
      myHeading: heading,
      mySpeed: pos.speed.isFinite && pos.speed >= 0 ? pos.speed : 0,
      myAccuracy: pos.accuracy.isFinite ? pos.accuracy : null,
    );

    final nav = state.activeNav;
    if (nav != null && nav.target.coord != null) {
      final rem = distanceMetersBetween(ll, nav.target.coord!.toLatLng());
      final speed = (pos.speed.isFinite && pos.speed > 2) ? pos.speed : 8.3;
      state = state.copyWith(
        activeNav: nav.copyWith(
          distanceMeters: rem,
          durationSeconds: rem / speed,
        ),
      );
    }

    if (state.gpsSharingEnabled) {
      unawaited(_sendPing(ll));
    }
  }

  Future<void> _sendPing(LatLng ll, {bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        !_routeDirtyForPing &&
        now.difference(_lastPingAt).inMilliseconds < 3800) {
      return;
    }
    _lastPingAt = now;
    _routeDirtyForPing = false;
    final nav = state.activeNav;
    await _api.pingGps(
      lat: ll.latitude,
      lng: ll.longitude,
      heading: state.myHeading,
      speed: state.mySpeed,
      accuracy: state.myAccuracy,
      targetKind: nav?.target.kindWireName ?? '',
      targetId: nav?.target.id ?? '',
      targetLabel: nav?.target.title ?? '',
      destinationLat: nav?.target.coord?.lat,
      destinationLng: nav?.target.coord?.lng,
      routePoints: nav != null ? simplifyRouteForPing(nav.routePoints) : const [],
    );
  }

  Future<void> startNavigation(MapTarget target) async {
    final dest = target.coord;
    if (dest == null) return;
    final origin = state.myPosition ?? await acquireCurrentPosition();
    if (origin == null) return;

    final route = await _routing.fetchRoute(
      origin: origin,
      destination: dest.toLatLng(),
    );
    _routeDirtyForPing = true;
    state = state.copyWith(
      activeNav: ActiveNavigation(
        target: target,
        routePoints: route.points,
        distanceMeters: route.distanceMeters,
        durationSeconds: route.durationSeconds,
        isOfflineFallback: route.isOfflineFallback,
      ),
    );
    if (!state.gpsSharingEnabled) {
      await toggleGpsSharing(true);
    } else {
      await _sendPing(origin, force: true);
    }
  }

  void stopNavigation() {
    _routeDirtyForPing = true;
    state = state.copyWith(clearActiveNav: true);
    if (state.gpsSharingEnabled && state.myPosition != null) {
      unawaited(_sendPing(state.myPosition!, force: true));
    }
  }

  Future<String?> saveTargetCoord(MapTarget target, GeoCoord coord) async {
    final coordStr = coord.toMapCoordString();
    Future<String> queuePinOffline() async {
      await ref.read(offlineQueueControllerProvider.notifier).enqueuePinCoord(
            targetKind: target.isJob ? 'job' : 'customer',
            targetId: target.id,
            targetTitle: target.title,
            lat: coord.lat,
            lng: coord.lng,
          );
      state = state.copyWith(clearPickingPin: true);
      return 'QUEUED_OFFLINE:Na-save ang GPS pin sa Offline Queue!';
    }

    if (state.offlineMode) {
      return queuePinOffline();
    }
    try {
      if (target.isJob) {
        final saved = await _api.updateJobCoord(jobId: target.id, mapCoord: coordStr);
        state = state.copyWith(
          tasks: state.tasks
              .map((t) => t.jobId == target.id ? t.copyWith(mapCoord: saved) : t)
              .toList(),
          clearPickingPin: true,
        );
      } else {
        final saved = await _api.updateCustomerCoord(
          username: target.id,
          mapCoord: coordStr,
        );
        state = state.copyWith(
          vendos: state.vendos
              .map((v) => v.username == target.id ? v.copyWith(mapCoord: saved) : v)
              .toList(),
          tasks: state.tasks
              .map((t) => (!t.isJob && t.username == target.id)
                  ? t.copyWith(mapCoord: saved)
                  : t)
              .toList(),
          clearPickingPin: true,
        );
      }
      return null;
    } on IspApiException catch (e) {
      if (e.isNetworkError) return queuePinOffline();
      return e.message;
    } catch (_) {
      return queuePinOffline();
    }
  }

  Future<String?> pinTargetWithCurrentGps(MapTarget target) async {
    final ll = await acquireCurrentPosition();
    if (ll == null) {
      return state.gpsError ?? 'Hindi makuha ang current GPS location.';
    }
    return saveTargetCoord(target, GeoCoord(ll.latitude, ll.longitude));
  }

  SoaRecord? takeLastPaymentSoa() => _api.takeLastPaymentSoa();

  Future<String?> recordCustomerPayment({
    required String username,
    required double amount,
  }) async {
    try {
      await _api.recordCustomerPayment(username: username, amount: amount);
      await loadAll();
      return null;
    } on IspApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Hindi ma-record ang bayad.';
    }
  }

  Future<String?> markJobDone(String jobId) async {
    try {
      await _api.markJobDone(jobId: jobId, done: true);
      await loadAll();
      return null;
    } on IspApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Hindi ma-markahan na tapos ang trabaho.';
    }
  }

  Future<DiagnoseResult> runDiagnose({
    required String routerId,
    String vendoDeviceId = '',
    String vendoIp = '',
    String vendoName = '',
    String ipBlock = '',
  }) async {
    final result = await _api.diagnoseTarget(
      routerId: routerId,
      vendoDeviceId: vendoDeviceId,
      vendoIp: vendoIp,
      vendoName: vendoName,
      ipBlock: ipBlock,
    );
    final key = vendoDeviceId.isNotEmpty ? vendoDeviceId : 'router:$routerId';
    final updated = Map<String, DiagnoseResult>.from(state.diagnosedResults);
    updated[key] = result;
    state = state.copyWith(diagnosedResults: updated);
    if (result.statusChanged) {
      unawaited(
        _api.getOfflineVendos().then((pair) {
          state = state.copyWith(
            offlineDevices: pair.offline,
            pendingDevices: pair.pending,
          );
        }).catchError((_) {}),
      );
    }
    return result;
  }

  Future<HarvestSubmitResult> submitHarvest({
    required String username,
    required double coins,
    required double charged,
    required double internet,
    required String at,
    required String reqId,
    String notes = '',
  }) async {
    final result = await _api.submitHarvest(
      username: username,
      coins: coins,
      charged: charged,
      internet: internet,
      at: at,
      reqId: reqId,
      notes: notes,
    );
    await loadAll();
    return result;
  }
}

final mapControllerProvider =
    NotifierProvider<MapController, MapState>(MapController.new);
