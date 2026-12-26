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
  Future<List<NetMapNode>> getNetmap() async {
    if (shouldFail) throw const IspApiException('No internet');
    return const [
      NetMapNode(id: 'n1', name: 'Marmol', type: 'piso', lat: 13.396, lng: 123.461),
    ];
  }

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
}
