import 'dart:math' as math;
import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/isp_dashboard_models.dart';
import 'package:aranestech_isp_app/core/models/isp_user.dart';
import 'package:aranestech_isp_app/core/models/map_models.dart';
import 'package:aranestech_isp_app/core/models/ops_models.dart';
import 'package:aranestech_isp_app/features/auth/auth_controller.dart';
import 'package:aranestech_isp_app/features/ops/sales_controller.dart';
import 'package:aranestech_isp_app/features/ops/sales_screen.dart';
import 'package:aranestech_isp_app/features/ops/staff_pay_controller.dart';
import 'package:aranestech_isp_app/features/ops/staff_pay_screen.dart';
import 'package:aranestech_isp_app/features/ops/tickets_controller.dart';
import 'package:aranestech_isp_app/features/routers/routers_controller.dart';
import 'package:aranestech_isp_app/features/routers/routers_screen.dart';
import 'package:aranestech_isp_app/features/vouchers/voucher_generator_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeOpsApi extends IspApi {
  _FakeOpsApi() : super(baseUrl: 'https://test.local');

  final List<String> calls = [];
  List<SupportTicket> tickets = [
    const SupportTicket(
      id: 't1',
      customerUsername: 'juan',
      customerName: 'Juan Dela Cruz',
      subject: 'No connection',
      status: 'open',
    ),
  ];
  List<SavedRouter> routers = [
    const SavedRouter(
      id: 'r1',
      label: 'Main Site',
      host: '10.0.0.1',
      port: 8728,
      user: 'admin',
      password: 'secret',
    ),
  ];
  StaffPaySnapshot staffPaySnap = const StaffPaySnapshot(
    week: '2026-12-28',
    weekEnd: '2027-01-03',
    rows: [
      StaffPayRow(
        username: 'crew1',
        fullName: 'Pedro Staff',
        subtotal: 1500,
        vale: 200,
        takeHome: 1300,
      ),
    ],
  );
  List<StaffPayHistoryWeek> staffHistory = const [
    StaffPayHistoryWeek(
      week: '2026-12-21',
      weekEnd: '2026-12-27',
      gross: 8000,
      netBase: 6000,
      staff: [
        StaffPayHistoryStaff(
          username: 'crew1',
          fullName: 'Pedro Staff',
          takeHome: 1100,
          payout: 'paid',
        ),
      ],
    ),
  ];
  SalesAnalyticsSnapshot analyticsSnap = const SalesAnalyticsSnapshot(
    today: '2026-12-30',
    rows: [
      SalesAnalyticsRow(
        kind: 'bayad',
        at: '2026-12-30',
        by: 'admin',
        customer: 'Maria',
        username: 'maria',
        gross: 1000,
        payout: 0,
        cash: 1000,
        net: 1000,
        method: 'cash',
        routerLabel: 'Main Site',
      ),
      SalesAnalyticsRow(
        kind: 'bayad',
        at: '2026-12-25',
        by: 'admin',
        customer: 'Jose',
        username: 'jose',
        gross: 1500,
        payout: 0,
        cash: 0,
        net: 1500,
        method: 'gcash',
        routerLabel: 'Main Site',
      ),
      SalesAnalyticsRow(
        kind: 'harvest',
        at: '2026-11-01',
        by: 'crew1',
        customer: 'Vendo 1',
        username: 'v1',
        gross: 2000,
        payout: 400,
        cash: 1600,
        net: 1600,
        method: 'cash',
        routerLabel: 'Branch 2',
      ),
    ],
    people: [
      CashOnHandPerson(
        who: 'crew1',
        harvest: 1600,
        cashPay: 500,
        remitted: 1000,
        onHand: 1100,
      ),
    ],
  );

  @override
  Future<List<SupportTicket>> getTickets() async => List.of(tickets);

  @override
  Future<void> deleteTicket(String id) async {
    calls.add('deleteTicket:$id');
    tickets = tickets.where((t) => t.id != id).toList();
  }

  @override
  Future<CoinBoardSnapshot> getSalesCoinBoard() async =>
      const CoinBoardSnapshot();

  @override
  Future<List<HarvestVendo>> getHarvest() async => const [];

  @override
  Future<SalesAnalyticsSnapshot> getSalesAnalytics() async => analyticsSnap;

  @override
  Future<StaffPaySnapshot> getStaffPay({String? week}) async => staffPaySnap;

  @override
  Future<void> setStaffVale({
    required String staff,
    required double vale,
    String? week,
  }) async {
    calls.add('setVale:$staff:$vale:$week');
    staffPaySnap = StaffPaySnapshot(
      week: staffPaySnap.week,
      weekEnd: staffPaySnap.weekEnd,
      rows: [
        for (final r in staffPaySnap.rows)
          if (r.username == staff)
            StaffPayRow(
              username: r.username,
              fullName: r.fullName,
              subtotal: r.subtotal,
              vale: vale,
              takeHome: r.subtotal - vale,
              payoutStatus: r.payoutStatus,
              payoutMethod: r.payoutMethod,
            )
          else
            r,
      ],
    );
  }

  @override
  Future<void> setStaffPayout({
    required String staff,
    required String status,
    String method = 'gcash',
    String ref = '',
    String? week,
  }) async {
    calls.add('setPayout:$staff:$status:$method:$ref:$week');
    staffPaySnap = StaffPaySnapshot(
      week: staffPaySnap.week,
      weekEnd: staffPaySnap.weekEnd,
      rows: [
        for (final r in staffPaySnap.rows)
          if (r.username == staff)
            StaffPayRow(
              username: r.username,
              fullName: r.fullName,
              subtotal: r.subtotal,
              vale: r.vale,
              takeHome: r.takeHome,
              payoutStatus: status,
              payoutMethod: method,
            )
          else
            r,
      ],
    );
  }

  @override
  Future<List<StaffPayHistoryWeek>> getStaffPayHistory({int weeks = 12}) async {
    calls.add('getHistory:$weeks');
    return staffHistory;
  }

  @override
  Future<({List<SavedRouter> routers, String? lastId})> getSavedRouters() async =>
      (routers: List.of(routers), lastId: routers.isNotEmpty ? routers.first.id : null);

  @override
  Future<Map<String, bool>> getRouterReachability() async =>
      {for (final r in routers) r.id: true};

  @override
  Future<RouterStatus> getRouterStatus(String routerId) async =>
      const RouterStatus(identity: 'MT-Main', cpuLoad: 12, uptime: '5d');

  @override
  Future<RouterSummary> getRouterSummary(String routerId) async =>
      const RouterSummary(hotspotActive: 3, pppActive: 10);

  @override
  Future<void> saveRouter({
    required String label,
    required String host,
    required int port,
    required String user,
    required String password,
  }) async {
    calls.add('saveRouter:$label:$host:$port:$user');
    final id = '$host:$port:$user';
    routers = [
      ...routers.where((r) => r.id != id),
      SavedRouter(
        id: id,
        label: label,
        host: host,
        port: port,
        user: user,
        password: password,
      ),
    ];
  }

  @override
  Future<void> deleteSavedRouter(String id) async {
    calls.add('deleteRouter:$id');
    routers = routers.where((r) => r.id != id).toList();
  }

  @override
  Future<List<HotspotRatePreset>> getHotspotRatesConfig(String routerId) async =>
      const [
        HotspotRatePreset(amount: 5, minutes: 60, label: '1 Hr'),
        HotspotRatePreset(amount: 20, minutes: 1440, label: '1 Day'),
      ];

  @override
  Future<void> createHotspotVoucher({
    required String routerId,
    required String code,
    required int seconds,
  }) async {
    calls.add('createVoucher:$routerId:$code:$seconds');
  }
}

void main() {
  const adminUser = IspUser(
    id: 'a1',
    username: 'admin',
    fullName: 'Admin',
    role: 'admin',
  );

  test('SalesAnalyticsSnapshot parses JSON and filters by period & totals', () {
    final snap = SalesAnalyticsSnapshot.fromJson({
      'today': '2026-12-30',
      'scope': 'all',
      'rows': [
        {
          'kind': 'bayad',
          'at': '2026-12-30',
          'by': 'admin',
          'customer': 'Maria',
          'username': 'maria',
          'gross': '1000',
          'payout': '0',
          'cash': '1000',
          'net': '1000',
          'method': 'cash',
          'routerLabel': 'Main',
        },
        {
          'kind': 'harvest',
          'at': '2026-12-27',
          'by': 'crew1',
          'customer': 'Vendo A',
          'username': 'va',
          'gross': '500',
          'payout': '100',
          'cash': '400',
          'net': '400',
          'method': 'cash',
          'routerLabel': 'Main',
        },
        {
          'kind': 'bayad',
          'at': '2026-10-01',
          'by': 'admin',
          'customer': 'Old',
          'username': 'old',
          'gross': '900',
          'payout': '0',
          'cash': '0',
          'net': '900',
          'method': 'gcash',
          'routerLabel': 'Main',
        },
      ],
      'people': [
        {'who': 'crew1', 'harvest': 400, 'cashPay': 0, 'remitted': 100, 'onHand': 300},
      ],
    });

    final stateToday = SalesState(analytics: snap, reportPeriod: ReportPeriod.today);
    expect(stateToday.filteredAnalyticsRows().length, 1);
    expect(stateToday.analyticsTotals().cashPay, 1000);

    final stateWeek = SalesState(analytics: snap, reportPeriod: ReportPeriod.week);
    expect(stateWeek.filteredAnalyticsRows().length, 2);
    expect(stateWeek.analyticsTotals().gross, 1500);
    expect(stateWeek.analyticsTotals().net, 1400);
    expect(stateWeek.analyticsTotals().harvest, 500);

    final stateAll = SalesState(analytics: snap, reportPeriod: ReportPeriod.all);
    expect(stateAll.filteredAnalyticsRows().length, 3);
    expect(stateAll.analyticsTotals().gcashPay, 900);
    expect(snap.people.first.onHand, 300);
  });

  test('generateVoucherCode and buildVoucherThermalLines format cleanly', () {
    final code = generateVoucherCode(
      prefix: 'at-',
      randomLen: 6,
      rng: math.Random(42),
    );
    expect(code.startsWith('AT'), isTrue);
    expect(code.length, 8);
    expect(RegExp(r'^[A-Z0-9]+$').hasMatch(code), isTrue);
    expect(code.contains('0') || code.contains('O') || code.contains('1') || code.contains('I'), isFalse);

    final lines = buildVoucherThermalLines(
      shopName: 'AranesTech WiFi',
      routerLabel: 'Main Site',
      vouchers: [
        GeneratedHotspotVoucher(
          code: 'ATXYZ234',
          minutes: 60,
          amount: 5,
          routerLabel: 'Main Site',
          createdAt: DateTime(2026, 12, 30),
        ),
      ],
    );
    expect(lines.any((l) => l.text == 'ATXYZ234' && l.bold && l.doubleHeight), isTrue);
    expect(lines.any((l) => l.text == 'Time: 1 hr'), isTrue);
    expect(lines.any((l) => l.text == 'Price: PHP 5'), isTrue);
    expect(lines.every((l) => l.text.length <= 32), isTrue);
  });

  test('Controllers: Tickets delete, StaffPay vale/payout/history, Routers add/edit/delete', () async {
    final api = _FakeOpsApi();
    final container = ProviderContainer(
      overrides: [ispApiProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);

    // Tickets
    final tCtrl = container.read(ticketsControllerProvider.notifier);
    await tCtrl.loadTickets();
    expect(container.read(ticketsControllerProvider).tickets.length, 1);
    await tCtrl.deleteTicket('t1');
    expect(container.read(ticketsControllerProvider).tickets, isEmpty);
    expect(api.calls, contains('deleteTicket:t1'));

    // StaffPay
    final spCtrl = container.read(staffPayControllerProvider.notifier);
    await spCtrl.load();
    await spCtrl.setVale(staff: 'crew1', vale: 350);
    expect(container.read(staffPayControllerProvider).snapshot!.rows.first.vale, 350);
    await spCtrl.setPayout(staff: 'crew1', status: 'paid', method: 'gcash', ref: 'REF123');
    expect(container.read(staffPayControllerProvider).snapshot!.rows.first.isPaid, isTrue);
    await spCtrl.loadHistory(weeks: 8);
    expect(container.read(staffPayControllerProvider).history.length, 1);

    // Routers add, edit (with changed host removing old id), delete
    final rCtrl = container.read(routersControllerProvider.notifier);
    await rCtrl.loadRouters();
    await rCtrl.saveRouter(
      label: 'Branch 2',
      host: '10.0.0.2',
      port: 8728,
      user: 'admin',
      password: 'pw2',
    );
    expect(container.read(routersControllerProvider).routers.length, 2);
    await rCtrl.saveRouter(
      label: 'Branch 2 New',
      host: '10.0.0.9',
      port: 8728,
      user: 'admin',
      password: 'pw2',
      editingRouterId: '10.0.0.2:8728:admin',
    );
    expect(
      container.read(routersControllerProvider).routers.any((r) => r.id == '10.0.0.2:8728:admin'),
      isFalse,
    );
    expect(
      container.read(routersControllerProvider).routers.any((r) => r.label == 'Branch 2 New'),
      isTrue,
    );
    await rCtrl.deleteRouter('10.0.0.9:8728:admin');
    expect(container.read(routersControllerProvider).routers.length, 1);
  });

  testWidgets('SalesScreen Reports tab shows KPIs, Cash on Hand, and transactions', (tester) async {
    final api = _FakeOpsApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ispApiProvider.overrideWithValue(api)],
        child: const MaterialApp(home: SalesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();

    expect(find.text('GROSS'), findsOneWidget);
    expect(find.text('Cash on Hand'), findsOneWidget);
    expect(find.text('Maria'), findsOneWidget);
    expect(find.text('Jose'), findsOneWidget);
  });

  testWidgets('StaffPayScreen shows admin Vale/Mark Paid controls and History tab', (tester) async {
    final api = _FakeOpsApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ispApiProvider.overrideWithValue(api),
          currentUserProvider.overrideWithValue(adminUser),
        ],
        child: const MaterialApp(home: StaffPayScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Set Vale'), findsOneWidget);
    expect(find.text('Mark Paid'), findsOneWidget);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();

    expect(find.text('2026-12-21 – 2026-12-27'), findsOneWidget);
    expect(find.text('PAID'), findsOneWidget);
  });

  testWidgets('VoucherGeneratorScreen generates vouchers and exposes Copy All / Print 58mm', (tester) async {
    final api = _FakeOpsApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ispApiProvider.overrideWithValue(api)],
        child: const MaterialApp(home: VoucherGeneratorScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Custom code (opt.)'), 'TEST1234');
    await tester.pumpAndSettle();

    final genBtn = find.text('Generate 1 Voucher(s)');
    await tester.scrollUntilVisible(
      genBtn,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(genBtn);
    await tester.pumpAndSettle();

    expect(api.calls.any((c) => c == 'createVoucher:r1:TEST1234:3600'), isTrue);
    expect(find.text('Copy All'), findsOneWidget);
    expect(find.text('Print 58mm'), findsOneWidget);
    expect(find.text('TEST1234'), findsWidgets);
  });

  testWidgets('RoutersScreen shows admin Add/Edit/Delete controls and WiFi Vouchers button', (tester) async {
    final api = _FakeOpsApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ispApiProvider.overrideWithValue(api),
          currentUserProvider.overrideWithValue(adminUser),
        ],
        child: const MaterialApp(home: RoutersScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add Router'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.byTooltip('WiFi Vouchers'), findsOneWidget);
  });
}
