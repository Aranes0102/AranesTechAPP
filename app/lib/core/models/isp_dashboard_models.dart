int _asInt(dynamic v) {
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? 0}') ?? 0;
}

double _asDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? 0}') ?? 0;
}

bool _asBool(dynamic v) {
  if (v is bool) return v;
  final s = '${v ?? ''}'.trim().toLowerCase();
  return s == 'true' || s == '1' || s == 'yes';
}

String _asStr(dynamic v) => (v ?? '').toString();

String formatBytes(num bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '${bytes.round()} B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

class SavedRouter {
  const SavedRouter({
    required this.id,
    required this.label,
    required this.host,
    required this.port,
    this.user = '',
    this.password = '',
    this.reachable,
  });

  final String id;
  final String label;
  final String host;
  final int port;
  final String user;
  final String password;
  final bool? reachable;

  String get displayName => label.trim().isNotEmpty ? label.trim() : '$host:$port';

  SavedRouter copyWith({String? password, bool? reachable}) => SavedRouter(
        id: id,
        label: label,
        host: host,
        port: port,
        user: user,
        password: password ?? this.password,
        reachable: reachable ?? this.reachable,
      );

  factory SavedRouter.fromJson(Map<String, dynamic> json) => SavedRouter(
        id: _asStr(json['id']),
        label: _asStr(json['label']),
        host: _asStr(json['host']),
        port: _asInt(json['port']) == 0 ? 8728 : _asInt(json['port']),
        user: _asStr(json['user']),
        password: _asStr(json['password']),
        reachable: json.containsKey('reachable') ? _asBool(json['reachable']) : null,
      );
}

class RouterStatus {
  const RouterStatus({
    this.identity = '',
    this.cpuLoad = 0,
    this.uptime = '',
    this.freeMemory = 0,
    this.totalMemory = 0,
    this.version = '',
    this.boardName = '',
  });

  final String identity;
  final int cpuLoad;
  final String uptime;
  final int freeMemory;
  final int totalMemory;
  final String version;
  final String boardName;

  int get usedMemory => (totalMemory - freeMemory).clamp(0, totalMemory);

  double get memoryUsedFraction =>
      totalMemory > 0 ? (usedMemory / totalMemory).clamp(0.0, 1.0) : 0.0;

  factory RouterStatus.fromJson(Map<String, dynamic> json, {String identity = ''}) =>
      RouterStatus(
        identity: identity.isNotEmpty ? identity : _asStr(json['identity']),
        cpuLoad: _asInt(json['cpu-load'] ?? json['cpuLoad']),
        uptime: _asStr(json['uptime']),
        freeMemory: _asInt(json['free-memory'] ?? json['freeMemory']),
        totalMemory: _asInt(json['total-memory'] ?? json['totalMemory']),
        version: _asStr(json['version']),
        boardName: _asStr(json['board-name'] ?? json['boardName']),
      );
}

class RouterSummary {
  const RouterSummary({
    this.hotspotActive = 0,
    this.hotspotTotalUsers = 0,
    this.pppActive = 0,
    this.pppTotalSecrets = 0,
    this.pppOfflineCount = 0,
    this.activeOneDayPlusCount = 0,
  });

  final int hotspotActive;
  final int hotspotTotalUsers;
  final int pppActive;
  final int pppTotalSecrets;
  final int pppOfflineCount;
  final int activeOneDayPlusCount;

  factory RouterSummary.fromJson(Map<String, dynamic> json) {
    final hs = json['hotspot'] is Map
        ? Map<String, dynamic>.from(json['hotspot'] as Map)
        : const <String, dynamic>{};
    final ppp = json['ppp'] is Map
        ? Map<String, dynamic>.from(json['ppp'] as Map)
        : const <String, dynamic>{};
    final oneDayRaw = hs['activeOneDayPlus'] ?? json['activeOneDayPlusHosts'];
    final pppOffRaw = ppp['offline'] ?? ppp['enabledOffline'] ?? json['pppEnabledOffline'];

    return RouterSummary(
      hotspotActive: _asInt(hs['active'] ?? json['hotspotActive']),
      hotspotTotalUsers: _asInt(
        hs['total'] ?? hs['users'] ?? hs['totalUsers'] ?? json['hotspotUsers'],
      ),
      pppActive: _asInt(ppp['active'] ?? json['pppActive']),
      pppTotalSecrets: _asInt(
        ppp['total'] ?? ppp['secrets'] ?? ppp['totalSecrets'] ?? json['pppSecrets'],
      ),
      pppOfflineCount: pppOffRaw is List ? pppOffRaw.length : _asInt(pppOffRaw),
      activeOneDayPlusCount:
          oneDayRaw is List ? oneDayRaw.length : _asInt(oneDayRaw),
    );
  }
}

class JuanfiDevice {
  const JuanfiDevice({
    required this.routerId,
    required this.routerLabel,
    required this.deviceId,
    required this.name,
    required this.ip,
  });

  final String routerId;
  final String routerLabel;
  final String deviceId;
  final String name;
  final String ip;

  String get key => '$routerId:$deviceId';

  factory JuanfiDevice.fromJson(Map<String, dynamic> json) => JuanfiDevice(
        routerId: _asStr(json['routerId']),
        routerLabel: _asStr(json['routerLabel']),
        deviceId: _asStr(json['deviceId'] ?? json['id']),
        name: _asStr(json['name']),
        ip: _asStr(json['ip']),
      );
}

class JuanfiCoins {
  const JuanfiCoins({
    this.totalCoins = 0,
    this.coins = 0,
    this.customers = 0,
    this.netOnline = false,
    this.version = '',
    this.loading = false,
    this.error,
  });

  final double totalCoins;
  final double coins;
  final int customers;
  final bool netOnline;
  final String version;
  final bool loading;
  final String? error;

  factory JuanfiCoins.fromJson(Map<String, dynamic> json) => JuanfiCoins(
        totalCoins: _asDouble(json['totalCoins']),
        coins: _asDouble(json['coins']),
        customers: _asInt(json['customers']),
        netOnline: _asBool(json['netOnline']),
        version: _asStr(json['version']),
      );
}

class PppActiveSession {
  const PppActiveSession({
    required this.name,
    this.address = '',
    this.callerId = '',
    this.uptime = '',
    this.service = '',
  });

  final String name;
  final String address;
  final String callerId;
  final String uptime;
  final String service;

  factory PppActiveSession.fromJson(Map<String, dynamic> json) =>
      PppActiveSession(
        name: _asStr(json['name'] ?? json['user']),
        address: _asStr(json['address']),
        callerId: _asStr(json['caller-id'] ?? json['callerId']),
        uptime: _asStr(json['uptime']),
        service: _asStr(json['service']),
      );
}

class PppSecret {
  const PppSecret({
    required this.name,
    this.profile = '',
    this.disabled = false,
    this.comment = '',
    this.lastLoggedOut = '',
  });

  final String name;
  final String profile;
  final bool disabled;
  final String comment;
  final String lastLoggedOut;

  factory PppSecret.fromJson(Map<String, dynamic> json) => PppSecret(
        name: _asStr(json['name']),
        profile: _asStr(json['profile']),
        disabled: _asBool(json['disabled']),
        comment: _asStr(json['comment']),
        lastLoggedOut: _asStr(json['last-logged-out'] ?? json['lastLoggedOut']),
      );
}

class PppReconnectRequest {
  const PppReconnectRequest({
    required this.name,
    this.requestedAt = '',
    this.note = '',
  });

  final String name;
  final String requestedAt;
  final String note;

  factory PppReconnectRequest.fromJson(Map<String, dynamic> json) =>
      PppReconnectRequest(
        name: _asStr(json['name'] ?? json['username'] ?? json['user']),
        requestedAt: _asStr(json['requestedAt'] ?? json['at'] ?? json['createdAt']),
        note: _asStr(json['note'] ?? json['reason']),
      );
}

class HotspotActiveSession {
  const HotspotActiveSession({
    required this.user,
    this.address = '',
    this.macAddress = '',
    this.uptime = '',
    this.sessionTimeLeft = '',
    this.limitUptime = '',
    this.server = '',
    this.comment = '',
  });

  final String user;
  final String address;
  final String macAddress;
  final String uptime;
  final String sessionTimeLeft;
  final String limitUptime;
  final String server;
  final String comment;

  factory HotspotActiveSession.fromJson(Map<String, dynamic> json) =>
      HotspotActiveSession(
        user: _asStr(json['user'] ?? json['name']),
        address: _asStr(json['address']),
        macAddress: _asStr(json['mac-address'] ?? json['macAddress']),
        uptime: _asStr(json['uptime']),
        sessionTimeLeft:
            _asStr(json['session-time-left'] ?? json['sessionTimeLeft']),
        limitUptime: _asStr(json['limit-uptime'] ?? json['limitUptime']),
        server: _asStr(json['server']),
        comment: _asStr(json['comment']),
      );
}

class HotspotUser {
  const HotspotUser({
    required this.name,
    this.profile = '',
    this.limitUptime = '',
    this.uptime = '',
    this.disabled = false,
    this.comment = '',
  });

  final String name;
  final String profile;
  final String limitUptime;
  final String uptime;
  final bool disabled;
  final String comment;

  factory HotspotUser.fromJson(Map<String, dynamic> json) => HotspotUser(
        name: _asStr(json['name']),
        profile: _asStr(json['profile']),
        limitUptime: _asStr(json['limit-uptime'] ?? json['limitUptime']),
        uptime: _asStr(json['uptime']),
        disabled: _asBool(json['disabled']),
        comment: _asStr(json['comment']),
      );
}

class HotspotBinding {
  const HotspotBinding({
    required this.mac,
    this.name = '',
    this.bound = false,
    this.permanent = false,
    this.unbindAt = '',
    this.maxLimit = '',
  });

  final String mac;
  final String name;
  final bool bound;
  final bool permanent;
  final String unbindAt;
  final String maxLimit;

  factory HotspotBinding.fromJson(Map<String, dynamic> json) => HotspotBinding(
        mac: _asStr(json['mac'] ?? json['mac-address']),
        name: _asStr(json['name']),
        bound: _asBool(json['bound']),
        permanent: _asBool(json['permanent']),
        unbindAt: _asStr(json['unbindAt']),
        maxLimit: _asStr(json['maxLimit'] ?? json['max-limit']),
      );
}
