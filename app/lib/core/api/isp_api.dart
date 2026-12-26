import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config.dart';
import '../models/isp_user.dart';
import '../models/map_models.dart';

class IspApiException implements Exception {
  const IspApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

class LoginResult {
  const LoginResult({required this.token, required this.user});

  final String token;
  final IspUser user;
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
  final void Function()? _onUnauthorized;

  String? _inMemoryToken;

  void setToken(String? token) {
    _inMemoryToken = token;
  }

  Options _authOptions() {
    final token = _inMemoryToken ?? _tokenReader?.call();
    if (token != null && token.isNotEmpty) {
      return Options(headers: {'Authorization': 'Bearer $token'});
    }
    return Options();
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
    if (code == 401) _onUnauthorized?.call();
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
      return IspUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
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

  Future<List<NetMapNode>> getNetmap() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/netmap',
        options: _authOptions(),
      );
      final body = res.data ?? const {};
      if (body['success'] != true) return const [];
      final data = body['data'];
      final rawNodes = (data is Map && data['nodes'] is List) ? data['nodes'] as List : const [];
      return rawNodes
          .whereType<Map>()
          .map((m) => NetMapNode.fromJson(Map<String, dynamic>.from(m)))
          .where((n) => n.lat != 0 || n.lng != 0)
          .toList();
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
}

final ispApiProvider = Provider<IspApi>((ref) {
  final cfg = ref.watch(appConfigProvider);
  return IspApi(baseUrl: cfg.apiBaseUrl);
});
