import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/isp_dashboard_models.dart';
import 'package:aranestech_isp_app/features/clients/clients_screen.dart';
import 'package:aranestech_isp_app/features/juanfi/juanfi_screen.dart';
import 'package:aranestech_isp_app/features/routers/routers_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakePhase2Api extends IspApi {
  _FakePhase2Api() : super(baseUrl: 'https://test.local');

  String? lastJuanfiAction;
  String? lastSuspendedPpp;
  String? lastKickedHotspot;
  int? lastAddedSeconds;

  @override
  Future<({List<SavedRouter> routers, String? lastId})> getSavedRouters() async => (
        routers: const [
          SavedRouter(id: 'r1', label: 'Main Iriga', host: '10.0.0.1', port: 8728),
          SavedRouter(id: 'r2', label: 'Buhi Branch', host: '10.0.0.2', port: 8728),
        ],
        lastId: 'r1',
      );

  @override
  Future<Map<String, bool>> getRouterReachability() async => {'r1': true, 'r2': false};

  @override
  Future<RouterStatus> getRouterStatus(String routerId) async => const RouterStatus(
        identity: 'AranesTech-Main',
        cpuLoad: 27,
        uptime: '4d10h',
        freeMemory: 134217728,
        totalMemory: 268435456,
        version: '7.16',
        boardName: 'hEX S',
      );

  @override
  Future<RouterSummary> getRouterSummary(String routerId) async => const RouterSummary(
        hotspotActive: 14,
        hotspotTotalUsers: 90,
        pppActive: 32,
        pppTotalSecrets: 35,
        pppOfflineCount: 3,
        activeOneDayPlusCount: 2,
      );

  @override
  Future<List<JuanfiDevice>> getJuanfiOverview() async => const [
        JuanfiDevice(
          routerId: 'r1',
          routerLabel: 'Main Iriga',
          deviceId: 'd1',
          name: 'Vendo Marmol',
          ip: '10.0.0.5',
        ),
      ];

  @override
  Future<JuanfiCoins> fetchJuanfiCoins({
    required String routerId,
    required String deviceId,
  }) async =>
      const JuanfiCoins(
        totalCoins: 9500,
        coins: 1200,
        customers: 18,
        netOnline: true,
        version: '3.2',
      );

  @override
  Future<String> runJuanfiAction({
    required String routerId,
    required String deviceId,
    required String action,
  }) async {
    lastJuanfiAction = action;
    return 'Restart NodeMCU';
  }

  @override
  Future<List<PppActiveSession>> getPppActive(String routerId) async => const [
        PppActiveSession(
          name: 'juan-home',
          address: '10.10.0.5',
          callerId: 'AA:BB:CC:DD:EE:01',
          uptime: '3h',
        ),
      ];

  @override
  Future<List<PppSecret>> getPppSecrets(String routerId) async => const [
        PppSecret(name: 'juan-home', profile: '10Mbps', disabled: false),
        PppSecret(name: 'maria-home', profile: '10Mbps', disabled: true),
      ];

  @override
  Future<List<PppReconnectRequest>> getPppReconnectRequests(String routerId) async => const [];

  @override
  Future<void> suspendPpp({required String routerId, required String name}) async {
    lastSuspendedPpp = name;
  }

  @override
  Future<List<HotspotActiveSession>> getHotspotActive(String routerId) async => const [
        HotspotActiveSession(
          user: 'VC-1001',
          address: '10.0.1.12',
          macAddress: '11:22:33:44:55:66',
          uptime: '45m',
          sessionTimeLeft: '1h15m',
        ),
      ];

  @override
  Future<List<HotspotUser>> getHotspotUsers(String routerId) async => const [];

  @override
  Future<List<HotspotBinding>> getHotspotBindings(String routerId) async => const [];

  @override
  Future<void> kickHotspot({required String routerId, required String name}) async {
    lastKickedHotspot = name;
  }

  @override
  Future<void> addHotspotTime({
    required String routerId,
    required String name,
    required int seconds,
  }) async {
    lastAddedSeconds = seconds;
  }
}

void main() {
  testWidgets('RoutersScreen renders router chips, status bars, and summary metrics',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [ispApiProvider.overrideWithValue(_FakePhase2Api())],
      child: const MaterialApp(home: RoutersScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Main Iriga'), findsOneWidget);
    expect(find.text('Buhi Branch'), findsOneWidget);
    expect(find.text('AranesTech-Main'), findsOneWidget);
    expect(find.text('27%'), findsOneWidget);
    expect(find.text('14'), findsOneWidget);
    expect(find.text('32'), findsOneWidget);
  });

  testWidgets('JuanfiScreen checks coins and confirms before running device action',
      (tester) async {
    final api = _FakePhase2Api();
    await tester.pumpWidget(ProviderScope(
      overrides: [ispApiProvider.overrideWithValue(api)],
      child: const MaterialApp(home: JuanfiScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Vendo Marmol'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh coins'));
    await tester.pumpAndSettle();
    expect(find.text('Coins: ₱1200'), findsOneWidget);
    expect(find.text('ONLINE'), findsOneWidget);

    await tester.tap(find.byTooltip('Device actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restart NodeMCU'));
    await tester.pumpAndSettle();
    expect(api.lastJuanfiAction, isNull); // Must confirm first!

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(api.lastJuanfiAction, 'restart');
  });

  testWidgets('ClientsScreen supports PPPoE suspend and Hotspot kick/add-time dialogs',
      (tester) async {
    final api = _FakePhase2Api();
    await tester.pumpWidget(ProviderScope(
      overrides: [ispApiProvider.overrideWithValue(api)],
      child: const MaterialApp(home: ClientsScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('juan-home'), findsOneWidget);
    await tester.tap(find.text('Suspend'));
    await tester.pumpAndSettle();
    expect(api.lastSuspendedPpp, isNull); // Must confirm first!
    await tester.tap(find.widgetWithText(FilledButton, 'Suspend'));
    await tester.pumpAndSettle();
    expect(api.lastSuspendedPpp, 'juan-home');

    // Switch to Hotspot section.
    await tester.tap(find.text('Hotspot'));
    await tester.pumpAndSettle();
    expect(find.text('VC-1001'), findsOneWidget);

    await tester.tap(find.text('Kick'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Kick'));
    await tester.pumpAndSettle();
    expect(api.lastKickedHotspot, 'VC-1001');

    await tester.tap(find.text('+Time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3h'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add Time'));
    await tester.pumpAndSettle();
    expect(api.lastAddedSeconds, 10800);
  });
}
