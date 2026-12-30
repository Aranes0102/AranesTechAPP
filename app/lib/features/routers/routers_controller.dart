import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/isp_dashboard_models.dart';

class RoutersState {
  const RoutersState({
    this.routers = const [],
    this.selectedRouterId,
    this.reachability = const {},
    this.status,
    this.summary,
    this.loadingRouters = false,
    this.loadingStatus = false,
    this.error,
  });

  final List<SavedRouter> routers;
  final String? selectedRouterId;
  final Map<String, bool> reachability;
  final RouterStatus? status;
  final RouterSummary? summary;
  final bool loadingRouters;
  final bool loadingStatus;
  final String? error;

  SavedRouter? get selectedRouter {
    final id = selectedRouterId;
    if (id == null || id.isEmpty) return null;
    for (final r in routers) {
      if (r.id == id) return r;
    }
    return null;
  }

  RoutersState copyWith({
    List<SavedRouter>? routers,
    String? selectedRouterId,
    Map<String, bool>? reachability,
    RouterStatus? status,
    bool clearStatus = false,
    RouterSummary? summary,
    bool clearSummary = false,
    bool? loadingRouters,
    bool? loadingStatus,
    String? error,
    bool clearError = false,
  }) =>
      RoutersState(
        routers: routers ?? this.routers,
        selectedRouterId: selectedRouterId ?? this.selectedRouterId,
        reachability: reachability ?? this.reachability,
        status: clearStatus ? null : (status ?? this.status),
        summary: clearSummary ? null : (summary ?? this.summary),
        loadingRouters: loadingRouters ?? this.loadingRouters,
        loadingStatus: loadingStatus ?? this.loadingStatus,
        error: clearError ? null : (error ?? this.error),
      );
}

class RoutersController extends Notifier<RoutersState> {
  @override
  RoutersState build() => const RoutersState();

  IspApi get _api => ref.read(ispApiProvider);

  Future<void> loadRouters() async {
    state = state.copyWith(loadingRouters: true, clearError: true);
    try {
      final res = await _api.getSavedRouters();
      final list = res.routers;
      String? pick = state.selectedRouterId;
      if (pick == null || !list.any((r) => r.id == pick)) {
        if (res.lastId != null && list.any((r) => r.id == res.lastId)) {
          pick = res.lastId;
        } else if (list.isNotEmpty) {
          pick = list.first.id;
        }
      }
      state = state.copyWith(
        routers: list,
        selectedRouterId: pick,
        loadingRouters: false,
      );
      unawaited(checkReachability());
      if (pick != null) {
        await loadSelectedRouterDetails(pick);
      }
    } on IspApiException catch (e) {
      state = state.copyWith(loadingRouters: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loadingRouters: false,
        error: 'Hindi ma-load ang saved routers.',
      );
    }
  }

  Future<void> checkReachability() async {
    try {
      final map = await _api.getRouterReachability();
      state = state.copyWith(reachability: map);
    } catch (_) {
      // Non-fatal; leave reachability dots unknown.
    }
  }

  Future<void> selectRouter(String routerId) async {
    state = state.copyWith(
      selectedRouterId: routerId,
      clearStatus: true,
      clearSummary: true,
      clearError: true,
    );
    await loadSelectedRouterDetails(routerId);
  }

  Future<void> loadSelectedRouterDetails([String? explicitId]) async {
    final rid = explicitId ?? state.selectedRouterId;
    if (rid == null || rid.isEmpty) return;
    state = state.copyWith(loadingStatus: true, clearError: true);
    try {
      final results = await Future.wait([
        _api.getRouterStatus(rid),
        _api.getRouterSummary(rid),
      ]);
      if (state.selectedRouterId != rid) return;
      state = state.copyWith(
        status: results[0] as RouterStatus,
        summary: results[1] as RouterSummary,
        loadingStatus: false,
        clearError: true,
      );
    } on IspApiException catch (e) {
      if (state.selectedRouterId != rid) return;
      state = state.copyWith(loadingStatus: false, error: e.message);
    } catch (_) {
      if (state.selectedRouterId != rid) return;
      state = state.copyWith(
        loadingStatus: false,
        error: 'Hindi maabot ang napiling router.',
      );
    }
  }

  Future<void> saveRouter({
    required String label,
    required String host,
    required int port,
    required String user,
    required String password,
    String? editingRouterId,
  }) async {
    await _api.saveRouter(
      label: label,
      host: host,
      port: port,
      user: user,
      password: password,
    );
    if (editingRouterId != null && editingRouterId.isNotEmpty) {
      final after = await _api.getSavedRouters();
      final oldStillThere = after.routers.any((r) => r.id == editingRouterId);
      final hasDifferentNew = after.routers.any(
        (r) =>
            r.id != editingRouterId &&
            r.host == host.trim() &&
            r.port == port &&
            r.user == user.trim(),
      );
      if (oldStillThere && hasDifferentNew) {
        await _api.deleteSavedRouter(editingRouterId);
      }
    }
    await loadRouters();
  }

  Future<void> deleteRouter(String routerId) async {
    await _api.deleteSavedRouter(routerId);
    if (state.selectedRouterId == routerId) {
      state = state.copyWith(
        clearStatus: true,
        clearSummary: true,
      );
    }
    await loadRouters();
  }
}

final routersControllerProvider =
    NotifierProvider<RoutersController, RoutersState>(RoutersController.new);
