import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/isp_user.dart';
import 'package:aranestech_isp_app/core/notifications/push_service.dart';
import 'package:aranestech_isp_app/core/notifications/web_push_bridge.dart';
import 'package:aranestech_isp_app/features/auth/auth_controller.dart';
import 'package:aranestech_isp_app/features/profile/profile_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakePushApi extends IspApi {
  _FakePushApi() : super(baseUrl: 'https://test.local');

  PushPrefs savedPrefs = const PushPrefs(enabled: false);
  String? lastRegisteredFcm;
  bool testCalled = false;

  @override
  Future<PushConfigResponse> getPushConfig() async => PushConfigResponse(
        vapidPublicKey: 'vapid-test-key',
        fcmEnabled: true,
        webPushEnabled: true,
        prefs: savedPrefs,
        deviceCount: lastRegisteredFcm != null ? 1 : 0,
      );

  @override
  Future<void> registerFcmToken(String token) async {
    lastRegisteredFcm = token;
  }

  @override
  Future<void> unregisterPushDevice({String? token, String? endpoint}) async {
    if (token == lastRegisteredFcm) lastRegisteredFcm = null;
  }

  @override
  Future<PushPrefs> updatePushPrefs(PushPrefs prefs) async {
    savedPrefs = prefs;
    return prefs;
  }

  @override
  Future<({int sent, int failed, int deviceCount})> sendTestPush() async {
    testCalled = true;
    return (sent: 1, failed: 0, deviceCount: 1);
  }
}

class _FakeNativeFcm extends NativeFcmClient {
  final String token = 'fcm-tok-1';

  @override
  Future<String?> initAndGetToken({bool requestPermission = false}) async =>
      token;

  @override
  Future<String?> getTokenOnly() async => token;

  @override
  Future<void> deleteToken() async {}
}

class _FakeWebBridge implements WebPushBridge {
  @override
  Future<WebPushStatus> getStatus() async => const WebPushStatus();

  @override
  Future<WebPushSubscribeResult> subscribe(String vapidPublicKey) async =>
      const WebPushSubscribeResult(error: 'unsupported');

  @override
  Future<String?> unsubscribe() async => null;
}

void main() {
  test('PushPrefs and PushConfigResponse parse cleanly', () {
    final cfg = PushConfigResponse.fromJson({
      'vapidPublicKey': 'pub123',
      'fcmEnabled': true,
      'webPushEnabled': true,
      'deviceCount': 2,
      'prefs': {
        'enabled': true,
        'dailySchedule': true,
        'jobs': false,
        'payments': true,
        'tickets': false,
      },
    });
    expect(cfg.vapidPublicKey, 'pub123');
    expect(cfg.fcmEnabled, isTrue);
    expect(cfg.deviceCount, 2);
    expect(cfg.prefs.jobs, isFalse);
    expect(cfg.prefs.tickets, isFalse);
  });

  test('PushController enables, updates prefs, sends test, and disables',
      () async {
    final api = _FakePushApi();
    final container = ProviderContainer(
      overrides: [
        ispApiProvider.overrideWithValue(api),
        nativeFcmClientProvider.overrideWithValue(_FakeNativeFcm()),
        webPushBridgeProvider.overrideWithValue(_FakeWebBridge()),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(pushControllerProvider.notifier);
    await ctrl.initAndSync();
    expect(container.read(pushControllerProvider).prefs.enabled, isFalse);

    final enMsg = await ctrl.enablePush();
    expect(enMsg, 'Push Notifications enabled!');
    expect(api.lastRegisteredFcm, 'fcm-tok-1');
    expect(api.savedPrefs.enabled, isTrue);

    await ctrl.updatePrefs(api.savedPrefs.copyWith(payments: false));
    expect(api.savedPrefs.payments, isFalse);

    final testMsg = await ctrl.sendTest();
    expect(api.testCalled, isTrue);
    expect(testMsg, contains('Test notification sent'));

    final disMsg = await ctrl.disablePush();
    expect(disMsg, 'Push Notifications muted.');
    expect(api.lastRegisteredFcm, isNull);
    expect(api.savedPrefs.enabled, isFalse);
  });

  testWidgets('ProfileScreen renders Push Notifications card with toggles and test button',
      (tester) async {
    const admin = IspUser(
      id: 'a1',
      username: 'admin',
      fullName: 'Main Admin',
      role: 'admin',
    );
    final api = _FakePushApi()
      ..savedPrefs = const PushPrefs(enabled: true)
      ..lastRegisteredFcm = 'fcm-tok-1';

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(admin),
        ispApiProvider.overrideWithValue(api),
        nativeFcmClientProvider.overrideWithValue(_FakeNativeFcm()),
        webPushBridgeProvider.overrideWithValue(_FakeWebBridge()),
      ],
    );
    addTearDown(container.dispose);
    await container.read(pushControllerProvider.notifier).initAndSync();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Push Notifications'), 150);
    await tester.pumpAndSettle();
    expect(find.text('7:00 AM Daily Schedule'), findsOneWidget);
    expect(find.text('Bagong Trabaho'), findsOneWidget);
    expect(find.text('Customer Payments (GCash/Maya)'), findsOneWidget);
    expect(find.text('Support Tickets / Replies'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Send Test Notification'), 150);
    await tester.tap(find.text('Send Test Notification'));
    await tester.pumpAndSettle();
    expect(api.testCalled, isTrue);
    expect(find.textContaining('Test notification sent'), findsOneWidget);
  });
}
