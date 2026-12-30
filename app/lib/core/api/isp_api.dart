import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config.dart';
import '../models/customer_models.dart';
import '../models/isp_dashboard_models.dart';
import '../models/isp_user.dart';
import '../models/map_models.dart';
import '../models/ops_models.dart';
import '../models/soa_models.dart';
import '../notifications/push_service.dart';

class IspApiException implements Exception {
  const IspApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401;
  bool get isNetworkError => statusCode == null;

  @override
  String toString() => message;
}

class LoginResult {
  const LoginResult({required this.token, required this.user});

  final String token;
  final IspUser user;
}

class GoogleHandoffInit {
  const GoogleHandoffInit({
    required this.handoffId,
    required this.pollSecret,
    required this.startUrl,
  });

  final String handoffId;
  final String pollSecret;
  final String startUrl;
}

class GooglePollResult {
  const GooglePollResult({
    required this.status,
    this.login,
    this.error,
  });

  final String status;
  final LoginResult? login;
  final String? error;
}

class HarvestSubmitResult {
  const HarvestSubmitResult({
    required this.duplicate,
    this.resetError = '',
    this.resetCustError = '',
  });

  final bool duplicate;
  final String resetError;
  final String resetCustError;
}

class IspApi {
  IspApi({
    required this.baseUrl,
    Dio? dio,
    this._tokenReader,
    this._onUnauthorized,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl,
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 45),
                headers: const {'Content-Type': 'application/json'},
              ),
            );

  final String baseUrl;
  final Dio _dio;
  final String? Function()? _tokenReader;
  void Function()? _onUnauthorized;

  String? _inMemoryToken;
  String? _lastRefreshedToken;
  SoaRecord? _lastPaymentSoa;

  void setToken(String? token) {
    _inMemoryToken = token;
  }

  String? takeRefreshedToken() {
    final t = _lastRefreshedToken;
    _lastRefreshedToken = null;
    return t;
  }

  SoaRecord? takeLastPaymentSoa() {
    final r = _lastPaymentSoa;
    _lastPaymentSoa = null;
    return r;
  }

  void setUnauthorizedHandler(void Function()? handler) {
    _onUnauthorized = handler;
  }

  Options _authOptions({String? routerId}) {
    final token = _inMemoryToken ?? _tokenReader?.call();
    final headers = <String, dynamic>{};
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    if (routerId != null && routerId.trim().isNotEmpty) {
      headers['X-Router-Id'] = routerId.trim();
    }
    return headers.isEmpty ? Options() : Options(headers: headers);
  }

  Never _handleDioError(DioException e) {
    final code = e.response?.statusCode;
    final data = e.response?.data;
    String msg = e.message ?? 'Hindi maabot ang server.';
    if (data is Map && data['error'] != null && data['error'].toString().trim().isNotEmpty) {
      msg = data['error'].toString();
    } else if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.receiveTimeout) {
      msg = 'Mahina o walang internet connection.';
    }
    if (code == 401 && _inMemoryToken != null && _inMemoryToken!.isNotEmpty) {
      _onUnauthorized?.call();
    }
    throw IspApiException(msg, statusCode: code);
  }

  Future<LoginResult> login({
    required String username,
    required String password,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/login',
        data: {'username': username.trim(), 'password': password},
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException((body['error'] ?? 'Login failed.').toString());
      }
      final data = Map<String, dynamic>.from(body['data'] as Map);
      final token = (data['token'] ?? '').toString();
      final user = IspUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
      _inMemoryToken = token;
      return LoginResult(token: token, user: user);
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> logout() async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/logout',
        options: _authOptions(),
      );
    } catch (_) {
      // Clear local session even if server unreachable during logout.
    } finally {
      _inMemoryToken = null;
    }
  }

  Future<IspUser> me() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/isp-app/me',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException((body['error'] ?? 'Session invalid.').toString(), statusCode: 401);
      }
      final data = Map<String, dynamic>.from(body['data'] as Map);
      final refreshed = data['refreshedToken']?.toString().trim() ?? '';
      if (refreshed.isNotEmpty) {
        _lastRefreshedToken = refreshed;
        _inMemoryToken = refreshed;
      }
      return IspUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<bool> isGoogleSignInEnabled() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/isp-app/google/config',
      );
      final body = res.data ?? const {};
      final data = body['data'];
      return body['success'] == true && data is Map && data['enabled'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<GoogleHandoffInit> initGoogleSignIn() async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/google/init',
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi masimulan ang Google Sign-In.').toString(),
        );
      }
      final data = Map<String, dynamic>.from(body['data'] as Map);
      return GoogleHandoffInit(
        handoffId: (data['handoffId'] ?? '').toString(),
        pollSecret: (data['pollSecret'] ?? '').toString(),
        startUrl: (data['startUrl'] ?? '').toString(),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<GooglePollResult> pollGoogleSignIn({
    required String handoffId,
    required String pollSecret,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/google/poll',
        data: {'handoffId': handoffId, 'pollSecret': pollSecret},
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Nabigo ang Google Sign-In.').toString(),
        );
      }
      final data = Map<String, dynamic>.from(body['data'] as Map);
      final status = (data['status'] ?? 'pending').toString();
      if (status == 'authenticated') {
        final token = (data['token'] ?? '').toString();
        final user =
            IspUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
        _inMemoryToken = token;
        return GooglePollResult(
          status: status,
          login: LoginResult(token: token, user: user),
        );
      }
      return GooglePollResult(
        status: status,
        error: data['error']?.toString(),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<LoginResult> exchangeGoogleCode(String code) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/google/exchange',
        data: {'code': code.trim()},
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Invalid o nag-expire ang Google Sign-In code.')
              .toString(),
        );
      }
      final data = Map<String, dynamic>.from(body['data'] as Map);
      final token = (data['token'] ?? '').toString();
      final user =
          IspUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
      _inMemoryToken = token;
      return LoginResult(token: token, user: user);
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<HarvestVendo>> getHarvest() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/harvest',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi ma-load ang harvest list.').toString());
      }
      final list = body['data'];
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((m) => HarvestVendo.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<ScheduleTask>> getSchedule() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/schedule',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi ma-load ang schedule.').toString());
      }
      final data = body['data'];
      List<dynamic> rows = const [];
      if (data is List) {
        rows = data;
      } else if (data is Map && data['rows'] is List) {
        rows = data['rows'] as List;
      } else if (data is Map && data['items'] is List) {
        rows = data['items'] as List;
      }
      return rows
          .whereType<Map>()
          .map((m) => ScheduleTask.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<NetMapData> getNetmapData() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/netmap',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) return const NetMapData();
      final data = body['data'];
      if (data is! Map) return const NetMapData();
      final rawNodes = data['nodes'] is List ? data['nodes'] as List : const [];
      final nodes = rawNodes
          .whereType<Map>()
          .map((m) => NetMapNode.fromJson(Map<String, dynamic>.from(m)))
          .where((n) => n.lat != 0 || n.lng != 0)
          .toList();
      final links = <String, String>{};
      final rawLinks = data['links'];
      if (rawLinks is Map) {
        rawLinks.forEach((k, v) {
          final ks = k.toString().trim();
          final vs = v?.toString().trim() ?? '';
          if (ks.isNotEmpty && vs.isNotEmpty) links[ks] = vs;
        });
      }
      final roles = <String, String>{};
      final rawRoles = data['roles'];
      if (rawRoles is Map) {
        rawRoles.forEach((k, v) {
          final ks = k.toString().trim();
          final vs = v?.toString().trim() ?? '';
          if (ks.isNotEmpty && vs.isNotEmpty) roles[ks] = vs;
        });
      }
      return NetMapData(nodes: nodes, links: links, roles: roles);
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<NetMapNode>> getNetmap() async => (await getNetmapData()).nodes;

  Future<({List<NetMapOfflineDevice> offline, List<NetMapOfflineDevice> pending})>
      getOfflineVendos() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/troubleshoot/offline-list',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        return (
          offline: const <NetMapOfflineDevice>[],
          pending: const <NetMapOfflineDevice>[],
        );
      }
      final data = body['data'];
      if (data is! Map) {
        return (
          offline: const <NetMapOfflineDevice>[],
          pending: const <NetMapOfflineDevice>[],
        );
      }
      final offline = (data['offline'] is List ? data['offline'] as List : const [])
          .whereType<Map>()
          .map((m) => NetMapOfflineDevice.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      final pending = (data['pending'] is List ? data['pending'] as List : const [])
          .whereType<Map>()
          .map(
            (m) => NetMapOfflineDevice.fromJson(
              Map<String, dynamic>.from(m),
              isPending: true,
            ),
          )
          .toList();
      return (offline: offline, pending: pending);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        _handleDioError(e);
      }
      return (
        offline: const <NetMapOfflineDevice>[],
        pending: const <NetMapOfflineDevice>[],
      );
    }
  }

  Future<DiagnoseResult> diagnoseTarget({
    required String routerId,
    String vendoDeviceId = '',
    String vendoIp = '',
    String vendoName = '',
    String ipBlock = '',
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/diagnose',
        data: {
          'routerId': routerId,
          if (vendoDeviceId.isNotEmpty) 'vendoDeviceId': vendoDeviceId,
          if (vendoIp.isNotEmpty) 'vendoIp': vendoIp,
          if (vendoName.isNotEmpty) 'vendoName': vendoName,
          if (ipBlock.isNotEmpty) 'ipBlock': ipBlock,
        },
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-diagnose ngayon.').toString(),
        );
      }
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : const <String, dynamic>{};
      return DiagnoseResult.fromJson(data);
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<PushConfigResponse> getPushConfig() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/isp-app/push/config',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Push config error').toString());
      }
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : const <String, dynamic>{};
      return PushConfigResponse.fromJson(data);
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> registerFcmToken(String token) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/push/register',
        data: {'platform': 'android', 'token': token},
        options: _authOptions(),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> registerWebPushSubscription(Map<String, dynamic> sub) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/push/register',
        data: {'platform': 'web', 'subscription': sub},
        options: _authOptions(),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> unregisterPushDevice({String? token, String? endpoint}) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/push/unregister',
        data: {
          if (token != null && token.isNotEmpty) 'token': token,
          if (endpoint != null && endpoint.isNotEmpty) 'endpoint': endpoint,
        },
        options: _authOptions(),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<PushPrefs> updatePushPrefs(PushPrefs prefs) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/push/prefs',
        data: prefs.toJson(),
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : const <String, dynamic>{};
      return data['prefs'] is Map
          ? PushPrefs.fromJson(Map<String, dynamic>.from(data['prefs'] as Map))
          : prefs;
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<({int sent, int failed, int deviceCount})> sendTestPush() async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/push/test',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : const <String, dynamic>{};
      int n(dynamic v) => v is num ? v.toInt() : 0;
      return (
        sent: n(data['sent']),
        failed: n(data['failed']),
        deviceCount: n(data['deviceCount']),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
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
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/customers/${Uri.encodeComponent(username)}/harvest',
        data: {
          'coins': coins,
          'charged': charged,
          'internet': internet,
          'at': at,
          'reqId': reqId,
          if (notes.trim().isNotEmpty) 'note': notes.trim(),
        },
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi na-save ang harvest.').toString());
      }
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : const <String, dynamic>{};
      return HarvestSubmitResult(
        duplicate: data['duplicate'] == true,
        resetError: (data['resetError'] ?? '').toString(),
        resetCustError: (data['resetCustError'] ?? '').toString(),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<String> updateCustomerCoord({
    required String username,
    required String mapCoord,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/customers/${Uri.encodeComponent(username)}/coord',
        data: {'mapCoord': mapCoord},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi na-update ang GPS.').toString());
      }
      final data = body['data'] as Map?;
      return (data?['mapCoord'] ?? mapCoord).toString();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<String> updateJobCoord({
    required String jobId,
    required String mapCoord,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/jobs/${Uri.encodeComponent(jobId)}/coord',
        data: {'mapCoord': mapCoord},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi na-update ang GPS ng trabaho.').toString());
      }
      final data = body['data'] as Map?;
      return (data?['mapCoord'] ?? mapCoord).toString();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> pingGps({
    required double lat,
    required double lng,
    double? heading,
    double? speed,
    double? accuracy,
    String targetKind = '',
    String targetId = '',
    String targetLabel = '',
    double? destinationLat,
    double? destinationLng,
    List<List<double>> routePoints = const [],
  }) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/gps/ping',
        data: {
          'lat': lat,
          'lng': lng,
          if (heading != null && heading.isFinite) 'heading': heading,
          if (speed != null && speed.isFinite) 'speed': speed,
          if (accuracy != null && accuracy.isFinite) 'accuracy': accuracy,
          'targetKind': targetKind,
          'targetId': targetId,
          'targetLabel': targetLabel,
          if (destinationLat != null && destinationLng != null) ...{
            'destinationLat': destinationLat,
            'destinationLng': destinationLng,
          },
          if (routePoints.isNotEmpty) 'routePoints': routePoints,
        },
        options: _authOptions(),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) _onUnauthorized?.call();
      // Silent retry on next interval for transient GPS ping drops.
    }
  }

  Future<void> stopGps() async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/gps/stop',
        options: _authOptions(),
      );
    } catch (_) {}
  }

  Future<List<StaffGpsPing>> getLiveGps() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/isp-app/gps/live',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) return const [];
      return (body['data'] as List)
          .whereType<Map>()
          .map((m) => StaffGpsPing.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  // ===== PHASE 2: ROUTERS, JUANFI, PPPOE & HOTSPOT =====

  Future<({List<SavedRouter> routers, String? lastId})> getSavedRouters() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/saved-routers',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang saved routers.').toString(),
        );
      }
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : const <String, dynamic>{};
      final raw = data['routers'] is List ? data['routers'] as List : const [];
      final routers = raw
          .whereType<Map>()
          .map((m) => SavedRouter.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      final lastId = data['lastId']?.toString();
      return (routers: routers, lastId: lastId);
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<Map<String, bool>> getRouterReachability() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/saved-routers/reachability',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      final raw = body['data'];
      final out = <String, bool>{};
      if (raw is List) {
        for (final item in raw.whereType<Map>()) {
          final id = (item['id'] ?? '').toString();
          if (id.isNotEmpty) out[id] = item['reachable'] == true;
        }
      }
      return out;
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<RouterStatus> getRouterStatus(String routerId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/status',
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi maabot ang router.').toString(),
        );
      }
      final list = body['data'];
      final row = (list is List && list.isNotEmpty && list.first is Map)
          ? Map<String, dynamic>.from(list.first as Map)
          : const <String, dynamic>{};
      return RouterStatus.fromJson(
        row,
        identity: (body['identity'] ?? '').toString(),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<RouterSummary> getRouterSummary(String routerId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/summary',
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang dashboard summary.').toString(),
        );
      }
      return RouterSummary.fromJson(
        Map<String, dynamic>.from(body['data'] as Map),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<JuanfiDevice>> getJuanfiOverview() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/juanfi/overview',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang JuanFi devices.').toString(),
        );
      }
      return (body['data'] as List)
          .whereType<Map>()
          .map((m) => JuanfiDevice.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<JuanfiCoins> fetchJuanfiCoins({
    required String routerId,
    required String deviceId,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/juanfi/overview/coins',
        data: {'routerId': routerId, 'deviceId': deviceId},
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Unreachable').toString(),
        );
      }
      return JuanfiCoins.fromJson(
        Map<String, dynamic>.from(body['data'] as Map),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<String> runJuanfiAction({
    required String routerId,
    required String deviceId,
    required String action,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/juanfi/devices/${Uri.encodeComponent(deviceId)}/action',
        data: {'action': action},
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi nagtagumpay ang aksyon.').toString(),
        );
      }
      final data = body['data'] is Map ? body['data'] as Map : const {};
      return (data['label'] ?? 'Done').toString();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<PppActiveSession>> getPppActive(String routerId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/ppp/active',
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) {
        throw IspApiException((body['error'] ?? 'Hindi ma-load PPPoE active.').toString());
      }
      return (body['data'] as List)
          .whereType<Map>()
          .map((m) => PppActiveSession.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<PppSecret>> getPppSecrets(String routerId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/ppp/secrets',
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) {
        throw IspApiException((body['error'] ?? 'Hindi ma-load PPPoE secrets.').toString());
      }
      return (body['data'] as List)
          .whereType<Map>()
          .map((m) => PppSecret.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<PppReconnectRequest>> getPppReconnectRequests(String routerId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/ppp-reconnect-requests',
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) return const [];
      return (body['data'] as List)
          .whereType<Map>()
          .map((m) => PppReconnectRequest.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> suspendPpp({required String routerId, required String name}) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/ppp/suspend',
        data: {'name': name},
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi na-suspend ang PPPoE.').toString());
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> reactivatePpp({required String routerId, required String name}) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/ppp/reactivate',
        data: {'name': name},
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi na-reactivate ang PPPoE.').toString());
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<HotspotActiveSession>> getHotspotActive(String routerId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/hotspot/active',
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) {
        throw IspApiException((body['error'] ?? 'Hindi ma-load Hotspot active.').toString());
      }
      return (body['data'] as List)
          .whereType<Map>()
          .map((m) => HotspotActiveSession.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<HotspotUser>> getHotspotUsers(String routerId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/hotspot/users',
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) {
        throw IspApiException((body['error'] ?? 'Hindi ma-load Hotspot users.').toString());
      }
      return (body['data'] as List)
          .whereType<Map>()
          .map((m) => HotspotUser.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<HotspotBinding>> getHotspotBindings(String routerId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/hotspot/bindings',
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) return const [];
      return (body['data'] as List)
          .whereType<Map>()
          .map((m) => HotspotBinding.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> kickHotspot({required String routerId, required String name}) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/hotspot/kick',
        data: {'name': name},
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi na-kick ang user.').toString());
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> banHotspot({
    required String routerId,
    required String mac,
    String name = '',
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/hotspot/ban',
        data: {'mac': mac, if (name.isNotEmpty) 'name': name},
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi na-ban ang MAC.').toString());
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> addHotspotTime({
    required String routerId,
    required String name,
    required int seconds,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/hotspot/addtime',
        data: {'name': name, 'seconds': seconds},
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi madagdagan ang oras.').toString());
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  // ===== PHASE 3: SUPPORT TICKETS & STAFF PAY =====

  Future<List<SupportTicket>> getTickets() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/tickets',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) {
        throw IspApiException((body['error'] ?? 'Hindi ma-load ang tickets.').toString());
      }
      return (body['data'] as List)
          .whereType<Map>()
          .map((m) => SupportTicket.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> replyTicket({required String id, required String message}) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/tickets/${Uri.encodeComponent(id)}/reply',
        data: {'message': message},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi maipadala ang reply.').toString());
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> updateTicketStatus({
    required String id,
    required String status,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/tickets/${Uri.encodeComponent(id)}/status',
        data: {'status': status},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi ma-update ang status.').toString());
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<StaffPaySnapshot> getStaffPay({String? week}) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/staff-pay',
        queryParameters: (week != null && week.trim().isNotEmpty)
            ? {'week': week.trim()}
            : null,
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException((body['error'] ?? 'Hindi ma-load ang Staff Pay.').toString());
      }
      return StaffPaySnapshot.fromJson(
        Map<String, dynamic>.from(body['data'] as Map),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> markJobDone({required String jobId, required bool done}) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/staff-pay/job/${Uri.encodeComponent(jobId)}',
        data: {'done': done},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi ma-update ang trabaho.').toString());
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> approveJob({required String jobId, required bool approved}) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/staff-pay/job/${Uri.encodeComponent(jobId)}',
        data: {'approved': approved},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi ma-approve ang trabaho.').toString());
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> createStaffJob({
    required String staff,
    required String kind,
    required String unit,
    String note = '',
    String? at,
    bool done = false,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/staff-pay/job',
        data: {
          'staff': staff,
          'kind': kind,
          'unit': unit,
          if (note.trim().isNotEmpty) 'note': note.trim(),
          if (at != null && at.trim().isNotEmpty) 'at': at.trim(),
          if (done) 'done': true,
        },
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException((body['error'] ?? 'Hindi ma-save ang trabaho.').toString());
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<StaffMember>> getStaffList() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/staff',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang listahan ng staff.').toString(),
        );
      }
      final list = body['data'];
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((m) => StaffMember.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  // ===== SUPER-ADMIN QR / VPN PAYMENT APPROVALS =====

  Future<({List<AdminQrPayment> items, Map<String, int> counts})>
      getAdminQrPayments({String filter = 'needs_action'}) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/admin/payments',
        queryParameters: {'filter': filter},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang QR/VPN payments.').toString(),
        );
      }
      final data = Map<String, dynamic>.from(body['data'] as Map);
      final rawItems = data['items'];
      final items = rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((m) => AdminQrPayment.fromJson(Map<String, dynamic>.from(m)))
              .toList()
          : const <AdminQrPayment>[];
      final counts = <String, int>{};
      if (data['counts'] is Map) {
        (data['counts'] as Map).forEach((k, v) {
          counts[k.toString()] = v is num ? v.toInt() : int.tryParse('$v') ?? 0;
        });
      }
      return (items: items, counts: counts);
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<Uint8List> fetchQrPaymentReceiptBytes(String orderId) =>
      _fetchBytes('/api/admin/payments/${Uri.encodeComponent(orderId)}/receipt');

  Future<void> approveQrPayment({
    required String orderId,
    required String refNo,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/admin/payments/${Uri.encodeComponent(orderId)}/approve',
        data: {'refNo': refNo.trim()},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-approve ang bayad.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> rejectQrPayment({
    required String orderId,
    required String reason,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/admin/payments/${Uri.encodeComponent(orderId)}/reject',
        data: {'reason': reason.trim()},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-reject ang bayad.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> auditQrPayment(String orderId) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/admin/payments/${Uri.encodeComponent(orderId)}/audit',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-mark na audited.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  // ===== PHASE 4: FIELD PAYMENTS, APPROVALS & SALES COIN BOARD =====

  Future<String> recordCustomerPayment({
    required String username,
    required double amount,
    String? reqId,
  }) async {
    _lastPaymentSoa = null;
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/customers/${Uri.encodeComponent(username)}/payment',
        data: {
          'amount': amount,
          if (reqId != null && reqId.trim().isNotEmpty) 'reqId': reqId.trim(),
        },
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-record ang bayad.').toString(),
        );
      }
      final data = body['data'] is Map ? body['data'] as Map : const {};
      if (data['soa'] is Map) {
        _lastPaymentSoa = SoaRecord.fromJson(
          Map<String, dynamic>.from(data['soa'] as Map),
        );
      }
      final notes = data['notes'];
      if (notes is List && notes.isNotEmpty) return notes.join(' · ');
      return 'Bayad na-record (₱${amount.toStringAsFixed(0)}).';
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  // ===== CUSTOMER ACCOUNTS CRUD (PPPoE / IPoE / Vendo) =====

  Future<List<CustomerAccount>> getCustomers() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/customers',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang customer list.').toString(),
        );
      }
      final list = body['data'];
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((m) => CustomerAccount.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<CustomerLinkChoice>> getCustomerLinkChoices({
    required String routerId,
    required String type,
  }) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/customers/choices',
        queryParameters: {'routerId': routerId, 'type': type},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        return const [];
      }
      final list = body['data'];
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((m) => CustomerLinkChoice.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> createCustomer(Map<String, dynamic> payload) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/customers',
        data: payload,
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-save ang bagong customer.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> updateCustomer(
    String username,
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/customers/${Uri.encodeComponent(username)}',
        data: payload,
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-update ang customer.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<CustomerPaymentRequest>> getCustomerPayments() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/customer-payments',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang payments.').toString(),
        );
      }
      return (body['data'] as List)
          .whereType<Map>()
          .map((m) => CustomerPaymentRequest.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<Uint8List> fetchPaymentScreenshotBytes(String paymentId) async {
    try {
      final res = await _dio.get<List<int>>(
        '/api/customer-payments/${Uri.encodeComponent(paymentId)}/screenshot',
        options: _authOptions().copyWith(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> approveCustomerPayment(String paymentId) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/customer-payments/${Uri.encodeComponent(paymentId)}/approve',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-approve ang bayad.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> rejectCustomerPayment({
    required String paymentId,
    String note = '',
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/customer-payments/${Uri.encodeComponent(paymentId)}/reject',
        data: {if (note.trim().isNotEmpty) 'note': note.trim()},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-reject ang bayad.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<CoinBoardSnapshot> getSalesCoinBoard() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/sales/coin-board',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang sales coin board.').toString(),
        );
      }
      return CoinBoardSnapshot.fromJson(
        Map<String, dynamic>.from(body['data'] as Map),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  // ---- SOA PDF & 58mm Thermal Printer APIs ----

  Future<({SoaSettings settings, bool canEdit, bool isSuperAdmin})>
      getSoaSettings() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/isp-app/soa/settings',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang SOA settings.').toString(),
        );
      }
      final data = Map<String, dynamic>.from(body['data'] as Map);
      return (
        settings: SoaSettings.fromJson(
          Map<String, dynamic>.from(data['settings'] as Map),
        ),
        canEdit: data['canEdit'] == true,
        isSuperAdmin: data['isSuperAdmin'] == true,
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<SoaSettings> saveSoaSettings(SoaSettings settings) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/soa/settings',
        data: settings.toJson(),
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-save ang SOA settings.').toString(),
        );
      }
      final data = Map<String, dynamic>.from(body['data'] as Map);
      return SoaSettings.fromJson(
        Map<String, dynamic>.from(data['settings'] as Map),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> sendSoaTestEmail({
    required String email,
    required String serviceType,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/soa/test-email',
        data: {'email': email.trim(), 'serviceType': serviceType},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi naipadala ang test email.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<SoaRecord>> getSoaRecords({
    String serviceType = 'all',
    String query = '',
  }) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/isp-app/soa/records',
        queryParameters: {'serviceType': serviceType, 'q': query},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang SOA history.').toString(),
        );
      }
      final items = (body['data'] as Map)['items'];
      if (items is! List) return const [];
      return items
          .whereType<Map>()
          .map((m) => SoaRecord.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<SoaRecord> resendSoaEmail(String recordId, {String? email}) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/soa/records/${Uri.encodeComponent(recordId)}/resend',
        data: {if (email != null && email.trim().isNotEmpty) 'email': email.trim()},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi maipadala ang SOA email.').toString(),
        );
      }
      return SoaRecord.fromJson(
        Map<String, dynamic>.from((body['data'] as Map)['record'] as Map),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<SoaRecord> ensureSoaForPayment(String paymentId) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/isp-app/soa/from-payment/${Uri.encodeComponent(paymentId)}',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi magawa ang SOA para sa bayad na ito.').toString(),
        );
      }
      return SoaRecord.fromJson(
        Map<String, dynamic>.from((body['data'] as Map)['record'] as Map),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<Uint8List> _fetchBytes(String path, {Map<String, dynamic>? query}) async {
    try {
      final authOpts = _authOptions();
      final res = await _dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(
          headers: authOpts.headers,
          responseType: ResponseType.bytes,
        ),
      );
      return Uint8List.fromList(res.data ?? const <int>[]);
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<Uint8List> fetchSoaPdfBytes(String recordId) =>
      _fetchBytes('/api/isp-app/soa/records/${Uri.encodeComponent(recordId)}/pdf');

  Future<Uint8List> fetchSoaThermalPngBytes(String recordId) => _fetchBytes(
      '/api/isp-app/soa/records/${Uri.encodeComponent(recordId)}/thermal.png');

  Future<Uint8List> fetchSoaPreviewThermalPngBytes(String serviceType) =>
      _fetchBytes('/api/isp-app/soa/preview/thermal.png',
          query: {'serviceType': serviceType});

  Future<List<ThermalPrintLine>> fetchSoaThermalLines(String recordId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/isp-app/soa/records/${Uri.encodeComponent(recordId)}/thermal-lines',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      final data = body['data'];
      final raw = data is Map ? data['lines'] : null;
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => ThermalPrintLine.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<ThermalPrintLine>> fetchSoaPreviewThermalLines(
      String serviceType) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/isp-app/soa/preview/thermal-lines',
        queryParameters: {'serviceType': serviceType},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      final data = body['data'];
      final raw = data is Map ? data['lines'] : null;
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => ThermalPrintLine.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> deleteTicket(String id) async {
    try {
      final res = await _dio.delete<Map<String, dynamic>>(
        '/api/tickets/${Uri.encodeComponent(id)}',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-delete ang ticket.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<SalesAnalyticsSnapshot> getSalesAnalytics() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/sales/analytics',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang sales analytics.').toString(),
        );
      }
      return SalesAnalyticsSnapshot.fromJson(
        Map<String, dynamic>.from(body['data'] as Map),
      );
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<HotspotRatePreset>> getHotspotRatesConfig(String routerId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/hotspot/rates-config',
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! Map) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang hotspot rates.').toString(),
        );
      }
      final data = Map<String, dynamic>.from(body['data'] as Map);
      final raw = data['rates'] is List ? data['rates'] as List : const [];
      return raw
          .whereType<Map>()
          .map((m) => HotspotRatePreset.fromJson(Map<String, dynamic>.from(m)))
          .where((p) => p.minutes > 0)
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> createHotspotVoucher({
    required String routerId,
    required String code,
    required int seconds,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/hotspot/addtime',
        data: {'name': code, 'seconds': seconds},
        options: _authOptions(routerId: routerId),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi magawa ang voucher.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> setStaffVale({
    required String staff,
    required double vale,
    String? week,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/staff-pay/vale',
        data: {
          'staff': staff,
          'vale': vale,
          if (week != null && week.isNotEmpty) 'week': week,
        },
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-update ang vale.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> setStaffPayout({
    required String staff,
    required String status,
    String method = 'gcash',
    String ref = '',
    String? week,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/staff-pay/payout',
        data: {
          'staff': staff,
          'status': status,
          'method': method,
          if (ref.trim().isNotEmpty) 'ref': ref.trim(),
          if (week != null && week.isNotEmpty) 'week': week,
        },
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-update ang payout status.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<List<StaffPayHistoryWeek>> getStaffPayHistory({int weeks = 12}) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/staff-pay/history',
        queryParameters: {'weeks': weeks},
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true || body['data'] is! List) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-load ang payroll history.').toString(),
        );
      }
      return (body['data'] as List)
          .whereType<Map>()
          .map(
              (m) => StaffPayHistoryWeek.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> saveRouter({
    required String label,
    required String host,
    required int port,
    required String user,
    required String password,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/saved-routers',
        data: {
          'label': label.trim(),
          'host': host.trim(),
          'port': '$port',
          'user': user.trim(),
          'password': password,
        },
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-save ang router.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }

  Future<void> deleteSavedRouter(String id) async {
    try {
      final res = await _dio.delete<Map<String, dynamic>>(
        '/api/saved-routers/${Uri.encodeComponent(id)}',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) {
        throw IspApiException(
          (body['error'] ?? 'Hindi ma-delete ang router.').toString(),
        );
      }
    } on DioException catch (e) {
      _handleDioError(e);
    }
  }
}

final ispApiProvider = Provider<IspApi>((ref) {
  final cfg = ref.watch(appConfigProvider);
  return IspApi(baseUrl: cfg.apiBaseUrl);
});
