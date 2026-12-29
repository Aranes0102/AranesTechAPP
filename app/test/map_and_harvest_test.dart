import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/isp_user.dart';
import 'package:aranestech_isp_app/core/models/map_models.dart';
import 'package:aranestech_isp_app/core/storage/offline_cache.dart';
import 'package:aranestech_isp_app/features/auth/auth_controller.dart';
import 'package:aranestech_isp_app/features/map/map_controller.dart';
import 'package:aranestech_isp_app/features/map/map_state.dart';
import 'package:aranestech_isp_app/features/map/widgets/log_harvest_sheet.dart';
import 'package:aranestech_isp_app/features/map/widgets/task_detail_sheet.dart';
import 'package:aranestech_isp_app/features/map/widgets/task_list_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeMapApi extends IspApi {
  _FakeMapApi({this.shouldFail = false}) : super(baseUrl: 'https://test.local');

  final bool shouldFail;

  @override
  Future<List<HarvestVendo>> getHarvest() async {
    if (shouldFail) throw const IspApiException('No internet');
    return const [
      HarvestVendo(
        username: 'v1',
        fullName: 'Vendo One',
        vendoName: 'Marmol Vendo',
        routerLabel: 'Main',
        percentage: '70',
        lockCode: '4455',
        mapCoord: '13.396,123.461',
      ),
    ];
  }

  @override
  Future<List<ScheduleTask>> getSchedule() async {
    if (shouldFail) throw const IspApiException('No internet');
    return const [
      ScheduleTask(
        kind: 'trabaho',
        date: '2026-12-27',
        overdue: true,
        username: 'crew1',
        fullName: 'Crew One',
        jobId: 'j1',
        jobKind: 'repair',
        jobUnit: 'Marmol Vendo',
      ),
    ];
  }

  @override
  Future<NetMapData> getNetmapData() async {
    if (shouldFail) throw const IspApiException('No internet');
    return const NetMapData(
      nodes: [
        NetMapNode(id: 'n1', name: 'Marmol', type: 'sub', lat: 13.396, lng: 123.461),
      ],
      links: {'n:n1': 'c:v1'},
      roles: {'c:v1': 'main'},
    );
  }

  @override
  Future<({List<NetMapOfflineDevice> offline, List<NetMapOfflineDevice> pending})>
      getOfflineVendos() async => (
            offline: const <NetMapOfflineDevice>[],
            pending: const <NetMapOfflineDevice>[],
          );

  @override
  Future<List<NetMapNode>> getNetmap() async => (await getNetmapData()).nodes;

  @override
  Future<List<StaffGpsPing>> getLiveGps() async => const [
        StaffGpsPing(
          username: 'crew1',
          fullName: 'Crew One',
          role: 'staff',
          lat: 13.40,
          lng: 123.46,
          targetLabel: 'Marmol Vendo',
        ),
      ];
}

void main() {
  const staffNoHarvest = IspUser(
    id: 's1',
    username: 'crew1',
    fullName: 'Crew One',
    role: 'staff',
    owner: 'admin',
    privileges: ['taskmap', 'schedule'],
  );
  const staffWithHarvest = IspUser(
    id: 's2',
    username: 'crew2',
    fullName: 'Crew Two',
    role: 'staff',
    owner: 'admin',
    privileges: ['taskmap', 'harvest'],
  );
  const sampleVendo = HarvestVendo(
    username: 'v1',
    fullName: 'Vendo One',
    vendoName: 'Marmol Vendo',
    vendoMode: 'percentage',
    percentage: '70',
    lockCode: '4455',
    mapCoord: '13.396,123.461',
  );
  const fixedVendo = HarvestVendo(
    username: 'v2',
    fullName: 'Fixed Vendo',
    vendoMode: 'fixed',
    mapCoord: '13.40,123.47',
  );

  test('MapController loads vendos, schedule tasks, netmap, and falls back to offline cache',
      () async {
    final cache = OfflineCache(store: InMemoryCacheStore());
    final online = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(staffNoHarvest),
        ispApiProvider.overrideWithValue(_FakeMapApi()),
        offlineCacheProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(online.dispose);

    await online.read(mapControllerProvider.notifier).loadAll();
    final st = online.read(mapControllerProvider);
    expect(st.offlineMode, isFalse);
    expect(st.vendos, hasLength(1));
    expect(st.tasks, hasLength(1));
    expect(st.netmapNodes, hasLength(1));

    // Offline fallback reads cached snapshot cleanly.
    final offline = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(staffNoHarvest),
        ispApiProvider.overrideWithValue(_FakeMapApi(shouldFail: true)),
        offlineCacheProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(offline.dispose);

    await offline.read(mapControllerProvider.notifier).loadAll();
    final offSt = offline.read(mapControllerProvider);
    expect(offSt.offlineMode, isTrue);
    expect(offSt.vendos.single.lockCode, '4455');
    expect(offSt.tasks.single.jobId, 'j1');
  });

  testWidgets('TaskDetailSheet enforces 2A split permissions and fixed-monthly guard',
      (tester) async {
    final target = MapTarget(
      kind: MapTargetKind.harvest,
      id: sampleVendo.username,
      title: sampleVendo.displayName,
      coord: sampleVendo.coord,
      vendo: sampleVendo,
    );

    // Staff without harvest sees Use My GPS, NOT Log Harvest.
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TaskDetailSheet(
          target: target,
          user: staffNoHarvest,
          isOffline: false,
          onNavigate: () {},
          onPinCurrentGps: () {},
          onPickOnMap: () {},
          onLogHarvest: () {},
        ),
      ),
    ));
    expect(find.text('Use My GPS'), findsOneWidget);
    expect(find.text('Log Harvest'), findsNothing);

    // Staff with harvest sees Log Harvest.
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TaskDetailSheet(
          target: target,
          user: staffWithHarvest,
          isOffline: false,
          onNavigate: () {},
          onPinCurrentGps: () {},
          onPickOnMap: () {},
          onLogHarvest: () {},
        ),
      ),
    ));
    expect(find.text('Log Harvest'), findsOneWidget);

    // Fixed monthly vendo hides Log Harvest and shows explanation badge.
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TaskDetailSheet(
          target: MapTarget(
            kind: MapTargetKind.harvest,
            id: fixedVendo.username,
            title: fixedVendo.displayName,
            coord: fixedVendo.coord,
            vendo: fixedVendo,
          ),
          user: staffWithHarvest,
          isOffline: false,
          onNavigate: () {},
          onPinCurrentGps: () {},
          onPickOnMap: () {},
          onLogHarvest: () {},
        ),
      ),
    ));
    expect(find.text('Log Harvest'), findsNothing);
    expect(find.textContaining('Fixed monthly ang vendo na ito'), findsOneWidget);
  });

  testWidgets('LogHarvestSheet reuses ONE reqId on retry', (tester) async {
    final reqIds = <String>[];
    var attempt = 0;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => Center(
            child: ElevatedButton(
              onPressed: () => showModalBottomSheet<void>(
                context: ctx,
                isScrollControlled: true,
                builder: (_) => LogHarvestSheet(
                  vendo: sampleVendo,
                  isOffline: false,
                  onSubmit: ({
                    required username,
                    required coins,
                    required charged,
                    required internet,
                    required at,
                    required reqId,
                    notes = '',
                  }) async {
                    reqIds.add(reqId);
                    attempt++;
                    if (attempt == 1) {
                      throw const IspApiException('Hindi maabot ang vendo ngayon');
                    }
                    return const HarvestSubmitResult(duplicate: false);
                  },
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), '1500');
    await tester.tap(find.text('Submit Harvest'));
    await tester.pumpAndSettle();
    expect(find.text('Hindi maabot ang vendo ngayon'), findsOneWidget);

    await tester.tap(find.text('Submit Harvest'));
    await tester.pumpAndSettle();
    expect(reqIds, hasLength(2));
    expect(reqIds[0], isNotEmpty);
    expect(reqIds[0], equals(reqIds[1]));
  });

  testWidgets('LogHarvestSheet disables Submit offline', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LogHarvestSheet(
          vendo: sampleVendo,
          isOffline: true,
          onSubmit: ({
            required username,
            required coins,
            required charged,
            required internet,
            required at,
            required reqId,
            notes = '',
          }) async =>
              const HarvestSubmitResult(duplicate: false),
        ),
      ),
    ));
    expect(find.textContaining('Offline mode:'), findsOneWidget);
    final btn = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Submit Harvest'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(btn.onPressed, isNull);
  });

  testWidgets('TaskListSheet renders Harvest, Trabaho, Billing, Unbind, and No GPS chips',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TaskListSheet(
          targets: [
            MapTarget(
              kind: MapTargetKind.harvest,
              id: 'v1',
              title: 'Marmol Vendo',
              coord: sampleVendo.coord,
              vendo: sampleVendo,
            ),
            const MapTarget(
              kind: MapTargetKind.trabaho,
              id: 'j1',
              title: 'Repair · Marmol',
            ),
          ],
          activeFilter: MapFilter.all,
          onFilterChanged: (_) {},
          onSelectTarget: (_) {},
          onNavigateTarget: (_) {},
          onPinTargetGps: (_) {},
          canPinGps: true,
        ),
      ),
    ));

    expect(find.text('Harvest'), findsWidgets);
    expect(find.text('Trabaho'), findsOneWidget);
    expect(find.text('Billing'), findsOneWidget);
    expect(find.text('Unbind'), findsOneWidget);
    expect(find.text('No GPS (1)'), findsOneWidget);
    expect(find.text('Pin GPS'), findsOneWidget);
  });

  test('buildNetMapTopology traces connections, fault origin, downstream, warnings, and cycles',
      () {
    const albeza = HarvestVendo(
      username: 'albeza',
      fullName: 'Albeza',
      vendoName: 'Albeza Main',
      linkRef: 'jf_albeza',
      mapCoord: '13.648,123.480',
    );
    const colanza = NetMapNode(
      id: 'col',
      name: 'Colanza Switch',
      type: 'vendo',
      vendoDeviceId: 'jf_col',
      lat: 13.649,
      lng: 123.481,
    );
    const marian = NetMapNode(
      id: 'mar',
      name: 'Marian Switch',
      type: 'vendo',
      vendoDeviceId: 'jf_mar',
      lat: 13.650,
      lng: 123.482,
    );
    const pendingVendo = NetMapNode(
      id: 'pend',
      name: 'Pending Vendo',
      type: 'vendo',
      vendoDeviceId: 'jf_pend',
      lat: 13.651,
      lng: 123.483,
    );

    final report = buildNetMapTopology(
      nodes: const [colanza, marian, pendingVendo],
      links: const {
        'n:col': 'c:albeza',
        'n:mar': 'n:col',
        'n:pend': 'c:albeza',
      },
      roles: const {'c:albeza': 'main'},
      vendos: const [albeza],
      tasks: const [],
      offlineDevices: const [
        NetMapOfflineDevice(id: 'jf_albeza', minutes: 90),
        NetMapOfflineDevice(id: 'jf_col', minutes: 88),
        NetMapOfflineDevice(id: 'jf_mar', minutes: 85),
      ],
      pendingDevices: const [
        NetMapOfflineDevice(id: 'jf_pend', minutes: 12, isPending: true),
      ],
    );

    expect(report.connections, hasLength(3));
    expect(report.connections.every((c) => c.broken), isTrue);
    expect(report.origins.map((o) => o.key).toList(), ['c:albeza']);
    expect(report.downstream, hasLength(2));
    expect(report.downstream.every((d) => d.origin.key == 'c:albeza'), isTrue);
    expect(report.warnings.map((w) => w.key).toList(), ['n:pend']);

    // Cycle safety check
    final cyclic = buildNetMapTopology(
      nodes: const [colanza, marian],
      links: const {'n:col': 'n:mar', 'n:mar': 'n:col'},
      roles: const {},
      vendos: const [],
      tasks: const [],
      offlineDevices: const [
        NetMapOfflineDevice(id: 'jf_col', minutes: 50),
        NetMapOfflineDevice(id: 'jf_mar', minutes: 40),
      ],
    );
    expect(cyclic.rootOfflineAncestor('n:col'), isNotNull);
  });

  testWidgets('TaskDetailSheet shows NetMap parent and fault-origin status',
      (tester) async {
    final target = MapTarget(
      kind: MapTargetKind.harvest,
      id: sampleVendo.username,
      title: sampleVendo.displayName,
      coord: sampleVendo.coord,
      vendo: sampleVendo,
    );
    final parentPin = NetMapPin(
      key: 'c:albeza',
      name: 'Albeza Main',
      kind: 'piso',
      role: 'main',
      point: sampleVendo.coord!.toLatLng(),
      offline: true,
      offlineMinutes: 95,
    );
    final selfPin = NetMapPin(
      key: 'c:v1',
      name: 'Marmol Vendo',
      kind: 'piso',
      point: sampleVendo.coord!.toLatLng(),
      offline: true,
      offlineMinutes: 90,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskDetailSheet(
            target: target,
            user: staffNoHarvest,
            isOffline: false,
            netmapPin: selfPin,
            netmapParent: parentPin,
            faultOrigin: parentPin,
            isFaultOrigin: false,
            onNavigate: () {},
            onPinCurrentGps: () {},
            onPickOnMap: () {},
          ),
        ),
      ),
    );

    expect(find.text('NetMap Connection'), findsOneWidget);
    expect(find.text('Nakakabit sa'), findsOneWidget);
    expect(find.text('Albeza Main (OFFLINE)'), findsOneWidget);
    expect(
      find.text('Offline — apektado sa ilalim ng Albeza Main'),
      findsOneWidget,
    );
  });

  test('HarvestRecord parses variance and DiagnoseResult overrides topology status',
      () {
    final rec = HarvestRecord.fromJson({
      'at': '2026-12-26',
      'gross': '1500',
      'systemCoins': '1534',
      'coinDiff': '-34',
      'by': 'ronel',
    });
    expect(rec.hasSystemCoins, isTrue);
    expect(rec.isShort, isTrue);
    expect(rec.isOver, isFalse);
    expect(rec.effectiveDiff, -34);

    final diag = DiagnoseResult.fromJson({
      'routerId': 'r1',
      'vendoDeviceId': 'jf_1',
      'severity': 'ok',
      'newStatus': 'online',
      'statusChanged': true,
      'verdict': 'OK ang Router, Internet, at Vendo.',
    });

    final topology = buildNetMapTopology(
      nodes: const [],
      links: const {},
      roles: const {},
      vendos: const [
        HarvestVendo(
          username: 'v1',
          fullName: 'Vendo One',
          linkRef: 'jf_1',
          mapCoord: '13.64,123.48',
        ),
      ],
      tasks: const [],
      offlineDevices: const [
        NetMapOfflineDevice(id: 'jf_1', minutes: 90),
      ],
      diagnosedByDeviceId: {'jf_1': diag},
    );
    expect(topology.origins, isEmpty);
    expect(topology.pins['c:v1']!.offline, isFalse);
  });

  testWidgets('TaskDetailSheet displays variance and highlighted Diagnose Now button',
      (tester) async {
    const v = HarvestVendo(
      username: 'salva',
      fullName: 'Salva Vendo',
      vendoName: 'Salva Vendo',
      routerId: 'r1',
      linkRef: 'jf_salva',
      mapCoord: '13.65,123.48',
      harvests: [
        HarvestRecord(
          at: '2026-12-26',
          gross: 1500,
          systemCoins: 1534,
          coinDiff: -34,
          by: 'ronel',
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskDetailSheet(
            target: MapTarget(
              kind: MapTargetKind.harvest,
              id: v.username,
              title: v.displayName,
              coord: v.coord,
              vendo: v,
            ),
            user: staffNoHarvest,
            isOffline: false,
            todaySales: 450,
            highlightDiagnose: true,
            onDiagnose: () {},
            onNavigate: () {},
            onPinCurrentGps: () {},
            onPickOnMap: () {},
          ),
        ),
      ),
    );

    expect(find.text('Diagnose Now'), findsOneWidget);
    expect(find.text('₱450'), findsOneWidget);
    expect(find.textContaining('-₱34 (Short)'), findsOneWidget);
    expect(find.textContaining('System: ₱1534'), findsOneWidget);
  });

  test('groupTargetsByScheduleDate sorts Past Due, Today, This Week, Upcoming',
      () {
    const fixedOldLast = HarvestVendo(
      username: 'fx1',
      fullName: 'Fixed Monthly',
      vendoMode: 'fixed',
      nextHarvest: '',
      lastHarvestAt: '2026-10-01',
    );
    final grouped = groupTargetsByScheduleDate(
      [
        const MapTarget(
          kind: MapTargetKind.trabaho,
          id: 'p2',
          title: 'Repair B',
          dateLabel: '2026-12-27',
        ),
        const MapTarget(
          kind: MapTargetKind.billing,
          id: 'p1',
          title: 'Billing A',
          dateLabel: '2026-12-25',
        ),
        const MapTarget(
          kind: MapTargetKind.trabaho,
          id: 'td',
          title: 'Today Job',
          dateLabel: '2026-12-29',
        ),
        const MapTarget(
          kind: MapTargetKind.billing,
          id: 'wk',
          title: 'Week Billing',
          dateLabel: '2027-01-02',
        ),
        const MapTarget(
          kind: MapTargetKind.billing,
          id: 'up',
          title: 'Later Billing',
          dateLabel: '2027-01-15',
        ),
        const MapTarget(
          kind: MapTargetKind.harvest,
          id: 'fx1',
          title: 'Fixed Monthly',
          dateLabel: '2026-10-01',
          vendo: fixedOldLast,
        ),
      ],
      todayYmd: '2026-12-29',
    );

    expect(
      grouped[ScheduleDateBucket.pastDue]!.map((t) => t.id).toList(),
      ['p1', 'p2'],
    );
    expect(
      grouped[ScheduleDateBucket.today]!.map((t) => t.id).toList(),
      ['td'],
    );
    expect(
      grouped[ScheduleDateBucket.thisWeek]!.map((t) => t.id).toList(),
      ['wk'],
    );
    expect(
      grouped[ScheduleDateBucket.upcoming]!.map((t) => t.id).toSet(),
      {'up', 'fx1'},
    );
  });

  testWidgets('TaskListSheet renders Past Due, Today, This Week headers in order',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskListSheet(
            todayYmd: '2026-12-29',
            targets: const [
              MapTarget(
                kind: MapTargetKind.trabaho,
                id: 'wk',
                title: 'Week Job',
                dateLabel: '2027-01-02',
              ),
              MapTarget(
                kind: MapTargetKind.billing,
                id: 'pd',
                title: 'Old Billing',
                dateLabel: '2026-12-26',
              ),
              MapTarget(
                kind: MapTargetKind.trabaho,
                id: 'td',
                title: 'Today Job',
                dateLabel: '2026-12-29',
              ),
            ],
            activeFilter: MapFilter.all,
            onFilterChanged: (_) {},
            onSelectTarget: (_) {},
            onNavigateTarget: (_) {},
            onPinTargetGps: (_) {},
            canPinGps: true,
          ),
        ),
      ),
    );

    final pastDueY = tester.getTopLeft(find.text('Past Due (1)')).dy;
    final todayY = tester.getTopLeft(find.text('Today (1)')).dy;
    final weekY = tester.getTopLeft(find.text('This Week (1)')).dy;
    expect(pastDueY, lessThan(todayY));
    expect(todayY, lessThan(weekY));
    expect(find.text('3d overdue'), findsOneWidget);
  });
}
