import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/isp_user.dart';
import 'package:aranestech_isp_app/core/models/map_models.dart';
import 'package:aranestech_isp_app/core/models/ops_models.dart';
import 'package:aranestech_isp_app/features/auth/auth_controller.dart';
import 'package:aranestech_isp_app/features/map/map_state.dart';
import 'package:aranestech_isp_app/features/map/widgets/task_detail_sheet.dart';
import 'package:aranestech_isp_app/features/ops/staff_pay_screen.dart';
import 'package:aranestech_isp_app/features/ops/tickets_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeOpsApi extends IspApi {
  _FakeOpsApi() : super(baseUrl: 'https://test.local');

  String? lastReplyText;
  String? lastTicketStatus;
  String? lastMarkedJobDone;
  String? lastApprovedJob;

  List<SupportTicket> _tickets = [
    const SupportTicket(
      id: 'tk_1',
      customerUsername: 'juan1',
      customerName: 'Juan Dela Cruz',
      customerType: 'pppoe',
      subject: 'No Internet Connection',
      status: 'open',
      messages: [
        TicketMessage(
          from: 'customer',
          by: 'juan1',
          text: 'LOS blinking red po.',
          at: '2026-12-27T01:00:00Z',
        ),
      ],
    ),
    const SupportTicket(
      id: 'tk_2',
      customerUsername: 'maria1',
      customerName: 'Maria Santos',
      subject: 'Done billing',
      status: 'closed',
      messages: [],
    ),
  ];

  @override
  Future<List<SupportTicket>> getTickets() async => _tickets;

  @override
  Future<void> replyTicket({required String id, required String message}) async {
    lastReplyText = message;
    _tickets = _tickets.map((t) {
      if (t.id != id) return t;
      return SupportTicket(
        id: t.id,
        customerUsername: t.customerUsername,
        customerName: t.customerName,
        subject: t.subject,
        status: t.status,
        messages: [
          ...t.messages,
          TicketMessage(from: 'admin', by: 'admin', text: message, at: 'now'),
        ],
      );
    }).toList();
  }

  @override
  Future<void> updateTicketStatus({
    required String id,
    required String status,
  }) async {
    lastTicketStatus = status;
    _tickets = _tickets
        .map((t) => t.id == id
            ? SupportTicket(
                id: t.id,
                customerUsername: t.customerUsername,
                customerName: t.customerName,
                subject: t.subject,
                status: status,
                messages: t.messages,
              )
            : t)
        .toList();
  }

  @override
  Future<StaffPaySnapshot> getStaffPay({String? week}) async => StaffPaySnapshot(
        week: week ?? '2026-12-21',
        weekEnd: '2026-12-27',
        thisWeek: '2026-12-21',
        rows: const [
          StaffPayRow(
            username: 'crew1',
            fullName: 'Crew One',
            installCount: 1,
            harvestCount: 3,
            repairCount: 1,
            installAmount: 500,
            harvestAmount: 300,
            repairAmount: 300,
            commissionAmount: 250,
            subtotal: 1350,
            vale: 200,
            takeHome: 1150,
            log: [
              StaffPayJob(
                id: 'j1',
                at: '2026-12-27',
                unit: 'Vendo Marmol',
                kind: 'repair',
                status: 'naka-schedule',
                done: false,
                approved: false,
                manual: true,
              ),
              StaffPayJob(
                id: 'j2',
                at: '2026-12-26',
                unit: 'Juan Home',
                kind: 'install',
                status: 'tapos',
                done: true,
                approved: false,
                manual: true,
              ),
            ],
          ),
        ],
      );

  @override
  Future<void> markJobDone({required String jobId, required bool done}) async {
    lastMarkedJobDone = jobId;
  }

  @override
  Future<void> approveJob({required String jobId, required bool approved}) async {
    lastApprovedJob = jobId;
  }
}

void main() {
  test('Phase 3 models and permission helpers parse cleanly', () {
    expect(shiftWeekYmd('2026-12-21', 1), '2026-12-28');
    expect(shiftWeekYmd('2026-12-21', -1), '2026-12-14');

    const staffOps = IspUser(
      id: 's1',
      username: 'crew1',
      fullName: 'Crew One',
      role: 'staff',
      privileges: ['support', 'staffPay'],
    );
    expect(staffOps.canViewTickets, isTrue);
    expect(staffOps.canViewStaffPay, isTrue);

    const staffNoOps = IspUser(
      id: 's2',
      username: 'crew2',
      fullName: 'Crew Two',
      role: 'staff',
      privileges: ['taskmap'],
    );
    expect(staffNoOps.canViewTickets, isFalse);
    expect(staffNoOps.canViewStaffPay, isFalse);

    final snap = StaffPaySnapshot.fromJson({
      'week': '2026-12-21',
      'weekEnd': '2026-12-27',
      'rows': [
        {
          'username': 'crew1',
          'fullName': 'Crew One',
          'takeHome': 1500,
          'counts': {'install': 2, 'harvest': 1},
          'payout': {'status': 'paid', 'method': 'gcash'},
          'log': [
            {'id': 'j1', 'kind': 'install', 'done': true, 'approved': true, 'fee': 500},
          ],
        },
      ],
    });
    expect(snap.rows.single.isPaid, isTrue);
    expect(snap.rows.single.installCount, 2);
    expect(snap.rows.single.log.single.fee, 500);
  });

  testWidgets('TaskDetailSheet shows Mark as Tapos for trabaho job', (tester) async {
    var tapped = false;
    const jobTarget = MapTarget(
      kind: MapTargetKind.trabaho,
      id: 'j1',
      title: 'Repair · Vendo Marmol',
      task: ScheduleTask(
        kind: 'trabaho',
        date: '2026-12-27',
        overdue: false,
        username: 'crew1',
        fullName: 'Crew One',
        jobId: 'j1',
        jobKind: 'repair',
        jobUnit: 'Vendo Marmol',
      ),
    );
    const staff = IspUser(
      id: 's1',
      username: 'crew1',
      fullName: 'Crew One',
      role: 'staff',
      privileges: ['taskmap', 'schedule'],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () => showModalBottomSheet<void>(
              context: ctx,
              builder: (_) => TaskDetailSheet(
                target: jobTarget,
                user: staff,
                isOffline: false,
                onNavigate: () {},
                onPinCurrentGps: () {},
                onPickOnMap: () {},
                onMarkJobDone: () => tapped = true,
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Mark as Tapos'), findsOneWidget);
    await tester.tap(find.text('Mark as Tapos'));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
  });

  testWidgets('TicketsScreen filters, replies in thread, and confirms closing ticket',
      (tester) async {
    final api = _FakeOpsApi();
    await tester.pumpWidget(ProviderScope(
      overrides: [ispApiProvider.overrideWithValue(api)],
      child: const MaterialApp(home: TicketsScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('No Internet Connection'), findsOneWidget);
    await tester.tap(find.text('Open (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Done billing'), findsNothing);

    await tester.tap(find.text('No Internet Connection'));
    await tester.pumpAndSettle();
    expect(find.text('LOS blinking red po.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Papunta na po ang tech.');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(api.lastReplyText, 'Papunta na po ang tech.');

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Close Ticket'));
    await tester.pumpAndSettle();
    expect(api.lastTicketStatus, 'closed');
  });

  testWidgets('StaffPayScreen confirms Mark Tapos and Admin Approve actions',
      (tester) async {
    final api = _FakeOpsApi();
    const admin = IspUser(
      id: 'a1',
      username: 'admin',
      fullName: 'Admin',
      role: 'admin',
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ispApiProvider.overrideWithValue(api),
        currentUserProvider.overrideWithValue(admin),
      ],
      child: const MaterialApp(home: StaffPayScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('₱1150'), findsOneWidget);
    expect(find.text('Mark Tapos'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);

    await tester.ensureVisible(find.text('Mark Tapos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark Tapos'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Mark Tapos'));
    await tester.pumpAndSettle();
    expect(api.lastMarkedJobDone, 'j1');

    await tester.ensureVisible(find.text('Approve'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Approve'),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.lastApprovedJob, 'j2');
  });
}
