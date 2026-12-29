import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/ops_models.dart';

enum SalesPeriod { today, week, month }

class SalesState {
  const SalesState({
    this.snapshot,
    this.period = SalesPeriod.today,
    this.loading = false,
    this.error,
  });

  final CoinBoardSnapshot? snapshot;
  final SalesPeriod period;
  final bool loading;
  final String? error;

  CoinBucket get activeTotal {
    final snap = snapshot;
    if (snap == null) return const CoinBucket();
    return switch (period) {
      SalesPeriod.today => snap.todayTotal,
      SalesPeriod.week => snap.weekTotal,
      SalesPeriod.month => snap.monthTotal,
    };
  }

  CoinBucket bucketFor(CoinBoardRow row) => switch (period) {
        SalesPeriod.today => row.today,
        SalesPeriod.week => row.week,
        SalesPeriod.month => row.month,
      };

  List<CoinBoardRow> rankedRows({String query = ''}) {
    final q = query.trim().toLowerCase();
    final rows = (snapshot?.rows ?? const <CoinBoardRow>[])
        .where((r) =>
            q.isEmpty ||
            r.vendoName.toLowerCase().contains(q) ||
            r.routerLabel.toLowerCase().contains(q))
        .toList();
    rows.sort((a, b) {
      final ba = bucketFor(a);
      final bb = bucketFor(b);
      final byAmt = bb.amount.compareTo(ba.amount);
      if (byAmt != 0) return byAmt;
      return bb.count.compareTo(ba.count);
    });
    return rows;
  }

  SalesState copyWith({
    CoinBoardSnapshot? snapshot,
    SalesPeriod? period,
    bool? loading,
    String? error,
    bool clearError = false,
  }) =>
      SalesState(
        snapshot: snapshot ?? this.snapshot,
        period: period ?? this.period,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
      );
}

class SalesController extends Notifier<SalesState> {
  @override
  SalesState build() => const SalesState();

  IspApi get _api => ref.read(ispApiProvider);

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final snap = await _api.getSalesCoinBoard();
      state = state.copyWith(snapshot: snap, loading: false, clearError: true);
    } on IspApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: 'Hindi ma-load ang sales coin board.',
      );
    }
  }

  void setPeriod(SalesPeriod period) {
    state = state.copyWith(period: period);
  }
}

final salesControllerProvider =
    NotifierProvider<SalesController, SalesState>(SalesController.new);
