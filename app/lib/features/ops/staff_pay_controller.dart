import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/ops_models.dart';

class StaffPayState {
  const StaffPayState({
    this.snapshot,
    this.loading = false,
    this.error,
  });

  final StaffPaySnapshot? snapshot;
  final bool loading;
  final String? error;

  StaffPayState copyWith({
    StaffPaySnapshot? snapshot,
    bool? loading,
    String? error,
    bool clearError = false,
  }) =>
      StaffPayState(
        snapshot: snapshot ?? this.snapshot,
        loading: loading ?? this.loading,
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
