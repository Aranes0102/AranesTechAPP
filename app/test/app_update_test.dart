import 'package:aranestech_isp_app/core/models/isp_user.dart';
import 'package:aranestech_isp_app/core/update/app_update_service.dart';
import 'package:aranestech_isp_app/features/auth/auth_controller.dart';
import 'package:aranestech_isp_app/features/profile/profile_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAppInfoClient extends AppInfoClient {
  _FakeAppInfoClient({
    required this.version,
  });

  final AppVersionInfo version;
  String? lastOpenedUrl;

  @override
  Future<AppVersionInfo> getInstalledVersion() async => version;

  @override
  Future<bool> openUrl(String url) async {
    lastOpenedUrl = url;
    return true;
  }
}

void main() {
  group('RemoteReleaseInfo & AppUpdateController', () {
    test('fromJson parses strings and ints safely and detects updates', () {
      final info = RemoteReleaseInfo.fromJson({
        'latestVersion': '1.2.0',
        'latestBuild': '5',
        'minSupportedBuild': 3,
        'apkUrl': 'https://aranestech.com/isp-app/aranestech-isp.apk',
        'changelog': 'Faster map polling',
        'updatedAt': '2026-12-29T10:00:00Z',
      });

      expect(info.latestVersion, '1.2.0');
      expect(info.latestBuild, 5);
      expect(info.minSupportedBuild, 3);
      expect(info.isNewerThan(4), isTrue);
      expect(info.isNewerThan(5), isFalse);
      expect(info.requiresForceUpdate(2), isTrue);
      expect(info.requiresForceUpdate(3), isFalse);
    });

    test('optional update can be dismissed; force update cannot', () async {
      final fakeClient = _FakeAppInfoClient(
        version: const AppVersionInfo(versionName: '1.0.0', buildNumber: 2),
      );
      final container = ProviderContainer(
        overrides: [
          appInfoClientProvider.overrideWithValue(fakeClient),
          appUpdateFetcherProvider.overrideWithValue(
            (_) async => const RemoteReleaseInfo(
              latestVersion: '1.1.0',
              latestBuild: 3,
              minSupportedBuild: 2,
              apkUrl: 'https://aranestech.com/isp-app/aranestech-isp.apk',
              changelog: 'Bug fixes',
              updatedAt: '2026-12-29T10:00:00Z',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final result = await container.read(appUpdateProvider.notifier).check();
      expect(result.hasUpdate, isTrue);
      expect(result.requiresForceUpdate, isFalse);
      expect(result.shouldShowDialog, isTrue);

      container.read(appUpdateProvider.notifier).dismiss();
      expect(container.read(appUpdateProvider).shouldShowDialog, isFalse);

      // Re-checking with forcePrompt shows it again.
      final forced = await container
          .read(appUpdateProvider.notifier)
          .check(forcePrompt: true);
      expect(forced.shouldShowDialog, isTrue);

      // Now test force update refusal to dismiss.
      final forceContainer = ProviderContainer(
        overrides: [
          appInfoClientProvider.overrideWithValue(fakeClient),
          appUpdateFetcherProvider.overrideWithValue(
            (_) async => const RemoteReleaseInfo(
              latestVersion: '2.0.0',
              latestBuild: 10,
              minSupportedBuild: 5,
              apkUrl: 'https://aranestech.com/isp-app/aranestech-isp.apk',
              changelog: 'Mandatory update',
              updatedAt: '2026-12-29T10:00:00Z',
            ),
          ),
        ],
      );
      addTearDown(forceContainer.dispose);

      await forceContainer.read(appUpdateProvider.notifier).check();
      forceContainer.read(appUpdateProvider.notifier).dismiss();
      expect(forceContainer.read(appUpdateProvider).requiresForceUpdate, isTrue);
      expect(forceContainer.read(appUpdateProvider).shouldShowDialog, isTrue);
    });

    test('openDownload falls back to download.html when apkUrl is empty',
        () async {
      final fakeClient = _FakeAppInfoClient(
        version: const AppVersionInfo(versionName: '1.0.0', buildNumber: 1),
      );
      final container = ProviderContainer(
        overrides: [
          appInfoClientProvider.overrideWithValue(fakeClient),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container.read(appUpdateProvider.notifier).openDownload();
      expect(ok, isTrue);
      expect(fakeClient.lastOpenedUrl, 'https://aranestech.com/isp-app/download.html');
    });
  });

  testWidgets('ProfileScreen shows version and Check for updates feedback',
      (tester) async {
    const admin = IspUser(
      id: 'a1',
      username: 'admin',
      fullName: 'Main Admin',
      role: 'admin',
    );
    final fakeClient = _FakeAppInfoClient(
      version: const AppVersionInfo(versionName: '1.0.0', buildNumber: 1),
    );

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(admin),
        appInfoClientProvider.overrideWithValue(fakeClient),
        appUpdateFetcherProvider.overrideWithValue(
          (_) async => const RemoteReleaseInfo(
            latestVersion: '1.0.0',
            latestBuild: 1,
            minSupportedBuild: 1,
            apkUrl: 'https://aranestech.com/isp-app/aranestech-isp.apk',
            changelog: 'Initial release',
            updatedAt: '2026-12-29T10:00:00Z',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Check for updates'), 180);
    await tester.pumpAndSettle();
    expect(find.textContaining('Version 1.0.0 (build 1)'), findsOneWidget);

    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.text('You are on the latest version'), findsOneWidget);
  });
}
