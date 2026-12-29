import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_map/flutter_map.dart' hide MapController;
import 'package:flutter_map/flutter_map.dart' as fm show MapController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/config.dart';
import '../../core/models/map_models.dart';
import '../auth/auth_controller.dart';
import 'map_controller.dart';
import 'map_state.dart';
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
    final ctrl = ref.read(mapControllerProvider.notifier);
    final cs = Theme.of(context).colorScheme;

    if (user == null) {
      return const Scaffold(body: Center(child: Text('Not signed in')));
    }

    final targets = state.filteredTargets();
    final pinnedTargets = targets.where((t) => t.hasCoord).toList();
    final followed = state.followedStaff;
    final staffMarkers = user.isAdmin ? state.staffPings : const <StaffGpsPing>[];

    final polylines = <Polyline>[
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
              if (state.showNetmapLayer)
                MarkerLayer(
                  markers: state.netmapNodes
                      .map(
                        (n) => Marker(
                          point: n.toLatLng(),
                          width: 22,
                          height: 22,
                          child: Tooltip(
                            message: '${n.name} (${n.type})',
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.indigo.shade600.withValues(alpha: 0.85),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 1.5),
                              ),
                              child: const Icon(
                                Icons.hub,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              MarkerLayer(
                markers: [
                  for (final t in pinnedTargets)
                    Marker(
                      point: t.coord!.toLatLng(),
                      width: 38,
                      height: 38,
                      child: GestureDetector(
                        onTap: () => _openTargetSheet(context, t, user),
                        child: _TargetPin(target: t),
                      ),
                    ),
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
                        label: 'NetMap',
                        color: state.showNetmapLayer
                            ? Colors.indigo.shade600
                            : cs.surface,
                        foreground: state.showNetmapLayer
                            ? Colors.white
                            : cs.onSurface,
                        onTap: ctrl.toggleNetmapLayer,
                      ),
                    ],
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
      builder: (sheetCtx) => TaskDetailSheet(
        target: target,
        user: user,
        isOffline: st.offlineMode,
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
      ),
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
    final err = await ref.read(mapControllerProvider.notifier).recordCustomerPayment(
          username: target.id,
          amount: chosen,
        );
    if (!mounted) return;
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

  void _openHarvestSheet(BuildContext context, HarvestVendo vendo) {
    final ctrl = ref.read(mapControllerProvider.notifier);
    final st = ref.read(mapControllerProvider);
    showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      builder: (_) => LogHarvestSheet(
        vendo: vendo,
        isOffline: st.offlineMode,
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
        ScaffoldMessenger.of(this.context).showSnackBar(
          const SnackBar(content: Text('Harvest recorded sa aranestech.com!')),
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
  const _TargetPin({required this.target});

  final MapTarget target;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final IconData icon;
    if (target.vendo != null) {
      final st = target.vendo!.pinStatus();
      bg = switch (st) {
        VendoPinStatus.doneToday => Colors.green.shade700,
        VendoPinStatus.due => Colors.red.shade700,
        VendoPinStatus.upcoming => Colors.orange.shade700,
        VendoPinStatus.scheduled => Colors.blue.shade700,
      };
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

    return Container(
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black26)],
      ),
      child: Icon(icon, size: 18, color: Colors.white),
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
