import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/isp_dashboard_models.dart';

class JuanfiState {
  const JuanfiState({
    this.devices = const [],
    this.coinsByKey = const {},
    this.selectedRouterFilter,
    this.loading = false,
    this.checkingAll = false,
    this.error,
  });

  final List<JuanfiDevice> devices;
  final Map<String, JuanfiCoins> coinsByKey;
  final String? selectedRouterFilter;
  final bool loading;
  final bool checkingAll;
  final String? error;

  List<String> get routerLabels {
    final labels = devices
        .map((d) => d.routerLabel)
        .where((l) => l.trim().isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return labels;
  }

  List<JuanfiDevice> filteredDevices({String query = ''}) {
    final q = query.trim().toLowerCase();
    return devices.where((d) {
      if (selectedRouterFilter != null &&
          selectedRouterFilter!.isNotEmpty &&
          d.routerLabel != selectedRouterFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return d.name.toLowerCase().contains(q) ||
          d.ip.toLowerCase().contains(q) ||
          d.routerLabel.toLowerCase().contains(q);
    }).toList();
  }

  double get visibleCoinsTotal {
    double sum = 0;
    for (final d in filteredDevices()) {
      final c = coinsByKey[d.key];
      if (c != null && c.error == null && !c.loading) {
        sum += c.coins;
      }
    }
    return sum;
  }

  JuanfiState copyWith({
    List<JuanfiDevice>? devices,
    Map<String, JuanfiCoins>? coinsByKey,
    String? selectedRouterFilter,
    bool clearRouterFilter = false,
    bool? loading,
    bool? checkingAll,
    String? error,
    bool clearError = false,
  }) =>
      JuanfiState(
        devices: devices ?? this.devices,
        coinsByKey: coinsByKey ?? this.coinsByKey,
        selectedRouterFilter: clearRouterFilter
            ? null
            : (selectedRouterFilter ?? this.selectedRouterFilter),
        loading: loading ?? this.loading,
        checkingAll: checkingAll ?? this.checkingAll,
        error: clearError ? null : (error ?? this.error),
      );
}

class JuanfiController extends Notifier<JuanfiState> {
  @override
  JuanfiState build() => const JuanfiState();

  IspApi get _api => ref.read(ispApiProvider);

  Future<void> loadDevices() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final list = await _api.getJuanfiOverview();
      state = state.copyWith(devices: list, loading: false, clearError: true);
    } on IspApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: 'Hindi ma-load ang JuanFi devices.',
      );
    }
  }

  void setRouterFilter(String? label) {
    if (label == null || label.isEmpty) {
      state = state.copyWith(clearRouterFilter: true);
    } else {
      state = state.copyWith(selectedRouterFilter: label);
    }
  }

  Future<void> checkDeviceCoins(JuanfiDevice dev) async {
    final cur = Map<String, JuanfiCoins>.from(state.coinsByKey);
    cur[dev.key] = const JuanfiCoins(loading: true);
    state = state.copyWith(coinsByKey: cur);
    try {
      final coins = await _api.fetchJuanfiCoins(
        routerId: dev.routerId,
        deviceId: dev.deviceId,
      );
      final next = Map<String, JuanfiCoins>.from(state.coinsByKey);
      next[dev.key] = coins;
      state = state.copyWith(coinsByKey: next);
    } on IspApiException catch (e) {
      final next = Map<String, JuanfiCoins>.from(state.coinsByKey);
      next[dev.key] = JuanfiCoins(error: e.message);
      state = state.copyWith(coinsByKey: next);
    } catch (_) {
      final next = Map<String, JuanfiCoins>.from(state.coinsByKey);
      next[dev.key] = const JuanfiCoins(error: 'Unreachable');
      state = state.copyWith(coinsByKey: next);
    }
  }

  Future<void> checkAllCoins() async {
    final targets = state.filteredDevices();
    if (targets.isEmpty || state.checkingAll) return;
    state = state.copyWith(checkingAll: true);
    try {
      // Concurrency of 2 to avoid overloading MikroTik API sockets.
      for (var i = 0; i < targets.length; i += 2) {
        final batch = targets.skip(i).take(2).toList();
        await Future.wait(batch.map(checkDeviceCoins));
      }
    } finally {
      state = state.copyWith(checkingAll: false);
    }
  }

  Future<String> runAction(JuanfiDevice dev, String action) async {
    final label = await _api.runJuanfiAction(
      routerId: dev.routerId,
      deviceId: dev.deviceId,
      action: action,
    );
    await checkDeviceCoins(dev);
    return label;
  }
}

final juanfiControllerProvider =
    NotifierProvider<JuanfiController, JuanfiState>(JuanfiController.new);
