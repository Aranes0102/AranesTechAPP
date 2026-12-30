import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/isp_user.dart';
import 'package:aranestech_isp_app/core/models/map_models.dart';
import 'package:aranestech_isp_app/core/offline/offline_queue.dart';
import 'package:aranestech_isp_app/core/storage/auth_storage.dart';
import 'package:aranestech_isp_app/core/storage/offline_cache.dart';
import 'package:aranestech_isp_app/core/update/app_update_service.dart';
import 'package:aranestech_isp_app/features/auth/auth_controller.dart';
import 'package:aranestech_isp_app/features/map/widgets/log_harvest_sheet.dart';
import 'package:aranestech_isp_app/features/ops/offline_queue_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeQueueApi extends IspApi {
  _FakeQueueApi({this.failNetwork = false}) : super(baseUrl: 'https://test.local');

  bool failNetwork;
  final List<String> calls = [];

  @override
  Future<IspUser> me() async => const IspUser(
        id: 'u1',
        username: 'crew1',
        fullName: 'Crew One',
        role: 'staff',
        privileges: ['harvest', 'taskmap'],
      );

  @override
  Future<HarvestSubmitResult> submitHarvest({
    required String username,
    required double coins,
    required double charged,
    required double internet,
    required String at,
    required String reqId,
    String notes = '',
  }) async {
    if (failNetwork) throw const IspApiException('Walang internet.');
    calls.add('harvest:$username:$reqId');
    return const HarvestSubmitResult(duplicate: false);
  }

  @override
  Future<String> recordCustomerPayment({
    required String username,
    required double amount,
    String? reqId,
  }) async {
    if (failNetwork) throw const IspApiException('Walang internet.');
    calls.add('cash:$username:$reqId');
    return 'ok';
  }

  @override
  Future<String> updateCustomerCoord({
    required String username,
    required String mapCoord,
  }) async {
    if (failNetwork) throw const IspApiException('Walang internet.');
    calls.add('coord:$username:$mapCoord');
    return mapCoord;
  }
}

class _FakeAppInfo extends AppInfoClient {
  @override
  Future<String?> getInitialAuthLink() async => null;

  @override
  Future<AppVersionInfo> getInstalledVersion() async =>
      const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);

  @override
  Future<bool> openUrl(String url) async => true;
}

void main() {
  test('OfflineQueueController persists, deduplicates, retains offline, and syncs FIFO', () async {
    final api = _FakeQueueApi(failNetwork: true);
    final mem = InMemoryCacheStore();
    final queueStore = OfflineQueueStore(store: mem);
    final authStorage = AuthStorage(inMemoryOnly: true);
    await authStorage.saveSession(
      token: 'tok-1',
      user: const IspUser(
        id: 'u1',
        username: 'crew1',
        fullName: 'Crew One',
        role: 'staff',
        privileges: ['harvest', 'taskmap'],
      ),
    );

    final container = ProviderContainer(
      overrides: [
        ispApiProvider.overrideWithValue(api),
        offlineQueueStoreProvider.overrideWithValue(queueStore),
        authStorageProvider.overrideWithValue(authStorage),
        appInfoClientProvider.overrideWithValue(_FakeAppInfo()),
      ],
    );
    addTearDown(container.dispose);

    // Wait for AuthController restore
    container.read(authControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    final ctrl = container.read(offlineQueueControllerProvider.notifier);
    await ctrl.enqueueHarvest(
      username: 'vendo1',
      displayName: 'Vendo One',
      coins: 500,
      charged: 0,
      internet: 0,
      at: '2026-12-30',
      reqId: 'req-h-1',
    );
    // Duplicate reqId ignored
    await ctrl.enqueueHarvest(
      username: 'vendo1',
      displayName: 'Vendo One',
      coins: 500,
      charged: 0,
      internet: 0,
      at: '2026-12-30',
      reqId: 'req-h-1',
    );
    await ctrl.enqueueCashPayment(
      username: 'ppp1',
      displayName: 'Juan PPP',
      amount: 1299,
      reqId: 'req-c-1',
    );
    // Second pinCoord for same target replaces first
    await ctrl.enqueuePinCoord(
      targetKind: 'customer',
      targetId: 'vendo1',
      targetTitle: 'Vendo One',
      lat: 13.4,
      lng: 123.4,
    );
    await ctrl.enqueuePinCoord(
      targetKind: 'customer',
      targetId: 'vendo1',
      targetTitle: 'Vendo One',
      lat: 13.5,
      lng: 123.5,
    );

    expect(container.read(offlineQueueControllerProvider).pendingCount, 3);
    expect((await queueStore.load('crew1')).length, 3);

    // Offline sync fails cleanly without losing data
    final rFail = await ctrl.syncNow();
    expect(rFail.synced, 0);
    expect(rFail.failed, 1);
    expect(container.read(offlineQueueControllerProvider).pendingCount, 3);

    // Back online -> syncs all 3 and clears persisted queue
    api.failNetwork = false;
    final rOk = await ctrl.syncNow();
    expect(rOk.synced, 3);
    expect(rOk.failed, 0);
    expect(container.read(offlineQueueControllerProvider).pendingCount, 0);
    expect(api.calls, [
      'harvest:vendo1:req-h-1',
      'cash:ppp1:req-c-1',
      'coord:vendo1:13.500000,123.500000',
    ]);
  });

  testWidgets('LogHarvestSheet queues offline when onQueueOffline is provided', (tester) async {
    String? queuedReqId;
    const vendo = HarvestVendo(
      username: 'vendo1',
      fullName: 'Vendo One',
      routerId: 'r1',
      vendoMode: 'percentage',
      percentage: '30',
      hasInternet: false,
      mapCoord: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LogHarvestSheet(
            vendo: vendo,
            isOffline: true,
            onQueueOffline: ({
              required username,
              required coins,
              required charged,
              required internet,
              required at,
              required reqId,
              notes = '',
            }) async {
              queuedReqId = reqId;
            },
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
      ),
    );

    expect(find.text('Save to Offline Queue'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Coins (₱)'),
      '750',
    );
    await tester.tap(find.text('Save to Offline Queue'));
    await tester.pumpAndSettle();
    expect(queuedReqId, isNotNull);
    expect(queuedReqId!.isNotEmpty, isTrue);
  });

  testWidgets('OfflineQueueScreen displays queued items and syncs all', (tester) async {
    final api = _FakeQueueApi(failNetwork: false);
    final mem = InMemoryCacheStore();
    final queueStore = OfflineQueueStore(store: mem);
    final authStorage = AuthStorage(inMemoryOnly: true);
    await authStorage.saveSession(
      token: 'tok-1',
      user: const IspUser(
        id: 'u1',
        username: 'crew1',
        fullName: 'Crew One',
        role: 'staff',
        privileges: ['harvest'],
      ),
    );
    await queueStore.save('crew1', const [
      OfflineQueueItem(
        id: 'q1',
        kind: OfflineActionKind.cashPayment,
        title: 'Cash · Juan PPP',
        subtitle: '₱1299',
        payload: {'username': 'ppp1', 'amount': 1299.0, 'reqId': 'q1'},
        createdAtIso: '2026-12-30T04:00:00Z',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ispApiProvider.overrideWithValue(api),
          offlineQueueStoreProvider.overrideWithValue(queueStore),
          authStorageProvider.overrideWithValue(authStorage),
          appInfoClientProvider.overrideWithValue(_FakeAppInfo()),
        ],
        child: const MaterialApp(home: OfflineQueueScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cash · Juan PPP'), findsOneWidget);
    await tester.tap(find.text('Sync All Now'));
    await tester.pumpAndSettle();
    expect(find.text('Lahat ng field records ay naka-sync na!'), findsOneWidget);
    expect(api.calls, ['cash:ppp1:q1']);
  });
}
