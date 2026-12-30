import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/ops_models.dart';

class StaffPayState {
  const StaffPayState({
    this.snapshot,
    this.history = const [],
    this.loading = false,
    this.loadingHistory = false,
    this.error,
  });

  final StaffPaySnapshot? snapshot;
  final List<StaffPayHistoryWeek> history;
  final bool loading;
  final bool loadingHistory;
  final String? error;

  StaffPayState copyWith({
    StaffPaySnapshot? snapshot,
    List<StaffPayHistoryWeek>? history,
    bool? loading,
    bool? loadingHistory,
    String? error,
    bool clearError = false,
  }) =>
      StaffPayState(
        snapshot: snapshot ?? this.snapshot,
        history: history ?? this.history,
        loading: loading ?? this.loading,
        loadingHistory: loadingHistory ?? this.loadingHistory,
        error: clearError ? null : (error ?? this.error),
      );
}

class StaffPayController extends Notifier<StaffPayState> {
  @override
  StaffPayState build() => const StaffPayState();

  IspApi get _api => ref.read(ispApiProvider);

  Future<void> load({String? week}) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final snap = await _api.getStaffPay(week: week);
      state = state.copyWith(snapshot: snap, loading: false, clearError: true);
    } on IspApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: 'Hindi ma-load ang Staff Pay.',
      );
    }
  }

  Future<void> loadHistory({int weeks = 12}) async {
    state = state.copyWith(loadingHistory: true, clearError: true);
    try {
      final list = await _api.getStaffPayHistory(weeks: weeks);
      state = state.copyWith(
        history: list,
        loadingHistory: false,
        clearError: true,
      );
    } on IspApiException catch (e) {
      state = state.copyWith(loadingHistory: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loadingHistory: false,
        error: 'Hindi ma-load ang payroll history.',
      );
    }
  }

  Future<void> changeWeek(int deltaWeeks) async {
    final cur = state.snapshot?.week;
    if (cur == null || cur.isEmpty) return;
    await load(week: shiftWeekYmd(cur, deltaWeeks));
  }

  Future<void> markJobDone(String jobId, bool done) async {
    await _api.markJobDone(jobId: jobId, done: done);
    await load(week: state.snapshot?.week);
  }

  Future<void> approveJob(String jobId, bool approved) async {
    await _api.approveJob(jobId: jobId, approved: approved);
    await load(week: state.snapshot?.week);
  }

  Future<void> setVale({
    required String staff,
    required double vale,
  }) async {
    final week = state.snapshot?.week;
    await _api.setStaffVale(staff: staff, vale: vale, week: week);
    await load(week: week);
    if (state.history.isNotEmpty) {
      await loadHistory();
    }
  }

  Future<void> setPayout({
    required String staff,
    required String status,
    String method = 'gcash',
    String ref = '',
  }) async {
    final week = state.snapshot?.week;
    await _api.setStaffPayout(
      staff: staff,
      status: status,
      method: method,
      ref: ref,
      week: week,
    );
    await load(week: week);
    if (state.history.isNotEmpty) {
      await loadHistory();
    }
  }

  Future<void> createJob({
    required String staff,
    required String kind,
    required String unit,
    String note = '',
    String? at,
  }) async {
    await _api.createStaffJob(
      staff: staff,
      kind: kind,
      unit: unit,
      note: note,
      at: at,
    );
    await load(week: state.snapshot?.week);
  }
}

final staffPayControllerProvider =
    NotifierProvider<StaffPayController, StaffPayState>(StaffPayController.new);
