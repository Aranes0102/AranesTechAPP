import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/map_models.dart';
import '../../core/models/ops_models.dart';

enum SalesPeriod { today, week, month }

enum SalesTab { coinBoard, variance, reports }

enum VarianceFilter { all, shortOnly, overOnly }

enum ReportPeriod { today, week, month, all }

class HarvestVarianceRow {
  const HarvestVarianceRow({
    required this.vendoName,
    required this.routerLabel,
    required this.username,
    required this.record,
  });

  final String vendoName;
  final String routerLabel;
  final String username;
  final HarvestRecord record;
}

class SalesState {
  const SalesState({
    this.snapshot,
    this.vendos = const [],
    this.analytics,
    this.period = SalesPeriod.today,
    this.tab = SalesTab.coinBoard,
    this.varianceFilter = VarianceFilter.all,
    this.reportPeriod = ReportPeriod.month,
    this.loading = false,
    this.error,
  });

  final CoinBoardSnapshot? snapshot;
  final List<HarvestVendo> vendos;
  final SalesAnalyticsSnapshot? analytics;
  final SalesPeriod period;
  final SalesTab tab;
  final VarianceFilter varianceFilter;
  final ReportPeriod reportPeriod;
  final bool loading;
  final String? error;

  DateTime _referenceDate() {
    final t = analytics?.today.trim() ?? '';
    final parsed = t.isNotEmpty ? DateTime.tryParse(t) : null;
    if (parsed != null) {
      return DateTime(parsed.year, parsed.month, parsed.day);
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  List<SalesAnalyticsRow> filteredAnalyticsRows({String query = ''}) {
    final snap = analytics;
    if (snap == null) return const [];
    final q = query.trim().toLowerCase();
    final refDay = _referenceDate();
    final cutoff = switch (reportPeriod) {
      ReportPeriod.today => refDay,
      ReportPeriod.week => refDay.subtract(const Duration(days: 6)),
      ReportPeriod.month => refDay.subtract(const Duration(days: 29)),
      ReportPeriod.all => null,
    };
    return snap.rows.where((r) {
      if (cutoff != null) {
        final dt = DateTime.tryParse(r.at.trim());
        if (dt == null) return false;
        final rowDay = DateTime(dt.year, dt.month, dt.day);
        if (rowDay.isBefore(cutoff)) return false;
      }
      if (q.isEmpty) return true;
      final hay = '${r.customer} ${r.username} ${r.by} ${r.routerLabel} ${r.method} ${r.note} ${r.kind}'.toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  ({
    double gross,
    double net,
    double cashPay,
    double gcashPay,
    double harvest,
    int count,
  }) analyticsTotals({String query = ''}) {
    final rows = filteredAnalyticsRows(query: query);
    var gross = 0.0;
    var net = 0.0;
    var cashPay = 0.0;
    var gcashPay = 0.0;
    var harvest = 0.0;
    for (final r in rows) {
      gross += r.gross;
      net += r.net;
      if (r.isHarvest) {
        harvest += r.gross;
      } else if (r.isCash) {
        cashPay += r.gross;
      } else {
        gcashPay += r.gross;
      }
    }
    return (
      gross: gross,
      net: net,
      cashPay: cashPay,
      gcashPay: gcashPay,
      harvest: harvest,
      count: rows.length,
    );
  }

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

  List<HarvestVarianceRow> varianceRows({String query = ''}) {
    final q = query.trim().toLowerCase();
    final rows = <HarvestVarianceRow>[];
    for (final v in vendos) {
      for (final r in v.harvests) {
        if (!r.hasSystemCoins) continue;
        final matchesFilter = switch (varianceFilter) {
          VarianceFilter.all => true,
          VarianceFilter.shortOnly => r.isShort,
          VarianceFilter.overOnly => r.isOver,
        };
        if (!matchesFilter) continue;
        if (q.isNotEmpty) {
          final hay = '${v.displayName} ${v.routerLabel} ${r.by} ${r.at}'.toLowerCase();
          if (!hay.contains(q)) continue;
        }
        rows.add(
          HarvestVarianceRow(
            vendoName: v.displayName,
            routerLabel: v.routerLabel,
            username: v.username,
            record: r,
          ),
        );
      }
    }
    rows.sort((a, b) => b.record.at.compareTo(a.record.at));
    return rows;
  }

  ({double totalShort, double totalOver, double net}) varianceTotals() {
    var totalShort = 0.0;
    var totalOver = 0.0;
    for (final v in vendos) {
      for (final r in v.harvests) {
        if (!r.hasSystemCoins) continue;
        if (r.isShort) totalShort += r.effectiveDiff;
        if (r.isOver) totalOver += r.effectiveDiff;
      }
    }
    return (totalShort: totalShort, totalOver: totalOver, net: totalShort + totalOver);
  }

  SalesState copyWith({
    CoinBoardSnapshot? snapshot,
    List<HarvestVendo>? vendos,
    SalesAnalyticsSnapshot? analytics,
    SalesPeriod? period,
    SalesTab? tab,
    VarianceFilter? varianceFilter,
    ReportPeriod? reportPeriod,
    bool? loading,
    String? error,
    bool clearError = false,
  }) =>
      SalesState(
        snapshot: snapshot ?? this.snapshot,
        vendos: vendos ?? this.vendos,
        analytics: analytics ?? this.analytics,
        period: period ?? this.period,
        tab: tab ?? this.tab,
        varianceFilter: varianceFilter ?? this.varianceFilter,
        reportPeriod: reportPeriod ?? this.reportPeriod,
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
      final results = await Future.wait([
        _api.getSalesCoinBoard(),
        _api.getHarvest().catchError((_) => const <HarvestVendo>[]),
        _api
            .getSalesAnalytics()
            .then<SalesAnalyticsSnapshot?>((v) => v)
            .catchError((_) => null),
      ]);
      final snap = results[0] as CoinBoardSnapshot;
      final vendos = results[1] as List<HarvestVendo>;
      final analytics = results[2] as SalesAnalyticsSnapshot?;
      state = state.copyWith(
        snapshot: snap,
        vendos: vendos,
        analytics: analytics,
        loading: false,
        clearError: true,
      );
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

  void setTab(SalesTab tab) {
    state = state.copyWith(tab: tab);
  }

  void setVarianceFilter(VarianceFilter filter) {
    state = state.copyWith(varianceFilter: filter);
  }

  void setReportPeriod(ReportPeriod period) {
    state = state.copyWith(reportPeriod: period);
  }
}

final salesControllerProvider =
    NotifierProvider<SalesController, SalesState>(SalesController.new);
