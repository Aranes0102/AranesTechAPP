import 'package:latlong2/latlong.dart';
import '../../core/models/map_models.dart';

enum MapFilter { all, harvest, trabaho, billing, unbind, noGps }

enum MapTargetKind { harvest, trabaho, billing, unbind }

class MapTarget {
  const MapTarget({
    required this.kind,
    required this.id,
    required this.title,
    this.subtitle = '',
    this.dateLabel = '',
    this.overdue = false,
    this.coord,
    this.vendo,
    this.task,
  });

  final MapTargetKind kind;
  /// Customer username for harvest/billing/unbind; jobId for trabaho.
  final String id;
  final String title;
  final String subtitle;
  final String dateLabel;
  final bool overdue;
  final GeoCoord? coord;
  final HarvestVendo? vendo;
  final ScheduleTask? task;

  bool get isJob => kind == MapTargetKind.trabaho;
  bool get hasCoord => coord != null;

  String get kindWireName => kind.name;
  String get kindLabel {
    switch (kind) {
      case MapTargetKind.harvest:
        return 'Harvest';
      case MapTargetKind.trabaho:
        final jk = task?.jobKind ?? '';
        return jk.isNotEmpty
            ? '${jk[0].toUpperCase()}${jk.substring(1)}'
            : 'Trabaho';
      case MapTargetKind.billing:
        return 'Billing';
      case MapTargetKind.unbind:
        return 'Unbind';
    }
  }
}

class ActiveNavigation {
  const ActiveNavigation({
    required this.target,
    required this.routePoints,
    required this.distanceMeters,
    required this.durationSeconds,
    this.isOfflineFallback = false,
  });

  final MapTarget target;
  final List<LatLng> routePoints;
  final double distanceMeters;
  final double durationSeconds;
  final bool isOfflineFallback;

  ActiveNavigation copyWith({
    List<LatLng>? routePoints,
    double? distanceMeters,
    double? durationSeconds,
    bool? isOfflineFallback,
  }) =>
      ActiveNavigation(
        target: target,
        routePoints: routePoints ?? this.routePoints,
        distanceMeters: distanceMeters ?? this.distanceMeters,
        durationSeconds: durationSeconds ?? this.durationSeconds,
        isOfflineFallback: isOfflineFallback ?? this.isOfflineFallback,
      );
}

class MapState {
  const MapState({
    this.loading = false,
    this.error,
    this.offlineMode = false,
    this.lastLoadedAtIso = '',
    this.vendos = const [],
    this.tasks = const [],
    this.netmapNodes = const [],
    this.netmapLinks = const {},
    this.netmapRoles = const {},
    this.offlineDevices = const [],
    this.pendingDevices = const [],
    this.todaySalesByKey = const {},
    this.diagnosedResults = const {},
    this.staffPings = const [],
    this.filter = MapFilter.all,
    this.showNetmapLayer = true,
    this.gpsSharingEnabled = false,
    this.gpsError,
    this.myPosition,
    this.myHeading,
    this.mySpeed,
    this.myAccuracy,
    this.activeNav,
    this.pickingPinFor,
    this.followedStaffUsername,
  });

  final bool loading;
  final String? error;
  final bool offlineMode;
  final String lastLoadedAtIso;
  final List<HarvestVendo> vendos;
  final List<ScheduleTask> tasks;
  final List<NetMapNode> netmapNodes;
  final Map<String, String> netmapLinks;
  final Map<String, String> netmapRoles;
  final List<NetMapOfflineDevice> offlineDevices;
  final List<NetMapOfflineDevice> pendingDevices;
  final Map<String, double> todaySalesByKey;
  final Map<String, DiagnoseResult> diagnosedResults;
  final List<StaffGpsPing> staffPings;
  final MapFilter filter;
  final bool showNetmapLayer;
  final bool gpsSharingEnabled;
  final String? gpsError;
  final LatLng? myPosition;
  final double? myHeading;
  final double? mySpeed;
  final double? myAccuracy;
  final ActiveNavigation? activeNav;
  final MapTarget? pickingPinFor;
  final String? followedStaffUsername;

  NetMapBreakReport get netmapTopology => buildNetMapTopology(
        nodes: netmapNodes,
        links: netmapLinks,
        roles: netmapRoles,
        vendos: vendos,
        tasks: tasks,
        offlineDevices: offlineDevices,
        pendingDevices: pendingDevices,
        diagnosedByDeviceId: diagnosedResults,
      );

  double? todaySalesForVendo(HarvestVendo v) {
    final name = v.vendoName.trim().toLowerCase();
    final full = v.fullName.trim().toLowerCase();
    final rid = v.routerId.trim().toLowerCase();
    if (name.isNotEmpty) {
      final exact = todaySalesByKey['$rid|$name'];
      if (exact != null) return exact;
      final byName = todaySalesByKey[name];
      if (byName != null) return byName;
    }
    if (full.isNotEmpty) {
      final exact = todaySalesByKey['$rid|$full'];
      if (exact != null) return exact;
      final byFull = todaySalesByKey[full];
      if (byFull != null) return byFull;
    }
    return null;
  }

  List<MapTarget> get allTargets {
    final out = <MapTarget>[];
    final vendoByUsername = <String, HarvestVendo>{};
    for (final v in vendos) {
      vendoByUsername[v.username] = v;
      out.add(MapTarget(
        kind: MapTargetKind.harvest,
        id: v.username,
        title: v.displayName,
        subtitle: [
          if (v.routerLabel.isNotEmpty) v.routerLabel,
          if (v.percentage.isNotEmpty) '${v.percentage}%',
          if (!v.isPercentage) 'Fixed monthly',
        ].join(' · '),
        dateLabel: v.nextHarvest.isNotEmpty ? v.nextHarvest : v.lastHarvestAt,
        overdue: v.pinStatus() == VendoPinStatus.due,
        coord: v.coord,
        vendo: v,
      ));
    }

    for (final t in tasks) {
      if (t.isHarvest) continue; // Already represented by rich HarvestVendo target.
      final kind = switch (t.kind) {
        'trabaho' => MapTargetKind.trabaho,
        'billing' => MapTargetKind.billing,
        'unbind' => MapTargetKind.unbind,
        _ => MapTargetKind.trabaho,
      };
      final linkedVendo = vendoByUsername[t.username];
      out.add(MapTarget(
        kind: kind,
        id: t.isJob ? t.jobId : t.username,
        title: t.displayTitle,
        subtitle: [
          t.fullName,
          if (t.amount.isNotEmpty) '₱${t.amount}',
          if (t.detail.isNotEmpty) t.detail,
        ].join(' · '),
        dateLabel: t.date,
        overdue: t.overdue,
        coord: t.coord ?? linkedVendo?.coord,
        task: t,
      ));
    }
    return out;
  }

  List<MapTarget> filteredTargets({String query = ''}) {
    final q = query.trim().toLowerCase();
    return allTargets.where((t) {
      final matchesFilter = switch (filter) {
        MapFilter.all => true,
        MapFilter.harvest => t.kind == MapTargetKind.harvest,
        MapFilter.trabaho => t.kind == MapTargetKind.trabaho,
        MapFilter.billing => t.kind == MapTargetKind.billing,
        MapFilter.unbind => t.kind == MapTargetKind.unbind,
        MapFilter.noGps => !t.hasCoord,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.subtitle.toLowerCase().contains(q) ||
          t.id.toLowerCase().contains(q);
    }).toList();
  }

  StaffGpsPing? get followedStaff {
    final u = followedStaffUsername;
    if (u == null || u.isEmpty) return null;
    for (final p in staffPings) {
      if (p.username == u) return p;
    }
    return null;
  }

  MapState copyWith({
    bool? loading,
    String? error,
    bool clearError = false,
    bool? offlineMode,
    String? lastLoadedAtIso,
    List<HarvestVendo>? vendos,
    List<ScheduleTask>? tasks,
    List<NetMapNode>? netmapNodes,
    Map<String, String>? netmapLinks,
    Map<String, String>? netmapRoles,
    List<NetMapOfflineDevice>? offlineDevices,
    List<NetMapOfflineDevice>? pendingDevices,
    Map<String, double>? todaySalesByKey,
    Map<String, DiagnoseResult>? diagnosedResults,
    List<StaffGpsPing>? staffPings,
    MapFilter? filter,
    bool? showNetmapLayer,
    bool? gpsSharingEnabled,
    String? gpsError,
    bool clearGpsError = false,
    LatLng? myPosition,
    double? myHeading,
    double? mySpeed,
    double? myAccuracy,
    ActiveNavigation? activeNav,
    bool clearActiveNav = false,
    MapTarget? pickingPinFor,
    bool clearPickingPin = false,
    String? followedStaffUsername,
    bool clearFollowedStaff = false,
  }) =>
      MapState(
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        offlineMode: offlineMode ?? this.offlineMode,
        lastLoadedAtIso: lastLoadedAtIso ?? this.lastLoadedAtIso,
        vendos: vendos ?? this.vendos,
        tasks: tasks ?? this.tasks,
        netmapNodes: netmapNodes ?? this.netmapNodes,
        netmapLinks: netmapLinks ?? this.netmapLinks,
        netmapRoles: netmapRoles ?? this.netmapRoles,
        offlineDevices: offlineDevices ?? this.offlineDevices,
        pendingDevices: pendingDevices ?? this.pendingDevices,
        todaySalesByKey: todaySalesByKey ?? this.todaySalesByKey,
        diagnosedResults: diagnosedResults ?? this.diagnosedResults,
        staffPings: staffPings ?? this.staffPings,
        filter: filter ?? this.filter,
        showNetmapLayer: showNetmapLayer ?? this.showNetmapLayer,
        gpsSharingEnabled: gpsSharingEnabled ?? this.gpsSharingEnabled,
        gpsError: clearGpsError ? null : (gpsError ?? this.gpsError),
        myPosition: myPosition ?? this.myPosition,
        myHeading: myHeading ?? this.myHeading,
        mySpeed: mySpeed ?? this.mySpeed,
        myAccuracy: myAccuracy ?? this.myAccuracy,
        activeNav: clearActiveNav ? null : (activeNav ?? this.activeNav),
        pickingPinFor: clearPickingPin ? null : (pickingPinFor ?? this.pickingPinFor),
        followedStaffUsername: clearFollowedStaff
            ? null
            : (followedStaffUsername ?? this.followedStaffUsername),
      );
}
