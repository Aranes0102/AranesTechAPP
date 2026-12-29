import 'dart:typed_data';
import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/isp_user.dart';
import 'package:aranestech_isp_app/core/models/map_models.dart';
import 'package:aranestech_isp_app/core/models/ops_models.dart';
import 'package:aranestech_isp_app/features/map/map_state.dart';
import 'package:aranestech_isp_app/features/map/widgets/task_detail_sheet.dart';
import 'package:aranestech_isp_app/features/ops/payments_screen.dart';
import 'package:aranestech_isp_app/features/ops/sales_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakePhase4Api extends IspApi {
  _FakePhase4Api() : super(baseUrl: 'https://test.local');

  String? lastApprovedId;
  String? lastRejectedId;
  String? lastRejectedNote;

  @override
  Future<List<CustomerPaymentRequest>> getCustomerPayments() async => const [
        CustomerPaymentRequest(
          id: 'pay1',
          customerUsername: 'juan1',
          customerName: 'Juan Dela Cruz',
          amount: 999,
          method: 'gcash',
          last4: '4321',
          screenshotFile: 'pay1.png',
          status: 'pending',
          at: '2026-12-27T01:00:00Z',
        ),
        CustomerPaymentRequest(
          id: 'pay2',
          customerUsername: 'maria1',
          customerName: 'Maria Santos',
          amount: 1200,
          method: 'maya',
          last4: '9988',
          status: 'approved',
        ),
      ];

  @override
  Future<Uint8List> fetchPaymentScreenshotBytes(String paymentId) async =>
      Uint8List(0);

  @override
  Future<void> approveCustomerPayment(String paymentId) async {
    lastApprovedId = paymentId;
  }

  @override
  Future<void> rejectCustomerPayment({
    required String paymentId,
    String note = '',
  }) async {
    lastRejectedId = paymentId;
    lastRejectedNote = note;
  }

  @override
  Future<List<HarvestVendo>> getHarvest() async => const [
        HarvestVendo(
          username: 'salva',
          fullName: 'Salva Vendo',
          vendoName: 'Salva Vendo',
          routerLabel: 'Router 3',
          harvests: [
            HarvestRecord(
              at: '2026-12-26',
              gross: 1500,
              systemCoins: 1534,
              coinDiff: -34,
              by: 'ronel',
            ),
            HarvestRecord(
              at: '2026-11-29',
              gross: 1195,
              systemCoins: 1180,
              coinDiff: 15,
              by: 'ronel',
            ),
          ],
        ),
      ];

  @override
  Future<CoinBoardSnapshot> getSalesCoinBoard() async => const CoinBoardSnapshot(
        rows: [
          CoinBoardRow(
            vendoName: 'Vendo Marmol',
            routerId: 'r1',
            routerLabel: 'Main',
            today: CoinBucket(count: 10, amount: 500),
            week: CoinBucket(count: 70, amount: 3000),
            month: CoinBucket(count: 250, amount: 11000),
          ),
          CoinBoardRow(
            vendoName: 'Vendo Centro',
            routerId: 'r1',
            routerLabel: 'Main',
            today: CoinBucket(count: 15, amount: 800),
            week: CoinBucket(count: 50, amount: 2200),
            month: CoinBucket(count: 190, amount: 9000),
          ),
        ],
        todayTotal: CoinBucket(count: 25, amount: 1300),
        weekTotal: CoinBucket(count: 120, amount: 5200),
        monthTotal: CoinBucket(count: 440, amount: 20000),
      );
}

void main() {
  test('Phase 4 models and permission helpers parse cleanly', () {
    const staffPay = IspUser(
      id: 's1',
      username: 's1',
      fullName: 'Staff One',
      role: 'staff',
      privileges: ['payments', 'coinslot'],
    );
    expect(staffPay.canViewPayments, isTrue);
    expect(staffPay.canRecordPayment, isTrue);
    expect(staffPay.canViewSales, isTrue);

    const staffField = IspUser(
      id: 's2',
      username: 's2',
      fullName: 'Staff Two',
      role: 'staff',
      privileges: ['taskmap'],
    );
    expect(staffField.canViewPayments, isFalse);
    expect(staffField.canViewSales, isTrue);

    const staffSupportOnly = IspUser(
      id: 's3',
      username: 's3',
      fullName: 'Staff Three',
      role: 'staff',
      privileges: ['support'],
    );
    expect(staffSupportOnly.canViewSales, isFalse);

    final req = CustomerPaymentRequest.fromJson({
      'id': 'p1',
      'customerUsername': 'juan1',
      'customerName': 'Juan',
      'amount': '999',
      'method': 'GCash',
      'last4': '1234',
      'screenshotFile': 'p1.jpg',
      'status': 'pending',
    });
    expect(req.isPending, isTrue);
    expect(req.hasScreenshot, isTrue);
    expect(req.method, 'gcash');
    expect(req.amount, 999);

    // Sums fallback totals when totals map omitted.
    final board = CoinBoardSnapshot.fromJson({
      'rows': [
        {
          'vendoName': 'A',
          'routerId': 'r1',
          'routerLabel': 'Main',
          'today': {'n': 2, 'amount': 100},
          'week': {'n': 5, 'amount': 250},
          'month': {'n': 20, 'amount': 1000},
        },
      ],
    });
    expect(board.todayTotal.amount, 100);
    expect(board.monthTotal.count, 20);
  });

  testWidgets('TaskDetailSheet shows Record Payment (Cash) for billing and fixed vendo only',
      (tester) async {
    const admin = IspUser(
      id: 'a1',
      username: 'admin',
      fullName: 'Admin',
      role: 'admin',
    );
    const billingTarget = MapTarget(
      kind: MapTargetKind.billing,
      id: 'pppoe1',
      title: 'Juan Home',
      task: ScheduleTask(
        kind: 'billing',
        date: '2026-12-27',
        overdue: true,
        username: 'pppoe1',
        fullName: 'Juan Home',
        amount: '999',
        dueTotal: 999,
      ),
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TaskDetailSheet(
          target: billingTarget,
          user: admin,
          isOffline: false,
          onNavigate: () {},
          onPinCurrentGps: () {},
          onPickOnMap: () {},
          onRecordPayment: () {},
        ),
      ),
    ));
    expect(find.text('Record Payment (Cash)'), findsOneWidget);

    const pctVendo = MapTarget(
      kind: MapTargetKind.harvest,
      id: 'v1',
      title: 'Pct Vendo',
      vendo: HarvestVendo(username: 'v1', fullName: 'Pct Vendo', vendoMode: 'percentage'),
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TaskDetailSheet(
          target: pctVendo,
          user: admin,
          isOffline: false,
          onNavigate: () {},
          onPinCurrentGps: () {},
          onPickOnMap: () {},
          onRecordPayment: () {},
          onLogHarvest: () {},
        ),
      ),
    ));
    expect(find.text('Record Payment (Cash)'), findsNothing);
    expect(find.text('Log Harvest'), findsOneWidget);
  });

  testWidgets('PaymentsScreen filters pending items and confirms Approve and Reject',
      (tester) async {
    final api = _FakePhase4Api();
    await tester.pumpWidget(ProviderScope(
      overrides: [ispApiProvider.overrideWithValue(api)],
      child: const MaterialApp(home: PaymentsScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Juan Dela Cruz'), findsOneWidget);
    expect(find.text('Maria Santos'), findsNothing); // filtered to Pending

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(FilledButton, 'Approve'),
    ));
    await tester.pumpAndSettle();
    expect(api.lastApprovedId, 'pay1');

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
      'Wrong ref',
    );
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(FilledButton, 'Reject'),
    ));
    await tester.pumpAndSettle();
    expect(api.lastRejectedId, 'pay1');
    expect(api.lastRejectedNote, 'Wrong ref');
  });

  testWidgets('SalesScreen switches Today / 7 Days / 30 Days and updates totals',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [ispApiProvider.overrideWithValue(_FakePhase4Api())],
      child: const MaterialApp(home: SalesScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('₱1300'), findsOneWidget);
    expect(find.text('25 drops'), findsOneWidget);

    await tester.tap(find.text('7 Days'));
    await tester.pumpAndSettle();
    expect(find.text('₱5200'), findsOneWidget);

    await tester.tap(find.text('30 Days'));
    await tester.pumpAndSettle();
    expect(find.text('₱20000'), findsOneWidget);

    await tester.tap(find.text('Variance'));
    await tester.pumpAndSettle();
    expect(find.text('TOTAL SHORT'), findsOneWidget);
    expect(find.text('TOTAL OVER'), findsOneWidget);
    expect(find.text('-₱34'), findsWidgets);
    expect(find.text('+₱15'), findsWidgets);

    await tester.tap(find.text('Short Only'));
    await tester.pumpAndSettle();
    expect(find.textContaining('System: ₱1534 · Actual: ₱1500'), findsOneWidget);
    expect(find.textContaining('System: ₱1180 · Actual: ₱1195'), findsNothing);
  });
}
