import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_map/flutter_map.dart' hide MapController;
import 'package:flutter_map/flutter_map.dart' as fm show MapController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/isp_api.dart';
import '../../core/config.dart';
import '../../core/models/map_models.dart';
import '../../core/offline/offline_queue.dart';
import '../../core/platform/external_nav.dart';
import '../auth/auth_controller.dart';
import '../ops/assign_job_sheet.dart';
import '../ops/offline_queue_screen.dart';
import '../soa/cash_receipt_sheet.dart';
import 'map_controller.dart';
import 'map_state.dart';
import 'widgets/diagnose_sheet.dart';
import 'widgets/log_harvest_sheet.dart';
import 'widgets/navigation_hud.dart';
import 'widgets/task_detail_sheet.dart';
import 'widgets/task_list_sheet.dart';

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final _mapCtrl = _MapViewCtrl();
  static const _defaultCenter = LatLng(13.42, 123.42); // Camarines Sur / Iriga area

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      final ctrl = ref.read(mapControllerProvider.notifier);
      ctrl.loadAll();
      ctrl.startLivePolling();
    });
  }

  @override
  void dispose() {
    ref.read(mapControllerProvider.notifier).stopLivePolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final cfg = ref.watch(appConfigProvider);
    final state = ref.watch(mapControllerProvider);
    final pendingSyncCount = ref.watch(offlineQueueControllerProvider).pendingCount;
    final ctrl = ref.read(mapControllerProvider.notifier);
    final cs = Theme.of(context).colorScheme;

    if (user == null) {
      return const Scaffold(body: Center(child: Text('Not signed in')));
    }

    final targets = state.filteredTargets();
    final pinnedTargets = targets.where((t) => t.hasCoord).toList();
    final topology = state.netmapTopology;
    final coveredVendoDeviceIds = <String>{
      for (final t in pinnedTargets)
        if (t.vendo != null && t.vendo!.linkRef.trim().isNotEmpty)
          t.vendo!.linkRef.trim(),
    };
    final netmapDisplayPins = state.showNetmapLayer
        ? topology.pins.values
            .where(
              (p) =>
                  p.node != null &&
                  (p.vendoDeviceId.isEmpty ||
                      !coveredVendoDeviceIds.contains(p.vendoDeviceId)),
            )
            .toList()
        : const <NetMapPin>[];
    final followed = state.followedStaff;
    final staffMarkers = user.isAdmin ? state.staffPings : const <StaffGpsPing>[];

    final polylines = <Polyline>[
      if (state.showNetmapLayer)
        for (final conn in topology.connections)
          Polyline(
            points: [conn.from, conn.to],
            strokeWidth: conn.broken ? 3.5 : (conn.warning ? 3.0 : 2.5),
            pattern: conn.broken
                ? StrokePattern.dashed(segments: const [8, 6])
                : const StrokePattern.solid(),
            color: conn.broken
                ? Colors.red.shade600
                : (conn.warning
                    ? Colors.orange.shade700
                    : const Color(0xFF1E3A8A).withValues(alpha: 0.72)),
          ),
      if (state.activeNav != null && state.activeNav!.routePoints.length >= 2)
        Polyline(
          points: state.activeNav!.routePoints,
          strokeWidth: 5,
          color: Colors.blue.shade700,
        ),
      if (user.isAdmin && followed != null && followed.routePoints.length >= 2)
        Polyline(
          points: followed.routePoints,
          strokeWidth: 4,
          color: Colors.deepOrange.shade600,
        ),
      if (user.isAdmin &&
          followed != null &&
          followed.routePoints.length < 2 &&
          followed.hasDestination)
        Polyline(
          points: [
            followed.toLatLng(),
            LatLng(followed.destinationLat!, followed.destinationLng!),
          ],
          strokeWidth: 3,
          color: Colors.deepOrange.shade400,
        ),
    ];

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapCtrl.controller,
            options: MapOptions(
              initialCenter: state.myPosition ?? _defaultCenter,
              initialZoom: 12.5,
              onTap: (_, latLng) async {
                final picking = state.pickingPinFor;
                if (picking != null) {
                  final messenger = ScaffoldMessenger.of(context);
                  final err = await ctrl.saveTargetCoord(
                    picking,
                    GeoCoord(latLng.latitude, latLng.longitude),
                  );
                  if (!mounted) return;
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        err ?? 'Saved GPS for ${picking.title}!',
                      ),
                    ),
                  );
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: cfg.tileUrlTemplate,
                userAgentPackageName: 'com.aranestech.isp_app',
              ),
              if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
              if (state.showNetmapLayer && topology.connections.isNotEmpty)
                MarkerLayer(
                  markers: [
                    for (final conn in topology.connections)
                      _buildArrowMarker(conn),
                  ],
                ),
              if (netmapDisplayPins.isNotEmpty)
                MarkerLayer(
                  markers: netmapDisplayPins
                      .map(
                        (pin) => Marker(
                          point: pin.point,
                          width: 112,
                          height: 52,
                          child: GestureDetector(
                            onTap: () => _openNetMapNodeSheet(
                              context,
                              pin,
                              topology,
                              ctrl,
                            ),
                            child: _NetMapNodePin(
                              pin: pin,
                              isFaultOrigin: topology.isOrigin(pin.key),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              MarkerLayer(
                markers: [
                  for (final t in pinnedTargets)
                    () {
                      final nmPin = t.vendo != null
                          ? topology.pinForVendo(t.vendo!)
                          : null;
                      final todaySales = t.vendo != null
                          ? state.todaySalesForVendo(t.vendo!)
                          : null;
                      return Marker(
                        point: t.coord!.toLatLng(),
                        width: 124,
                        height: 60,
                        child: GestureDetector(
                          onTap: () => _openTargetSheet(context, t, user),
                          child: _TargetPin(
                            target: t,
                            todaySales: todaySales,
                            isOffline: nmPin?.offline ?? false,
                            isWarning: nmPin?.warning ?? false,
                            isFaultOrigin: nmPin != null &&
                                topology.isOrigin(nmPin.key),
                          ),
                        ),
                      );
                    }(),
                  if (state.myPosition != null)
                    Marker(
                      point: state.myPosition!,
                      width: 36,
                      height: 36,
                      child: _OwnLocationDot(heading: state.myHeading),
                    ),
                  for (final s in staffMarkers)
                    Marker(
                      point: s.toLatLng(),
                      width: 110,
                      height: 54,
                      child: GestureDetector(
                        onTap: () {
                          ctrl.followStaff(s.username);
                          _mapCtrl.move(s.toLatLng(), 15);
                        },
                        child: _StaffLiveMarker(
                          ping: s,
                          selected: state.followedStaffUsername == s.username,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          // Top bar: Navigation HUD or standard status controls.
          Positioned(
            top: MediaQuery.paddingOf(context).top + 10,
            left: 12,
            right: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.activeNav != null)
                  NavigationHud(
                    nav: state.activeNav!,
                    headingDegrees: state.myHeading,
                    onStop: ctrl.stopNavigation,
                  )
                else
                  Row(
                    children: [
                      _HudPill(
                        icon: state.gpsSharingEnabled
                            ? Icons.gps_fixed
                            : Icons.gps_off,
                        label: state.gpsSharingEnabled ? 'GPS ON' : 'GPS OFF',
                        color: state.gpsSharingEnabled
                            ? Colors.green.shade700
                            : cs.surfaceContainerHighest,
                        foreground: state.gpsSharingEnabled
                            ? Colors.white
                            : cs.onSurface,
                        onTap: () => ctrl.toggleGpsSharing(!state.gpsSharingEnabled),
                      ),
                      const SizedBox(width: 8),
                      if (user.isAdmin)
                        _HudPill(
                          icon: Icons.people_outline,
                          label: '${staffMarkers.length} Staff',
                          color: cs.primaryContainer,
                          foreground: cs.onPrimaryContainer,
                          onTap: () => _openStaffList(context, state.staffPings),
                        ),
                      const Spacer(),
                      _HudPill(
                        icon: Icons.hub_outlined,
                        label: topology.origins.isNotEmpty
                            ? 'NetMap (${topology.origins.length} off)'
                            : (topology.warnings.isNotEmpty
                                ? 'NetMap (${topology.warnings.length} !)'
                                : 'NetMap'),
                        color: !state.showNetmapLayer
                            ? cs.surface
                            : (topology.origins.isNotEmpty
                                ? Colors.red.shade700
                                : (topology.warnings.isNotEmpty
                                    ? Colors.orange.shade800
                                    : Colors.indigo.shade600)),
                        foreground: state.showNetmapLayer
                            ? Colors.white
                            : cs.onSurface,
                        onTap: ctrl.toggleNetmapLayer,
                      ),
                    ],
                  ),
                if (pendingSyncCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Material(
                      color: Colors.orange.shade800,
                      borderRadius: BorderRadius.circular(10),
                      elevation: 2,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const OfflineQueueScreen(),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cloud_upload_outlined,
                                color: Colors.white,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '$pendingSyncCount Pending Sync — i-tap para tingnan o i-sync',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                color: Colors.white,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (state.showNetmapLayer &&
                    (topology.origins.isNotEmpty ||
                        topology.warnings.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Material(
                      color: topology.origins.isNotEmpty
                          ? Colors.red.shade700
                          : Colors.orange.shade800,
                      borderRadius: BorderRadius.circular(10),
                      elevation: 2,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () =>
                            _openOutageSheet(context, topology, ctrl),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Row(
                            children: [
                              Icon(
                                topology.origins.isNotEmpty
                                    ? Icons.error_outline
                                    : Icons.warning_amber_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  topology.origins.isNotEmpty
                                      ? 'Putol mula sa: ${topology.origins.map((o) => o.name).take(2).join(', ')}'
                                          '${topology.origins.length > 2 ? ' +${topology.origins.length - 2}' : ''}'
                                          '${topology.downstream.isNotEmpty ? ' (+${topology.downstream.length} apektado)' : ''}'
                                      : 'Hindi ma-ping (<30m): ${topology.warnings.length} vendo',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                color: Colors.white,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (state.offlineMode)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Material(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        child: Text(
                          'Offline mode — cached data ang nakikita (Harvest disabled).',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.amber.shade900,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (state.pickingPinFor != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Material(
                      color: Colors.deepPurple.shade700,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            const Icon(Icons.touch_app,
                                color: Colors.white, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Tap map para i-pin: ${state.pickingPinFor!.title}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: ctrl.cancelPickOnMap,
                              child: const Text(
                                'Cancel',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (state.gpsError != null && state.gpsError!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Material(
                      color: cs.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        child: Text(
                          state.gpsError!,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onErrorContainer,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Right side quick action buttons.
          Positioned(
            right: 12,
            bottom: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: 'map-refresh-fab',
                  tooltip: 'Refresh',
                  onPressed: state.loading ? null : ctrl.loadAll,
                  child: state.loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'map-recenter-fab',
                  tooltip: 'My Location',
                  onPressed: () async {
                    final ll = state.myPosition ?? await ctrl.acquireCurrentPosition();
                    if (ll != null) {
                      _mapCtrl.move(ll, 15.5);
                    }
                  },
                  child: const Icon(Icons.my_location),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.extended(
                  heroTag: 'map-tasks-fab',
                  onPressed: () => _openTaskList(context, state, user),
                  icon: const Icon(Icons.checklist_rounded),
                  label: Text('Tasks (${state.allTargets.length})'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openTargetSheet(BuildContext context, MapTarget target, user) {
    final ctrl = ref.read(mapControllerProvider.notifier);
    final st = ref.read(mapControllerProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) {
        final topology = st.netmapTopology;
        final nmPin = target.vendo != null
            ? topology.pinForVendo(target.vendo!)
            : topology.pins['c:${target.id}'];
        final nmParent = nmPin != null ? topology.parentOf(nmPin.key) : null;
        final nmChildren =
            nmPin != null ? topology.childrenOf(nmPin.key) : const <NetMapPin>[];
        final faultOrigin = (nmPin != null && nmPin.offline)
            ? topology.rootOfflineAncestor(nmPin.key)
            : null;
        final isFaultOrigin = nmPin != null && topology.isOrigin(nmPin.key);
        final todaySales = target.vendo != null
            ? st.todaySalesForVendo(target.vendo!)
            : null;
        final diagRouterId = (target.vendo?.routerId.isNotEmpty ?? false)
            ? target.vendo!.routerId
            : (nmPin?.routerId ?? '');
        final diagVendoId = (target.vendo?.linkRef.isNotEmpty ?? false)
            ? target.vendo!.linkRef
            : (nmPin?.vendoDeviceId ?? '');
        final diagVendoIp = target.vendo?.vendoIp ?? '';
        final highlightDiag =
            isFaultOrigin || (nmPin?.offline ?? false) || (nmPin?.warning ?? false);

        return TaskDetailSheet(
          target: target,
          user: user,
          isOffline: st.offlineMode,
          allowOfflineQueue: true,
          netmapPin: nmPin,
          netmapParent: nmParent,
          netmapChildren: nmChildren,
          faultOrigin: faultOrigin,
          isFaultOrigin: isFaultOrigin,
          todaySales: todaySales,
          highlightDiagnose: highlightDiag,
          onDiagnose: diagRouterId.isEmpty
              ? null
              : () => _openDiagnoseSheet(
                    context,
                    title: target.title,
                    routerId: diagRouterId,
                    vendoDeviceId: diagVendoId,
                    vendoIp: diagVendoIp,
                    vendoName: target.title,
                    ipBlock: nmPin?.node?.ipBlock ?? '',
                    onNavigate: target.hasCoord
                        ? () async {
                            await ctrl.startNavigation(target);
                            _mapCtrl.move(target.coord!.toLatLng(), 14.5);
                          }
                        : null,
                  ),
          onNavigate: () async {
            await ctrl.startNavigation(target);
            if (target.hasCoord) {
              _mapCtrl.move(target.coord!.toLatLng(), 14.5);
            }
          },
          onPinCurrentGps: () async {
            final messenger = ScaffoldMessenger.of(this.context);
            final err = await ctrl.pinTargetWithCurrentGps(target);
            if (!mounted) return;
            messenger.showSnackBar(
              SnackBar(content: Text(err ?? 'Updated GPS for ${target.title}!')),
            );
          },
          onPickOnMap: () => ctrl.beginPickOnMap(target),
          onLogHarvest: target.vendo == null
              ? null
              : () => _openHarvestSheet(context, target.vendo!),
          onMarkJobDone: !target.isJob
              ? null
              : () => _confirmMarkJobDone(target),
          onRecordPayment: (target.kind == MapTargetKind.billing ||
                  (target.vendo != null && !target.vendo!.isPercentage))
              ? () => _openRecordPaymentDialog(target)
              : null,
        );
      },
    );
  }

  Future<void> _openRecordPaymentDialog(MapTarget target) async {
    final defaultAmt = (target.task?.dueTotal ?? 0) > 0
        ? target.task!.dueTotal.toStringAsFixed(0)
        : (target.task?.amount ?? '');
    final chosen = await showDialog<double>(
      context: context,
      builder: (_) => _CashPaymentDialog(
        title: target.title,
        initialAmount: defaultAmt,
      ),
    );
    if (chosen == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final stNow = ref.read(mapControllerProvider);
    if (stNow.offlineMode) {
      await ref.read(offlineQueueControllerProvider.notifier).enqueueCashPayment(
            username: target.id,
            displayName: target.title,
            amount: chosen,
          );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Cash ₱${chosen.toStringAsFixed(0)} naka-save sa Offline Queue!',
          ),
        ),
      );
      return;
    }
    final err = await ref.read(mapControllerProvider.notifier).recordCustomerPayment(
          username: target.id,
          amount: chosen,
        );
    if (!mounted) return;
    if (err == null) {
      final soa = ref.read(mapControllerProvider.notifier).takeLastPaymentSoa();
      if (soa != null) {
        await showCashReceiptSheet(context, ref, soa);
        return;
      }
    } else if (err.toLowerCase().contains('internet') ||
        err.toLowerCase().contains('connect')) {
      await ref.read(offlineQueueControllerProvider.notifier).enqueueCashPayment(
            username: target.id,
            displayName: target.title,
            amount: chosen,
          );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Walang signal — ₱${chosen.toStringAsFixed(0)} naka-save sa Offline Queue!',
          ),
        ),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          err ?? 'Recorded ₱${chosen.toStringAsFixed(0)} for ${target.title}!',
        ),
      ),
    );
  }

  Future<void> _confirmMarkJobDone(MapTarget target) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Mark as Tapos?'),
        content: Text(
          'Markahan bang Tapos ang trabahong "${target.title}"? Aalisin ito sa Schedule list.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx, true),
            child: const Text('Mark Tapos'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final err = await ref.read(mapControllerProvider.notifier).markJobDone(target.id);
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text(err ?? 'Marked as Tapos: ${target.title}')),
    );
  }

  Marker _buildArrowMarker(NetMapConnection conn) {
    final mid = LatLng(
      (conn.from.latitude + conn.to.latitude) / 2,
      (conn.from.longitude + conn.to.longitude) / 2,
    );
    final dy = conn.to.latitude - conn.from.latitude;
    final dx = (conn.to.longitude - conn.from.longitude) *
        math.cos(conn.from.latitude * math.pi / 180);
    // Icons.play_arrow points right (+X). Screen Y points down, so invert dy.
    final angle = math.atan2(-dy, dx);
    final color = conn.broken
        ? Colors.red.shade700
        : (conn.warning ? Colors.orange.shade800 : const Color(0xFF1E3A8A));
    return Marker(
      point: mid,
      width: 18,
      height: 18,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: angle,
          child: Icon(
            Icons.play_arrow,
            size: 16,
            color: color,
          ),
        ),
      ),
    );
  }

  void _openDiagnoseSheet(
    BuildContext context, {
    required String title,
    required String routerId,
    String vendoDeviceId = '',
    String vendoIp = '',
    String vendoName = '',
    String ipBlock = '',
    VoidCallback? onNavigate,
  }) {
    final ctrl = ref.read(mapControllerProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DiagnoseSheet(
        title: title,
        onRunDiagnose: () => ctrl.runDiagnose(
          routerId: routerId,
          vendoDeviceId: vendoDeviceId,
          vendoIp: vendoIp,
          vendoName: vendoName,
          ipBlock: ipBlock,
        ),
        onNavigate: onNavigate,
      ),
    );
  }

  void _openNetMapNodeSheet(
    BuildContext context,
    NetMapPin pin,
    NetMapBreakReport topology,
    MapController ctrl,
  ) {
    final parent = topology.parentOf(pin.key);
    final children = topology.childrenOf(pin.key);
    final origin = pin.offline ? topology.rootOfflineAncestor(pin.key) : null;
    final isOrigin = topology.isOrigin(pin.key);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                pin.name,
                style: Theme.of(ctx)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                pin.kindLabel,
                style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 10),
              if (isOrigin)
                _SheetStatusBanner(
                  color: Colors.red.shade700,
                  icon: Icons.error_outline,
                  text: pin.offlineMinutes > 0
                      ? 'Pinagmulan ng putol — offline ${pin.offlineMinutes}m'
                      : 'Pinagmulan ng putol (Offline)',
                )
              else if (origin != null)
                _SheetStatusBanner(
                  color: Colors.red.shade700,
                  icon: Icons.link_off,
                  text: 'Offline — apektado sa ilalim ng ${origin.name}',
                )
              else if (pin.warning)
                _SheetStatusBanner(
                  color: Colors.orange.shade800,
                  icon: Icons.warning_amber_rounded,
                  text: 'Hindi ma-ping (${pin.offlineMinutes}m)',
                )
              else
                _SheetStatusBanner(
                  color: Colors.green.shade700,
                  icon: Icons.check_circle_outline,
                  text: 'Online / Walang putol',
                ),
              const Divider(height: 20),
              if (parent != null)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.arrow_upward,
                    color: parent.offline ? Colors.red.shade700 : null,
                  ),
                  title: const Text('Nakakabit sa'),
                  subtitle: Text(
                    '${parent.name}${parent.offline ? ' (OFFLINE)' : ''}',
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _mapCtrl.move(parent.point, 16);
                  },
                ),
              if (children.isNotEmpty)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.arrow_downward),
                  title: Text('Mga nakakabit dito (${children.length})'),
                  subtitle: Text(
                    children.map((c) => c.name).join(', '),
                  ),
                ),
              if (pin.note.isNotEmpty)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notes),
                  title: const Text('Note'),
                  subtitle: Text(pin.note),
                ),
              const SizedBox(height: 12),
              if (pin.routerId.isNotEmpty) ...[
                if (isOrigin || pin.offline || pin.warning)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: (pin.warning && !isOrigin)
                          ? Colors.orange.shade800
                          : Colors.red.shade700,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openDiagnoseSheet(
                        context,
                        title: pin.name,
                        routerId: pin.routerId,
                        vendoDeviceId: pin.vendoDeviceId,
                        vendoName: pin.name,
                        ipBlock: pin.node?.ipBlock ?? '',
                      );
                    },
                    icon: const Icon(Icons.troubleshoot),
                    label: const Text('Diagnose Now'),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openDiagnoseSheet(
                        context,
                        title: pin.name,
                        routerId: pin.routerId,
                        vendoDeviceId: pin.vendoDeviceId,
                        vendoName: pin.name,
                        ipBlock: pin.node?.ipBlock ?? '',
                      );
                    },
                    icon: const Icon(Icons.troubleshoot, size: 18),
                    label: const Text('Diagnose'),
                  ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await ctrl.startNavigation(
                          MapTarget(
                            kind: MapTargetKind.trabaho,
                            id: pin.key,
                            title: pin.name,
                            subtitle: pin.kindLabel,
                            coord: GeoCoord(
                              pin.point.latitude,
                              pin.point.longitude,
                            ),
                          ),
                        );
                        _mapCtrl.move(pin.point, 15.5);
                      },
                      icon: const Icon(Icons.navigation_rounded),
                      label: const Text('Navigate'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => openGoogleMapsNavigation(
                      lat: pin.point.latitude,
                      lng: pin.point.longitude,
                      label: pin.name,
                    ),
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Google Maps'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openOutageSheet(
    BuildContext context,
    NetMapBreakReport topology,
    MapController ctrl,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        minChildSize: 0.3,
        maxChildSize: 0.85,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'NetMap Outage Trace',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Unahin puntahan ang Pinagmulan ng Putol — ang mga naka-lista sa Apektado ay susunod lang kapag bumalik ito.',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            if (topology.origins.isNotEmpty) ...[
              Text(
                'Pinagmulan ng Putol (${topology.origins.length})',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.red.shade700,
                ),
              ),
              const SizedBox(height: 6),
              for (final o in topology.origins)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.red.shade700,
                      child: const Icon(
                        Icons.error_outline,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      o.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${o.kindLabel}${o.offlineMinutes > 0 ? ' · Offline ${o.offlineMinutes}m' : ' · Offline'}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Focus on map',
                          icon: const Icon(Icons.center_focus_strong),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _mapCtrl.move(o.point, 16);
                          },
                        ),
                        IconButton(
                          tooltip: 'Navigate',
                          icon: const Icon(Icons.navigation_rounded),
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await ctrl.startNavigation(
                              MapTarget(
                                kind: MapTargetKind.trabaho,
                                id: o.key,
                                title: o.name,
                                subtitle: o.kindLabel,
                                coord: GeoCoord(
                                  o.point.latitude,
                                  o.point.longitude,
                                ),
                              ),
                            );
                            _mapCtrl.move(o.point, 15.5);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            if (topology.downstream.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Apektado / Downstream (${topology.downstream.length})',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              for (final d in topology.downstream)
                ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.link_off,
                    color: Colors.red.shade400,
                    size: 18,
                  ),
                  title: Text(d.pin.name),
                  subtitle: Text('Sa ilalim ng ${d.origin.name}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(ctx);
                    _mapCtrl.move(d.pin.point, 16);
                  },
                ),
            ],
            if (topology.warnings.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Hindi ma-ping < 30m (${topology.warnings.length})',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.orange.shade800,
                ),
              ),
              const SizedBox(height: 6),
              for (final w in topology.warnings)
                ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.orange.shade800,
                    size: 18,
                  ),
                  title: Text(w.name),
                  subtitle: Text('${w.kindLabel} · ${w.offlineMinutes}m'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(ctx);
                    _mapCtrl.move(w.point, 16);
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }

  void _openHarvestSheet(BuildContext context, HarvestVendo vendo) {
    final ctrl = ref.read(mapControllerProvider.notifier);
    final st = ref.read(mapControllerProvider);
    showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      builder: (_) => LogHarvestSheet(
        vendo: vendo,
        isOffline: st.offlineMode,
        onQueueOffline: ({
          required username,
          required coins,
          required charged,
          required internet,
          required at,
          required reqId,
          notes = '',
        }) =>
            ref.read(offlineQueueControllerProvider.notifier).enqueueHarvest(
          username: username,
          displayName: vendo.displayName,
          coins: coins,
          charged: charged,
          internet: internet,
          at: at,
          reqId: reqId,
          notes: notes,
        ),
        onSubmit: ({
          required username,
          required coins,
          required charged,
          required internet,
          required at,
          required reqId,
          notes = '',
        }) =>
            ctrl.submitHarvest(
          username: username,
          coins: coins,
          charged: charged,
          internet: internet,
          at: at,
          reqId: reqId,
          notes: notes,
        ),
      ),
    ).then((res) {
      if (res != null && mounted) {
        final queued = res is HarvestSubmitResult &&
            res.resetError == 'QUEUED_OFFLINE';
        ScaffoldMessenger.of(this.context).showSnackBar(
          SnackBar(
            content: Text(
              queued
                  ? 'Na-save sa Offline Queue! Magsi-sync kusa pag may signal.'
                  : 'Harvest recorded sa aranestech.com!',
            ),
          ),
        );
      }
    });
  }

  void _openTaskList(BuildContext context, MapState state, user) {
    final ctrl = ref.read(mapControllerProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TaskListSheet(
        targets: state.allTargets,
        activeFilter: state.filter,
        onFilterChanged: ctrl.setFilter,
        canPinGps: user.canPinGps && !state.offlineMode,
        onAssignJob: user.isAdmin
            ? () async {
                Navigator.pop(context);
                final ok = await showAssignJobSheet(context, ref);
                if (ok == true && mounted) {
                  await ref.read(mapControllerProvider.notifier).loadAll();
                }
              }
            : null,
        onSelectTarget: (t) {
          if (t.hasCoord) {
            _mapCtrl.move(t.coord!.toLatLng(), 15);
          }
          _openTargetSheet(context, t, user);
        },
        onNavigateTarget: (t) async {
          await ctrl.startNavigation(t);
          if (t.hasCoord) _mapCtrl.move(t.coord!.toLatLng(), 14.5);
        },
        onPinTargetGps: (t) async {
          final messenger = ScaffoldMessenger.of(this.context);
          final err = await ctrl.pinTargetWithCurrentGps(t);
          if (!mounted) return;
          messenger.showSnackBar(
            SnackBar(content: Text(err ?? 'Pinned GPS for ${t.title}!')),
          );
        },
      ),
    );
  }

  void _openStaffList(BuildContext context, List<StaffGpsPing> pings) {
    final ctrl = ref.read(mapControllerProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Live Field Staff (${pings.length})',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if (pings.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Walang active GPS ping sa ngayon.'),
                )
              else
                ...pings.map(
                  (p) => ListTile(
                    leading: CircleAvatar(
                      backgroundColor: p.stale
                          ? Colors.grey.shade400
                          : (p.sharing
                              ? Colors.green.shade700
                              : Colors.orange.shade700),
                      child: Text(
                        p.displayName[0].toUpperCase(),
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    title: Text(p.displayName),
                    subtitle: Text(
                      [
                        p.stale ? 'Stale' : (p.sharing ? 'Live' : 'Paused'),
                        if (p.targetLabel.isNotEmpty) '→ ${p.targetLabel}',
                      ].join(' · '),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      ctrl.followStaff(p.username);
                      _mapCtrl.move(p.toLatLng(), 15);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thin wrapper around flutter_map's MapController so we don't collide with our
/// Riverpod MapController name.
class _MapViewCtrl {
  final controller = fm.MapController();

  void move(LatLng center, double zoom) {
    try {
      controller.move(center, zoom);
    } catch (_) {}
  }
}

// Re-alias properly above by using a helper type.
class _HudPill extends StatelessWidget {
  const _HudPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      elevation: 2,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: foreground),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TargetPin extends StatelessWidget {
  const _TargetPin({
    required this.target,
    this.todaySales,
    this.isOffline = false,
    this.isWarning = false,
    this.isFaultOrigin = false,
  });

  final MapTarget target;
  final double? todaySales;
  final bool isOffline;
  final bool isWarning;
  final bool isFaultOrigin;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final IconData icon;
    if (target.vendo != null) {
      if (isOffline) {
        bg = Colors.red.shade700;
      } else if (isWarning) {
        bg = Colors.orange.shade800;
      } else {
        final st = target.vendo!.pinStatus();
        bg = switch (st) {
          VendoPinStatus.doneToday => Colors.green.shade700,
          VendoPinStatus.due => Colors.red.shade700,
          VendoPinStatus.upcoming => Colors.orange.shade700,
          VendoPinStatus.scheduled => Colors.blue.shade700,
        };
      }
      icon = Icons.monetization_on;
    } else if (target.kind == MapTargetKind.trabaho) {
      bg = Colors.purple.shade700;
      icon = Icons.build;
    } else if (target.kind == MapTargetKind.billing) {
      bg = Colors.teal.shade700;
      icon = Icons.receipt_long;
    } else {
      bg = Colors.blueGrey.shade700;
      icon = Icons.link_off;
    }

    final shortName = target.title.split('·').first.trim();
    final labelText = target.vendo != null
        ? (isOffline
            ? '$shortName · OFF'
            : (todaySales != null
                ? '$shortName · ₱${todaySales!.toStringAsFixed(0)}'
                : shortName))
        : shortName;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isFaultOrigin
                      ? Colors.yellowAccent
                      : (isOffline ? Colors.red.shade200 : Colors.white),
                  width: isFaultOrigin || isOffline ? 3 : 2.5,
                ),
                boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black26)],
              ),
              child: Icon(icon, size: 17, color: Colors.white),
            ),
            if (isFaultOrigin)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    color: Colors.red.shade900,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: const Center(
                    child: Text(
                      '!',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        height: 1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Container(
          constraints: const BoxConstraints(maxWidth: 118),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: isOffline
                ? Colors.red.shade800.withValues(alpha: 0.92)
                : Colors.black.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            labelText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
  }
}

class _NetMapNodePin extends StatelessWidget {
  const _NetMapNodePin({required this.pin, required this.isFaultOrigin});

  final NetMapPin pin;
  final bool isFaultOrigin;

  @override
  Widget build(BuildContext context) {
    final bg = pin.offline
        ? Colors.red.shade700
        : (pin.warning
            ? Colors.orange.shade800
            : (pin.kind == 'main'
                ? const Color(0xFF1E3A8A)
                : (pin.kind == 'sub'
                    ? Colors.indigo.shade600
                    : Colors.teal.shade700)));
    final icon = switch (pin.kind) {
      'main' => Icons.hub,
      'sub' => Icons.device_hub,
      'pppoe' => Icons.router,
      _ => Icons.wifi,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isFaultOrigin ? Colors.yellowAccent : Colors.white,
                  width: isFaultOrigin ? 2.5 : 1.8,
                ),
                boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
              ),
              child: Icon(icon, size: 14, color: Colors.white),
            ),
            if (isFaultOrigin)
              Positioned(
                top: -3,
                right: -3,
                child: Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    color: Colors.red.shade900,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.2),
                  ),
                  child: const Center(
                    child: Text(
                      '!',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        height: 1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Container(
          constraints: const BoxConstraints(maxWidth: 108),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: pin.offline
                ? Colors.red.shade800.withValues(alpha: 0.92)
                : Colors.indigo.shade900.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            pin.offline ? '${pin.name} · OFF' : pin.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
  }
}

class _SheetStatusBanner extends StatelessWidget {
  const _SheetStatusBanner({
    required this.color,
    required this.icon,
    required this.text,
  });

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OwnLocationDot extends StatelessWidget {
  const _OwnLocationDot({this.heading});

  final double? heading;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        if (heading != null)
          Transform.rotate(
            angle: heading! * math.pi / 180,
            child: const Icon(
              Icons.navigation,
              size: 32,
              color: Color(0xFF1565C0),
            ),
          )
        else
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: const Color(0xFF1565C0),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
            ),
          ),
      ],
    );
  }
}

class _CashPaymentDialog extends StatefulWidget {
  const _CashPaymentDialog({required this.title, required this.initialAmount});

  final String title;
  final String initialAmount;

  @override
  State<_CashPaymentDialog> createState() => _CashPaymentDialogState();
}

class _CashPaymentDialogState extends State<_CashPaymentDialog> {
  late final TextEditingController _amtCtrl;

  @override
  void initState() {
    super.initState();
    _amtCtrl = TextEditingController(text: widget.initialAmount);
  }

  @override
  void dispose() {
    _amtCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Cash Payment · ${widget.title}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Itala ang cash payment direkta sa aranestech.com para umusad ang next due date.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amtCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Amount (₱)',
              prefixIcon: Icon(Icons.payments_outlined),
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final amt = double.tryParse(_amtCtrl.text.trim());
            if (amt == null || amt <= 0) return;
            Navigator.pop(context, amt);
          },
          child: const Text('Record Payment'),
        ),
      ],
    );
  }
}

class _StaffLiveMarker extends StatelessWidget {
  const _StaffLiveMarker({required this.ping, required this.selected});

  final StaffGpsPing ping;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final bg = ping.stale
        ? Colors.grey.shade600
        : (selected ? Colors.deepOrange.shade700 : Colors.green.shade700);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white, width: 1.5),
          ),
          child: Text(
            ping.targetLabel.isNotEmpty
                ? '${ping.displayName} → ${ping.targetLabel}'
                : ping.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: const Icon(Icons.two_wheeler, size: 11, color: Colors.white),
        ),
      ],
    );
  }
}
