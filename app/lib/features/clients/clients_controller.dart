import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/isp_dashboard_models.dart';

enum ClientSection { pppoe, hotspot }

class ClientsState {
  const ClientsState({
    this.section = ClientSection.pppoe,
    this.subFilter = 'active',
    this.routerId,
    this.loading = false,
    this.error,
    this.pppActive = const [],
    this.pppSecrets = const [],
    this.pppReconnect = const [],
    this.hsActive = const [],
    this.hsUsers = const [],
    this.hsBindings = const [],
  });

  final ClientSection section;
  final String subFilter;
  final String? routerId;
  final bool loading;
  final String? error;
  final List<PppActiveSession> pppActive;
  final List<PppSecret> pppSecrets;
  final List<PppReconnectRequest> pppReconnect;
  final List<HotspotActiveSession> hsActive;
  final List<HotspotUser> hsUsers;
  final List<HotspotBinding> hsBindings;

  ClientsState copyWith({
    ClientSection? section,
    String? subFilter,
    String? routerId,
    bool? loading,
    String? error,
    bool clearError = false,
    List<PppActiveSession>? pppActive,
    List<PppSecret>? pppSecrets,
    List<PppReconnectRequest>? pppReconnect,
    List<HotspotActiveSession>? hsActive,
    List<HotspotUser>? hsUsers,
    List<HotspotBinding>? hsBindings,
  }) =>
      ClientsState(
        section: section ?? this.section,
        subFilter: subFilter ?? this.subFilter,
        routerId: routerId ?? this.routerId,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        pppActive: pppActive ?? this.pppActive,
        pppSecrets: pppSecrets ?? this.pppSecrets,
        pppReconnect: pppReconnect ?? this.pppReconnect,
        hsActive: hsActive ?? this.hsActive,
        hsUsers: hsUsers ?? this.hsUsers,
        hsBindings: hsBindings ?? this.hsBindings,
      );
}

class ClientsController extends Notifier<ClientsState> {
  @override
  ClientsState build() => const ClientsState();

  IspApi get _api => ref.read(ispApiProvider);

  void setSection(ClientSection section) {
    state = state.copyWith(section: section, subFilter: 'active');
  }

  void setSubFilter(String filter) {
    state = state.copyWith(subFilter: filter);
  }

  Future<void> loadForRouter(String routerId) async {
    if (routerId.isEmpty) return;
    state = state.copyWith(routerId: routerId, loading: true, clearError: true);
    try {
      final results = await Future.wait([
        _api.getPppActive(routerId),
        _api.getPppSecrets(routerId),
        _api.getPppReconnectRequests(routerId).catchError((_) => const <PppReconnectRequest>[]),
        _api.getHotspotActive(routerId),
        _api.getHotspotUsers(routerId),
        _api.getHotspotBindings(routerId).catchError((_) => const <HotspotBinding>[]),
      ]);
      if (state.routerId != routerId) return;
      state = state.copyWith(
        loading: false,
        pppActive: results[0] as List<PppActiveSession>,
        pppSecrets: results[1] as List<PppSecret>,
        pppReconnect: results[2] as List<PppReconnectRequest>,
        hsActive: results[3] as List<HotspotActiveSession>,
        hsUsers: results[4] as List<HotspotUser>,
        hsBindings: results[5] as List<HotspotBinding>,
        clearError: true,
      );
    } on IspApiException catch (e) {
      if (state.routerId != routerId) return;
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      if (state.routerId != routerId) return;
      state = state.copyWith(
        loading: false,
        error: 'Hindi ma-load ang PPPoE/Hotspot data.',
      );
    }
  }

  Future<void> suspendPpp(String name) async {
    final rid = state.routerId;
    if (rid == null || rid.isEmpty) return;
    await _api.suspendPpp(routerId: rid, name: name);
    await loadForRouter(rid);
  }

  Future<void> reactivatePpp(String name) async {
    final rid = state.routerId;
    if (rid == null || rid.isEmpty) return;
    await _api.reactivatePpp(routerId: rid, name: name);
    await loadForRouter(rid);
  }

  Future<void> kickHotspot(String name) async {
    final rid = state.routerId;
    if (rid == null || rid.isEmpty) return;
    await _api.kickHotspot(routerId: rid, name: name);
    await loadForRouter(rid);
  }

  Future<void> banHotspot({required String mac, String name = ''}) async {
    final rid = state.routerId;
    if (rid == null || rid.isEmpty) return;
    await _api.banHotspot(routerId: rid, mac: mac, name: name);
    await loadForRouter(rid);
  }

  Future<void> addHotspotTime({required String name, required int seconds}) async {
    final rid = state.routerId;
    if (rid == null || rid.isEmpty) return;
    await _api.addHotspotTime(routerId: rid, name: name, seconds: seconds);
    await loadForRouter(rid);
  }
}

final clientsControllerProvider =
    NotifierProvider<ClientsController, ClientsState>(ClientsController.new);
