import 'package:latlong2/latlong.dart';

class GeoCoord {
  const GeoCoord(this.lat, this.lng);

  final double lat;
  final double lng;

  LatLng toLatLng() => LatLng(lat, lng);

  String toMapCoordString() =>
      '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GeoCoord &&
          (lat - other.lat).abs() < 1e-7 &&
          (lng - other.lng).abs() < 1e-7;

  @override
  int get hashCode => Object.hash(lat.toStringAsFixed(6), lng.toStringAsFixed(6));
}

GeoCoord? parseMapCoord(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final match = RegExp(r'^(-?\d{1,3}(?:\.\d+)?)\s*,\s*(-?\d{1,3}(?:\.\d+)?)$')
      .firstMatch(trimmed);
  if (match == null) return null;
  final lat = double.tryParse(match.group(1)!);
  final lng = double.tryParse(match.group(2)!);
  if (lat == null || lng == null) return null;
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
  return GeoCoord(lat, lng);
}

String formatMapCoord(double lat, double lng) =>
    '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';

/// Current date in Asia/Manila (UTC+8) as YYYY-MM-DD.
String todayManilaYmd({DateTime? nowUtc}) {
  final utc = (nowUtc ?? DateTime.now().toUtc()).toUtc();
  final manila = utc.add(const Duration(hours: 8));
  return '${manila.year.toString().padLeft(4, '0')}-'
      '${manila.month.toString().padLeft(2, '0')}-'
      '${manila.day.toString().padLeft(2, '0')}';
}

enum VendoPinStatus { doneToday, due, upcoming, scheduled }

VendoPinStatus classifyVendoStatus({
  required String lastHarvestAt,
  required String nextHarvest,
  required bool harvestOverdue,
  String? todayYmd,
}) {
  final today = todayYmd ?? todayManilaYmd();
  if (lastHarvestAt.trim().startsWith(today) && today.isNotEmpty) {
    return VendoPinStatus.doneToday;
  }
  if (harvestOverdue) return VendoPinStatus.due;
  final todayDt = DateTime.tryParse(today);
  final nextDt = DateTime.tryParse(nextHarvest.trim());
  if (todayDt != null && nextDt != null) {
    final diffDays = nextDt.difference(todayDt).inDays;
    if (diffDays <= 0) return VendoPinStatus.due;
    if (diffDays <= 3) return VendoPinStatus.upcoming;
  }
  return VendoPinStatus.scheduled;
}

class HarvestRecord {
  const HarvestRecord({
    this.at = '',
    this.gross = 0,
    this.systemCoins,
    this.coinDiff,
    this.by = '',
    this.note = '',
  });

  final String at;
  final double gross;
  final double? systemCoins;
  final double? coinDiff;
  final String by;
  final String note;

  bool get hasSystemCoins => systemCoins != null;
  double get effectiveDiff =>
      coinDiff ?? (systemCoins != null ? gross - systemCoins! : 0);
  bool get isShort => hasSystemCoins && effectiveDiff < -0.009;
  bool get isOver => hasSystemCoins && effectiveDiff > 0.009;
  bool get isExact => hasSystemCoins && !isShort && !isOver;

  factory HarvestRecord.fromJson(Map<String, dynamic> json) {
    double? optNum(dynamic v) {
      if (v == null) return null;
      final s = v.toString().trim();
      if (s.isEmpty) return null;
      return double.tryParse(s);
    }

    final sys = optNum(json['systemCoins']);
    final diff = optNum(json['coinDiff']);
    final grossVal = optNum(json['gross'] ?? json['coins']) ?? 0;

    return HarvestRecord(
      at: (json['at'] ?? '').toString(),
      gross: grossVal,
      systemCoins: sys,
      coinDiff: diff,
      by: (json['by'] ?? '').toString(),
      note: (json['note'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'at': at,
        'gross': gross,
        if (systemCoins != null) 'systemCoins': systemCoins,
        if (coinDiff != null) 'coinDiff': coinDiff,
        'by': by,
        'note': note,
      };
}

class HarvestVendo {
  const HarvestVendo({
    required this.username,
    required this.fullName,
    this.routerId = '',
    this.routerLabel = '',
    this.linkRef = '',
    this.vendoName = '',
    this.vendoIp = '',
    this.vendoMode = 'percentage',
    this.percentage = '',
    this.harvestsPerMonth = '',
    this.nextHarvest = '',
    this.lastHarvestAt = '',
    this.harvestOverdue = false,
    this.lockCode = '',
    this.mapCoord = '',
    this.hasInternet = false,
    this.internetAmount = '',
    this.harvests = const [],
  });

  final String username;
  final String fullName;
  final String routerId;
  final String routerLabel;
  final String linkRef;
  final String vendoName;
  final String vendoIp;
  final String vendoMode;
  final String percentage;
  final String harvestsPerMonth;
  final String nextHarvest;
  final String lastHarvestAt;
  final bool harvestOverdue;
  final String lockCode;
  final String mapCoord;
  final bool hasInternet;
  final String internetAmount;
  final List<HarvestRecord> harvests;

  bool get isPercentage => vendoMode == 'percentage';
  GeoCoord? get coord => parseMapCoord(mapCoord);
  HarvestRecord? get latestHarvest => harvests.isEmpty ? null : harvests.last;
  String get displayName =>
      vendoName.trim().isNotEmpty ? vendoName.trim() : (fullName.trim().isNotEmpty ? fullName.trim() : username);

  VendoPinStatus pinStatus({String? todayYmd}) => classifyVendoStatus(
        lastHarvestAt: lastHarvestAt,
        nextHarvest: nextHarvest,
        harvestOverdue: harvestOverdue,
        todayYmd: todayYmd,
      );

  HarvestVendo copyWith({String? mapCoord}) => HarvestVendo(
        username: username,
        fullName: fullName,
        routerId: routerId,
        routerLabel: routerLabel,
        linkRef: linkRef,
        vendoName: vendoName,
        vendoIp: vendoIp,
        vendoMode: vendoMode,
        percentage: percentage,
        harvestsPerMonth: harvestsPerMonth,
        nextHarvest: nextHarvest,
        lastHarvestAt: lastHarvestAt,
        harvestOverdue: harvestOverdue,
        lockCode: lockCode,
        mapCoord: mapCoord ?? this.mapCoord,
        hasInternet: hasInternet,
        internetAmount: internetAmount,
        harvests: harvests,
      );

  factory HarvestVendo.fromJson(Map<String, dynamic> json) => HarvestVendo(
        username: (json['username'] ?? '').toString(),
        fullName: (json['fullName'] ?? '').toString(),
        routerId: (json['routerId'] ?? '').toString(),
        routerLabel: (json['routerLabel'] ?? '').toString(),
        linkRef: (json['linkRef'] ?? '').toString(),
        vendoName: (json['vendoName'] ?? '').toString(),
        vendoIp: (json['vendoIp'] ?? '').toString(),
        vendoMode: (json['vendoMode'] ?? 'percentage').toString(),
        percentage: (json['percentage'] ?? '').toString(),
        harvestsPerMonth: (json['harvestsPerMonth'] ?? '').toString(),
        nextHarvest: (json['nextHarvest'] ?? '').toString(),
        lastHarvestAt: (json['lastHarvestAt'] ?? '').toString(),
        harvestOverdue: json['harvestOverdue'] == true,
        lockCode: (json['lockCode'] ?? '').toString(),
        mapCoord: (json['mapCoord'] ?? '').toString(),
        hasInternet: json['hasInternet'] == true,
        internetAmount: (json['internetAmount'] ?? '').toString(),
        harvests: (json['harvests'] is List ? json['harvests'] as List : const [])
            .whereType<Map>()
            .map((m) => HarvestRecord.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'username': username,
        'fullName': fullName,
        'routerId': routerId,
        'routerLabel': routerLabel,
        'linkRef': linkRef,
        'vendoName': vendoName,
        'vendoIp': vendoIp,
        'vendoMode': vendoMode,
        'percentage': percentage,
        'harvestsPerMonth': harvestsPerMonth,
        'nextHarvest': nextHarvest,
        'lastHarvestAt': lastHarvestAt,
        'harvestOverdue': harvestOverdue,
        'lockCode': lockCode,
        'mapCoord': mapCoord,
        'hasInternet': hasInternet,
        'internetAmount': internetAmount,
        'harvests': harvests.map((h) => h.toJson()).toList(),
      };
}

class ScheduleTask {
  const ScheduleTask({
    required this.kind,
    required this.date,
    required this.overdue,
    required this.username,
    required this.fullName,
    this.customerType = '',
    this.link = '',
    this.amount = '',
    this.carryOver = 0,
    this.dueTotal = 0,
    this.detail = '',
    this.lockCode = '',
    this.mapCoord = '',
    this.jobId = '',
    this.jobKind = '',
    this.jobUnit = '',
    this.jobResched = 0,
  });

  /// One of: 'harvest', 'trabaho', 'billing', 'unbind'.
  final String kind;
  final String date;
  final bool overdue;
  final String username;
  final String fullName;
  final String customerType;
  final String link;
  final String amount;
  final double carryOver;
  final double dueTotal;
  final String detail;
  final String lockCode;
  final String mapCoord;
  final String jobId;
  final String jobKind;
  final String jobUnit;
  final int jobResched;

  bool get isJob => kind == 'trabaho';
  bool get isHarvest => kind == 'harvest';
  GeoCoord? get coord => parseMapCoord(mapCoord);

  String get uniqueKey => isJob && jobId.isNotEmpty
      ? 'trabaho:$jobId'
      : '$kind:$username:$date';

  String get displayTitle {
    if (isJob) {
      final typeLabel = jobKind.isNotEmpty
          ? '${jobKind[0].toUpperCase()}${jobKind.substring(1)}'
          : 'Trabaho';
      final unit = jobUnit.trim().isNotEmpty ? jobUnit.trim() : link.trim();
      return unit.isNotEmpty ? '$typeLabel · $unit' : '$typeLabel · $fullName';
    }
    return link.trim().isNotEmpty ? link.trim() : fullName;
  }

  String get kindLabel {
    switch (kind) {
      case 'harvest':
        return 'Harvest';
      case 'trabaho':
        return jobKind.isNotEmpty
            ? '${jobKind[0].toUpperCase()}${jobKind.substring(1)}'
            : 'Trabaho';
      case 'billing':
        return 'Billing';
      case 'unbind':
        return 'Unbind';
      default:
        return kind;
    }
  }

  ScheduleTask copyWith({String? mapCoord}) => ScheduleTask(
        kind: kind,
        date: date,
        overdue: overdue,
        username: username,
        fullName: fullName,
        customerType: customerType,
        link: link,
        amount: amount,
        carryOver: carryOver,
        dueTotal: dueTotal,
        detail: detail,
        lockCode: lockCode,
        mapCoord: mapCoord ?? this.mapCoord,
        jobId: jobId,
        jobKind: jobKind,
        jobUnit: jobUnit,
        jobResched: jobResched,
      );

  factory ScheduleTask.fromJson(Map<String, dynamic> json) => ScheduleTask(
        kind: (json['kind'] ?? '').toString(),
        date: (json['date'] ?? '').toString(),
        overdue: json['overdue'] == true,
        username: (json['username'] ?? '').toString(),
        fullName: (json['fullName'] ?? '').toString(),
        customerType: (json['customerType'] ?? '').toString(),
        link: (json['link'] ?? '').toString(),
        amount: (json['amount'] ?? '').toString(),
        carryOver: (json['carryOver'] is num)
            ? (json['carryOver'] as num).toDouble()
            : double.tryParse('${json['carryOver'] ?? 0}') ?? 0,
        dueTotal: (json['dueTotal'] is num)
            ? (json['dueTotal'] as num).toDouble()
            : double.tryParse('${json['dueTotal'] ?? 0}') ?? 0,
        detail: (json['detail'] ?? '').toString(),
        lockCode: (json['lockCode'] ?? '').toString(),
        mapCoord: (json['mapCoord'] ?? '').toString(),
        jobId: (json['jobId'] ?? '').toString(),
        jobKind: (json['jobKind'] ?? '').toString(),
        jobUnit: (json['jobUnit'] ?? '').toString(),
        jobResched: (json['jobResched'] is num)
            ? (json['jobResched'] as num).toInt()
            : int.tryParse('${json['jobResched'] ?? 0}') ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'date': date,
        'overdue': overdue,
        'username': username,
        'fullName': fullName,
        'customerType': customerType,
        'link': link,
        'amount': amount,
        'carryOver': carryOver,
        'dueTotal': dueTotal,
        'detail': detail,
        'lockCode': lockCode,
        'mapCoord': mapCoord,
        'jobId': jobId,
        'jobKind': jobKind,
        'jobUnit': jobUnit,
        'jobResched': jobResched,
      };
}

class NetMapNode {
  const NetMapNode({
    required this.id,
    required this.name,
    required this.type,
    required this.lat,
    required this.lng,
    this.routerId = '',
    this.ipBlock = '',
    this.hasVendo = false,
    this.vendoDeviceId = '',
    this.pppoeName = '',
    this.switchKind = '',
    this.note = '',
  });

  final String id;
  final String name;
  final String type;
  final double lat;
  final double lng;
  final String routerId;
  final String ipBlock;
  final bool hasVendo;
  final String vendoDeviceId;
  final String pppoeName;
  final String switchKind;
  final String note;

  LatLng toLatLng() => LatLng(lat, lng);

  factory NetMapNode.fromJson(Map<String, dynamic> json) => NetMapNode(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        type: (json['type'] ?? 'node').toString(),
        lat: (json['lat'] is num)
            ? (json['lat'] as num).toDouble()
            : double.tryParse('${json['lat'] ?? 0}') ?? 0,
        lng: (json['lng'] is num)
            ? (json['lng'] as num).toDouble()
            : double.tryParse('${json['lng'] ?? 0}') ?? 0,
        routerId: (json['routerId'] ?? '').toString(),
        ipBlock: (json['ipBlock'] ?? '').toString(),
        hasVendo: json['hasVendo'] == true,
        vendoDeviceId: (json['vendoDeviceId'] ?? '').toString(),
        pppoeName: (json['pppoeName'] ?? '').toString(),
        switchKind: (json['switchKind'] ?? '').toString(),
        note: (json['note'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'lat': lat,
        'lng': lng,
        'routerId': routerId,
        'ipBlock': ipBlock,
        'hasVendo': hasVendo,
        'vendoDeviceId': vendoDeviceId,
        'pppoeName': pppoeName,
        'switchKind': switchKind,
        'note': note,
      };
}

class NetMapOfflineDevice {
  const NetMapOfflineDevice({
    required this.id,
    this.name = '',
    this.ip = '',
    this.minutes = 0,
    this.routerId = '',
    this.routerLabel = '',
    this.isPending = false,
  });

  final String id;
  final String name;
  final String ip;
  final int minutes;
  final String routerId;
  final String routerLabel;
  final bool isPending;

  factory NetMapOfflineDevice.fromJson(
    Map<String, dynamic> json, {
    bool isPending = false,
  }) =>
      NetMapOfflineDevice(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        ip: (json['ip'] ?? '').toString(),
        minutes: (json['minutes'] is num)
            ? (json['minutes'] as num).toInt()
            : int.tryParse('${json['minutes'] ?? 0}') ?? 0,
        routerId: (json['routerId'] ?? '').toString(),
        routerLabel: (json['routerLabel'] ?? '').toString(),
        isPending: isPending,
      );
}

class NetMapData {
  const NetMapData({
    this.nodes = const [],
    this.links = const {},
    this.roles = const {},
  });

  final List<NetMapNode> nodes;
  final Map<String, String> links;
  final Map<String, String> roles;
}

class NetMapPin {
  const NetMapPin({
    required this.key,
    required this.name,
    required this.kind,
    required this.point,
    this.role = '',
    this.routerId = '',
    this.vendoDeviceId = '',
    this.switchKind = '',
    this.note = '',
    this.offline = false,
    this.warning = false,
    this.offlineMinutes = 0,
    this.node,
    this.vendo,
  });

  final String key;
  final String name;
  final String kind;
  final String role;
  final LatLng point;
  final String routerId;
  final String vendoDeviceId;
  final String switchKind;
  final String note;
  final bool offline;
  final bool warning;
  final int offlineMinutes;
  final NetMapNode? node;
  final HarvestVendo? vendo;

  String get kindLabel {
    switch (kind) {
      case 'main':
        return 'Main';
      case 'sub':
        return switchKind.isNotEmpty ? 'Sub Main ($switchKind slot)' : 'Sub Main';
      case 'pppoe':
        return 'PPPoE';
      default:
        return role == 'main'
            ? 'Piso WiFi (Main)'
            : (role == 'sub' ? 'Piso WiFi (Sub)' : 'Piso WiFi');
    }
  }
}

class NetMapConnection {
  const NetMapConnection({
    required this.childKey,
    required this.parentKey,
    required this.from,
    required this.to,
    required this.broken,
    required this.warning,
    required this.parentName,
    required this.childName,
  });

  final String childKey;
  final String parentKey;
  final LatLng from;
  final LatLng to;
  final bool broken;
  final bool warning;
  final String parentName;
  final String childName;
}

class NetMapDownstream {
  const NetMapDownstream({
    required this.pin,
    required this.origin,
  });

  final NetMapPin pin;
  final NetMapPin origin;
}

class NetMapBreakReport {
  const NetMapBreakReport({
    this.pins = const {},
    this.links = const {},
    this.connections = const [],
    this.origins = const [],
    this.downstream = const [],
    this.warnings = const [],
  });

  final Map<String, NetMapPin> pins;
  final Map<String, String> links;
  final List<NetMapConnection> connections;
  final List<NetMapPin> origins;
  final List<NetMapDownstream> downstream;
  final List<NetMapPin> warnings;

  bool isOrigin(String key) => origins.any((o) => o.key == key);

  NetMapPin? parentOf(String key) {
    final parentKey = links[key];
    if (parentKey == null || parentKey.isEmpty) return null;
    return pins[parentKey];
  }

  List<NetMapPin> childrenOf(String key) {
    final out = <NetMapPin>[];
    for (final entry in links.entries) {
      if (entry.value == key) {
        final child = pins[entry.key];
        if (child != null) out.add(child);
      }
    }
    return out;
  }

  NetMapPin? pinForVendo(HarvestVendo vendo) {
    final direct = pins['c:${vendo.username}'];
    if (direct != null) return direct;
    final ref = vendo.linkRef.trim();
    if (ref.isEmpty) return null;
    for (final p in pins.values) {
      if (p.node != null && p.vendoDeviceId == ref) return p;
    }
    return null;
  }

  /// Walks `links` upward up to 50 hops (cycle-safe) and returns the highest
  /// offline ancestor, or `null` if no ancestor is offline.
  NetMapPin? rootOfflineAncestor(String key) {
    final visited = <String>{key};
    var current = links[key] ?? '';
    var hops = 0;
    NetMapPin? highestOffline;
    while (current.isNotEmpty && hops++ < 50) {
      if (!visited.add(current)) break;
      final anc = pins[current];
      if (anc != null && anc.offline) {
        highestOffline = anc;
      }
      current = links[current] ?? '';
    }
    return highestOffline;
  }
}

class DiagnoseRouterCheck {
  const DiagnoseRouterCheck({
    this.online = false,
    this.latencyMs,
    this.cpuLoad,
    this.freeMemPct,
    this.uptime = '',
    this.boardName = '',
    this.error = '',
  });

  final bool online;
  final int? latencyMs;
  final int? cpuLoad;
  final int? freeMemPct;
  final String uptime;
  final String boardName;
  final String error;

  factory DiagnoseRouterCheck.fromJson(Map<String, dynamic> json) =>
      DiagnoseRouterCheck(
        online: json['online'] == true,
        latencyMs: json['latencyMs'] is num
            ? (json['latencyMs'] as num).toInt()
            : int.tryParse('${json['latencyMs'] ?? ''}'),
        cpuLoad: json['cpuLoad'] is num
            ? (json['cpuLoad'] as num).toInt()
            : int.tryParse('${json['cpuLoad'] ?? ''}'),
        freeMemPct: json['freeMemPct'] is num
            ? (json['freeMemPct'] as num).toInt()
            : int.tryParse('${json['freeMemPct'] ?? ''}'),
        uptime: (json['uptime'] ?? '').toString(),
        boardName: (json['boardName'] ?? '').toString(),
        error: (json['error'] ?? '').toString(),
      );
}

class DiagnosePingCheck {
  const DiagnosePingCheck({
    this.checked = false,
    this.ok = false,
    this.sent = 0,
    this.received = 0,
    this.lossPct = 100,
    this.avgMs,
    this.error = '',
  });

  final bool checked;
  final bool ok;
  final int sent;
  final int received;
  final int lossPct;
  final int? avgMs;
  final String error;

  factory DiagnosePingCheck.fromJson(Map<String, dynamic> json) =>
      DiagnosePingCheck(
        checked: json['checked'] == true,
        ok: json['ok'] == true,
        sent: json['sent'] is num ? (json['sent'] as num).toInt() : 0,
        received: json['received'] is num ? (json['received'] as num).toInt() : 0,
        lossPct: json['lossPct'] is num ? (json['lossPct'] as num).toInt() : 100,
        avgMs: json['avgMs'] is num
            ? (json['avgMs'] as num).toInt()
            : int.tryParse('${json['avgMs'] ?? ''}'),
        error: (json['error'] ?? '').toString(),
      );
}

class DiagnoseNodemcuCheck {
  const DiagnoseNodemcuCheck({
    this.checked = false,
    this.alive = false,
    this.status = 0,
    this.latencyMs,
    this.error = '',
  });

  final bool checked;
  final bool alive;
  final int status;
  final int? latencyMs;
  final String error;

  factory DiagnoseNodemcuCheck.fromJson(Map<String, dynamic> json) =>
      DiagnoseNodemcuCheck(
        checked: json['checked'] == true,
        alive: json['alive'] == true,
        status: json['status'] is num ? (json['status'] as num).toInt() : 0,
        latencyMs: json['latencyMs'] is num
            ? (json['latencyMs'] as num).toInt()
            : int.tryParse('${json['latencyMs'] ?? ''}'),
        error: (json['error'] ?? '').toString(),
      );
}

class DiagnoseHostsCheck {
  const DiagnoseHostsCheck({
    this.checked = false,
    this.subnetBlock = '',
    this.hostCount = 0,
    this.activeCount = 0,
    this.error = '',
  });

  final bool checked;
  final String subnetBlock;
  final int hostCount;
  final int activeCount;
  final String error;

  factory DiagnoseHostsCheck.fromJson(Map<String, dynamic> json) =>
      DiagnoseHostsCheck(
        checked: json['checked'] == true,
        subnetBlock: (json['subnetBlock'] ?? '').toString(),
        hostCount: json['hostCount'] is num ? (json['hostCount'] as num).toInt() : 0,
        activeCount:
            json['activeCount'] is num ? (json['activeCount'] as num).toInt() : 0,
        error: (json['error'] ?? '').toString(),
      );
}

class DiagnoseResult {
  const DiagnoseResult({
    this.checkedAt = '',
    this.routerId = '',
    this.routerLabel = '',
    this.vendoDeviceId = '',
    this.vendoName = '',
    this.vendoIp = '',
    this.subnetBlock = '',
    this.severity = 'ok',
    this.newStatus = 'online',
    this.statusChanged = false,
    this.offlineMinutes = 0,
    this.verdict = '',
    this.router = const DiagnoseRouterCheck(),
    this.wan = const DiagnosePingCheck(),
    this.vendoPing = const DiagnosePingCheck(),
    this.nodemcu = const DiagnoseNodemcuCheck(),
    this.hosts = const DiagnoseHostsCheck(),
  });

  final String checkedAt;
  final String routerId;
  final String routerLabel;
  final String vendoDeviceId;
  final String vendoName;
  final String vendoIp;
  final String subnetBlock;
  /// 'ok' | 'warn' | 'critical'
  final String severity;
  /// 'online' | 'warning' | 'pending' | 'offline' | 'no_internet' | 'router_down'
  final String newStatus;
  final bool statusChanged;
  final int offlineMinutes;
  final String verdict;
  final DiagnoseRouterCheck router;
  final DiagnosePingCheck wan;
  final DiagnosePingCheck vendoPing;
  final DiagnoseNodemcuCheck nodemcu;
  final DiagnoseHostsCheck hosts;

  factory DiagnoseResult.fromJson(Map<String, dynamic> json) => DiagnoseResult(
        checkedAt: (json['checkedAt'] ?? '').toString(),
        routerId: (json['routerId'] ?? '').toString(),
        routerLabel: (json['routerLabel'] ?? '').toString(),
        vendoDeviceId: (json['vendoDeviceId'] ?? '').toString(),
        vendoName: (json['vendoName'] ?? '').toString(),
        vendoIp: (json['vendoIp'] ?? '').toString(),
        subnetBlock: (json['subnetBlock'] ?? '').toString(),
        severity: (json['severity'] ?? 'ok').toString(),
        newStatus: (json['newStatus'] ?? 'online').toString(),
        statusChanged: json['statusChanged'] == true,
        offlineMinutes: json['offlineMinutes'] is num
            ? (json['offlineMinutes'] as num).toInt()
            : 0,
        verdict: (json['verdict'] ?? '').toString(),
        router: json['router'] is Map
            ? DiagnoseRouterCheck.fromJson(Map<String, dynamic>.from(json['router'] as Map))
            : const DiagnoseRouterCheck(),
        wan: json['wan'] is Map
            ? DiagnosePingCheck.fromJson(Map<String, dynamic>.from(json['wan'] as Map))
            : const DiagnosePingCheck(),
        vendoPing: json['vendoPing'] is Map
            ? DiagnosePingCheck.fromJson(Map<String, dynamic>.from(json['vendoPing'] as Map))
            : const DiagnosePingCheck(),
        nodemcu: json['nodemcu'] is Map
            ? DiagnoseNodemcuCheck.fromJson(Map<String, dynamic>.from(json['nodemcu'] as Map))
            : const DiagnoseNodemcuCheck(),
        hosts: json['hosts'] is Map
            ? DiagnoseHostsCheck.fromJson(Map<String, dynamic>.from(json['hosts'] as Map))
            : const DiagnoseHostsCheck(),
      );
}

NetMapBreakReport buildNetMapTopology({
  required List<NetMapNode> nodes,
  required Map<String, String> links,
  required Map<String, String> roles,
  required List<HarvestVendo> vendos,
  required List<ScheduleTask> tasks,
  List<NetMapOfflineDevice> offlineDevices = const [],
  List<NetMapOfflineDevice> pendingDevices = const [],
  Map<String, DiagnoseResult> diagnosedByDeviceId = const {},
}) {
  final offById = <String, NetMapOfflineDevice>{};
  for (final d in offlineDevices) {
    if (d.id.isNotEmpty) offById[d.id] = d;
  }
  final pendById = <String, NetMapOfflineDevice>{};
  for (final d in pendingDevices) {
    if (d.id.isNotEmpty) pendById[d.id] = d;
  }

  ({bool offline, bool warning, int minutes}) resolveStatus(
    String devId,
    String routerId,
  ) {
    final diag = (devId.isNotEmpty ? diagnosedByDeviceId[devId] : null) ??
        (devId.isEmpty && routerId.isNotEmpty
            ? diagnosedByDeviceId['router:$routerId']
            : null);
    if (diag != null) {
      switch (diag.newStatus) {
        case 'online':
          return (offline: false, warning: false, minutes: 0);
        case 'warning':
        case 'pending':
          return (offline: false, warning: true, minutes: diag.offlineMinutes);
        default:
          return (offline: true, warning: false, minutes: diag.offlineMinutes);
      }
    }
    final offRec = devId.isNotEmpty ? offById[devId] : null;
    final pendRec = (offRec == null && devId.isNotEmpty) ? pendById[devId] : null;
    return (
      offline: offRec != null,
      warning: pendRec != null,
      minutes: offRec?.minutes ?? pendRec?.minutes ?? 0,
    );
  }

  final pins = <String, NetMapPin>{};

  for (final n in nodes) {
    if (n.type == 'piso' || (n.lat == 0 && n.lng == 0)) continue;
    final key = 'n:${n.id}';
    final kind = n.type == 'vendo' ? 'piso' : n.type;
    final devId = n.vendoDeviceId.trim();
    final st = resolveStatus(devId, n.routerId);
    pins[key] = NetMapPin(
      key: key,
      name: n.name.isNotEmpty ? n.name : n.id,
      kind: kind,
      role: kind == 'piso' ? (roles[key] ?? '') : n.type,
      point: n.toLatLng(),
      routerId: n.routerId,
      vendoDeviceId: devId,
      switchKind: n.switchKind,
      note: n.note,
      offline: st.offline,
      warning: st.warning,
      offlineMinutes: st.minutes,
      node: n,
    );
  }

  for (final v in vendos) {
    final c = v.coord;
    if (c == null) continue;
    final key = 'c:${v.username}';
    final devId = v.linkRef.trim();
    final st = resolveStatus(devId, v.routerId);
    pins[key] = NetMapPin(
      key: key,
      name: v.displayName,
      kind: 'piso',
      role: roles[key] ?? '',
      point: c.toLatLng(),
      routerId: v.routerId,
      vendoDeviceId: devId,
      offline: st.offline,
      warning: st.warning,
      offlineMinutes: st.minutes,
      vendo: v,
    );
  }

  for (final t in tasks) {
    if (t.isHarvest || t.isJob) continue;
    final c = t.coord;
    if (c == null) continue;
    final key = 'c:${t.username}';
    if (pins.containsKey(key)) continue;
    pins[key] = NetMapPin(
      key: key,
      name: t.fullName.isNotEmpty ? t.fullName : t.username,
      kind: t.customerType == 'vendo' ? 'piso' : 'pppoe',
      role: roles[key] ?? '',
      point: c.toLatLng(),
    );
  }

  final connections = <NetMapConnection>[];
  links.forEach((childKey, parentKey) {
    final child = pins[childKey];
    final parent = pins[parentKey];
    if (child == null || parent == null) return;
    final broken = child.offline || parent.offline;
    final warning = !broken && (child.warning || parent.warning);
    connections.add(
      NetMapConnection(
        childKey: childKey,
        parentKey: parentKey,
        from: parent.point,
        to: child.point,
        broken: broken,
        warning: warning,
        parentName: parent.name,
        childName: child.name,
      ),
    );
  });

  final preliminary = NetMapBreakReport(
    pins: pins,
    links: links,
    connections: connections,
  );

  final origins = <NetMapPin>[];
  final downstream = <NetMapDownstream>[];
  final warnings = <NetMapPin>[];

  for (final p in pins.values) {
    if (p.offline) {
      final root = preliminary.rootOfflineAncestor(p.key);
      if (root == null) {
        origins.add(p);
      } else {
        downstream.add(NetMapDownstream(pin: p, origin: root));
      }
    } else if (p.warning) {
      warnings.add(p);
    }
  }

  origins.sort((a, b) => b.offlineMinutes.compareTo(a.offlineMinutes));
  downstream.sort((a, b) => a.origin.name.compareTo(b.origin.name));
  warnings.sort((a, b) => b.offlineMinutes.compareTo(a.offlineMinutes));

  return NetMapBreakReport(
    pins: pins,
    links: links,
    connections: connections,
    origins: origins,
    downstream: downstream,
    warnings: warnings,
  );
}

class StaffGpsPing {
  const StaffGpsPing({
    required this.username,
    required this.fullName,
    required this.role,
    required this.lat,
    required this.lng,
    this.staffRole = '',
    this.heading,
    this.speed,
    this.accuracy,
    this.sharing = true,
    this.stale = false,
    this.ageSeconds = 0,
    this.targetKind = '',
    this.targetId = '',
    this.targetLabel = '',
    this.destinationLat,
    this.destinationLng,
    this.routePoints = const [],
    this.updatedAt = '',
  });

  final String username;
  final String fullName;
  final String role;
  final String staffRole;
  final double lat;
  final double lng;
  final double? heading;
  final double? speed;
  final double? accuracy;
  final bool sharing;
  final bool stale;
  final int ageSeconds;
  final String targetKind;
  final String targetId;
  final String targetLabel;
  final double? destinationLat;
  final double? destinationLng;
  final List<LatLng> routePoints;
  final String updatedAt;

  String get displayName => fullName.trim().isNotEmpty ? fullName.trim() : username;
  LatLng toLatLng() => LatLng(lat, lng);
  bool get hasDestination => destinationLat != null && destinationLng != null;

  factory StaffGpsPing.fromJson(Map<String, dynamic> json) {
    final rawPts = json['routePoints'];
    final pts = <LatLng>[];
    if (rawPts is List) {
      for (final p in rawPts) {
        if (p is List && p.length >= 2) {
          final la = (p[0] is num) ? (p[0] as num).toDouble() : double.tryParse('${p[0]}');
          final ln = (p[1] is num) ? (p[1] as num).toDouble() : double.tryParse('${p[1]}');
          if (la != null && ln != null) pts.add(LatLng(la, ln));
        }
      }
    }
    return StaffGpsPing(
      username: (json['username'] ?? '').toString(),
      fullName: (json['fullName'] ?? '').toString(),
      role: (json['role'] ?? 'staff').toString(),
      staffRole: (json['staffRole'] ?? '').toString(),
      lat: (json['lat'] is num)
          ? (json['lat'] as num).toDouble()
          : double.tryParse('${json['lat'] ?? 0}') ?? 0,
      lng: (json['lng'] is num)
          ? (json['lng'] as num).toDouble()
          : double.tryParse('${json['lng'] ?? 0}') ?? 0,
      heading: (json['heading'] is num) ? (json['heading'] as num).toDouble() : null,
      speed: (json['speed'] is num) ? (json['speed'] as num).toDouble() : null,
      accuracy: (json['accuracy'] is num) ? (json['accuracy'] as num).toDouble() : null,
      sharing: json['sharing'] != false,
      stale: json['stale'] == true,
      ageSeconds: (json['ageSeconds'] is num) ? (json['ageSeconds'] as num).toInt() : 0,
      targetKind: (json['targetKind'] ?? '').toString(),
      targetId: (json['targetId'] ?? '').toString(),
      targetLabel: (json['targetLabel'] ?? '').toString(),
      destinationLat: (json['destinationLat'] is num)
          ? (json['destinationLat'] as num).toDouble()
          : null,
      destinationLng: (json['destinationLng'] is num)
          ? (json['destinationLng'] as num).toDouble()
          : null,
      routePoints: pts,
      updatedAt: (json['updatedAt'] ?? '').toString(),
    );
  }
}
