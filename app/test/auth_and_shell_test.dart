import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/isp_user.dart';
import 'package:aranestech_isp_app/core/notifications/push_service.dart';
import 'package:aranestech_isp_app/core/storage/auth_storage.dart';
import 'package:aranestech_isp_app/core/update/app_update_service.dart';
import 'package:aranestech_isp_app/features/auth/auth_controller.dart';
import 'package:aranestech_isp_app/features/auth/login_screen.dart';
import 'package:aranestech_isp_app/features/shell/app_shell.dart';
import 'package:aranestech_isp_app/features/shell/theme_controller.dart';
import 'package:aranestech_isp_app/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeIspApi extends IspApi {
  _FakeIspApi({
    required this.loginUser,
    this.failLogin = false,
    this.failMeOffline = false,
    this.refreshedMeToken,
  }) : super(baseUrl: 'https://test.local');

  final IspUser loginUser;
  final bool failLogin;
  final bool failMeOffline;
  final String? refreshedMeToken;
  bool googlePollAuthenticated = false;
  String? _pendingRefreshed;
  bool logoutCalled = false;
  int pollCalls = 0;

  @override
  Future<LoginResult> login({
    required String username,
    required String password,
  }) async {
    if (failLogin) {
      throw const IspApiException('Mali ang username o password.', statusCode: 401);
    }
    return LoginResult(token: 'tok-123', user: loginUser);
  }

  @override
  Future<void> logout() async {
    logoutCalled = true;
  }

  @override
  Future<IspUser> me() async {
    if (failMeOffline) {
      throw const IspApiException('Mahina o walang internet connection.');
    }
    if (refreshedMeToken != null) {
      _pendingRefreshed = refreshedMeToken;
    }
    return loginUser;
  }

  @override
  String? takeRefreshedToken() {
    final t = _pendingRefreshed;
    _pendingRefreshed = null;
    return t;
  }

  @override
  Future<GoogleHandoffInit> initGoogleSignIn() async => const GoogleHandoffInit(
        handoffId: 'h1234567890abcdef',
        pollSecret: 's1234567890abcdef',
        startUrl: '/api/auth/google/start?mode=isp-app-native&handoff=h1234567890abcdef',
      );

  @override
  Future<GooglePollResult> pollGoogleSignIn({
    required String handoffId,
    required String pollSecret,
  }) async {
    pollCalls += 1;
    if (googlePollAuthenticated) {
      return GooglePollResult(
        status: 'authenticated',
        login: LoginResult(token: 'tok-google-perm', user: loginUser),
      );
    }
    return const GooglePollResult(status: 'pending');
  }

  @override
  Future<PushConfigResponse> getPushConfig() async =>
      const PushConfigResponse(prefs: PushPrefs(enabled: false));

  @override
  Future<void> unregisterPushDevice({String? token, String? endpoint}) async {}
}

class _FakeFcmClient extends NativeFcmClient {
  @override
  Future<String?> initAndGetToken({bool requestPermission = false}) async => null;

  @override
  Future<String?> getTokenOnly() async => null;

  @override
  Future<void> deleteToken() async {}
}

class _FakeAppInfoClient extends AppInfoClient {
  @override
  Future<AppVersionInfo> getInstalledVersion() async =>
      const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);

  @override
  Future<String?> getInitialAuthLink() async => null;

  @override
  Future<bool> openUrl(String url) async => true;
}

void main() {
  testWidgets('LoginScreen shows error on failed login and enters AppShell on success',
      (tester) async {
    const admin = IspUser(
      id: 'a1',
      username: 'admin',
      fullName: 'Main Admin',
      role: 'admin',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ispApiProvider.overrideWithValue(_FakeIspApi(loginUser: admin, failLogin: true)),
          authStorageProvider.overrideWithValue(AuthStorage(inMemoryOnly: true)),
          appInfoClientProvider.overrideWithValue(_FakeAppInfoClient()),
          nativeFcmClientProvider.overrideWithValue(_FakeFcmClient()),
          appUpdateFetcherProvider.overrideWithValue(
            (_) async => const RemoteReleaseInfo(
              latestVersion: '1.0.0',
              latestBuild: 1,
              minSupportedBuild: 1,
              apkUrl: '',
              changelog: '',
              updatedAt: '',
            ),
          ),
        ],
        child: AranesTechApp(
          mapBuilder: (_) => const Scaffold(body: Center(child: Text('Map Stub'))),
          routersBuilder: (_) => const Scaffold(body: Center(child: Text('Routers Stub'))),
          juanfiBuilder: (_) => const Scaffold(body: Center(child: Text('JuanFi Stub'))),
          clientsBuilder: (_) => const Scaffold(body: Center(child: Text('Clients Stub'))),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'admin');
    await tester.enterText(find.byType(TextFormField).at(1), 'wrong');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Mali ang username o password.'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ispApiProvider.overrideWithValue(_FakeIspApi(loginUser: admin)),
          authStorageProvider.overrideWithValue(AuthStorage(inMemoryOnly: true)),
          appInfoClientProvider.overrideWithValue(_FakeAppInfoClient()),
          nativeFcmClientProvider.overrideWithValue(_FakeFcmClient()),
          appUpdateFetcherProvider.overrideWithValue(
            (_) async => const RemoteReleaseInfo(
              latestVersion: '1.0.0',
              latestBuild: 1,
              minSupportedBuild: 1,
              apkUrl: '',
              changelog: '',
              updatedAt: '',
            ),
          ),
        ],
        child: AranesTechApp(
          mapBuilder: (_) => const Scaffold(body: Center(child: Text('Map Stub'))),
          routersBuilder: (_) => const Scaffold(body: Center(child: Text('Routers Stub'))),
          juanfiBuilder: (_) => const Scaffold(body: Center(child: Text('JuanFi Stub'))),
          clientsBuilder: (_) => const Scaffold(body: Center(child: Text('Clients Stub'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'admin');
    await tester.enterText(find.byType(TextFormField).at(1), 'ok');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Routers'), findsOneWidget);
    expect(find.text('JuanFi'), findsOneWidget);
    expect(find.text('Clients'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('Staff with taskmap+schedule sees ONLY Map and Profile tabs, toggles theme & logs out',
      (tester) async {
    const staff = IspUser(
      id: 's1',
      username: 'crew1',
      fullName: 'Crew One',
      role: 'staff',
      owner: 'admin',
      privileges: ['taskmap', 'schedule'],
    );
    final fakeApi = _FakeIspApi(loginUser: staff);
    final storage = AuthStorage(inMemoryOnly: true);
    await storage.saveSession(token: 'tok-s1', user: staff);

    final container = ProviderContainer(
      overrides: [
        ispApiProvider.overrideWithValue(fakeApi),
        authStorageProvider.overrideWithValue(storage),
        appInfoClientProvider.overrideWithValue(_FakeAppInfoClient()),
        nativeFcmClientProvider.overrideWithValue(_FakeFcmClient()),
        appUpdateFetcherProvider.overrideWithValue(
          (_) async => const RemoteReleaseInfo(
            latestVersion: '1.0.0',
            latestBuild: 1,
            minSupportedBuild: 1,
            apkUrl: '',
            changelog: '',
            updatedAt: '',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AranesTechApp(
          mapBuilder: (_) => const Scaffold(body: Center(child: Text('Map Stub'))),
          routersBuilder: (_) => const Scaffold(body: Center(child: Text('Routers Stub'))),
          juanfiBuilder: (_) => const Scaffold(body: Center(child: Text('JuanFi Stub'))),
          clientsBuilder: (_) => const Scaffold(body: Center(child: Text('Clients Stub'))),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Routers'), findsNothing);
    expect(find.text('JuanFi'), findsNothing);
    expect(find.text('Clients'), findsNothing);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.light);

    await tester.scrollUntilVisible(find.text('Dark Mode'), 150);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.widgetWithText(SwitchListTile, 'Dark Mode'),
      matching: find.byType(Switch),
    ));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(fakeApi.logoutCalled, isTrue);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('Permanent session stays signed in offline and upgrades legacy token',
      (tester) async {
    const admin = IspUser(
      id: 'a1',
      username: 'admin',
      fullName: 'Main Admin',
      role: 'admin',
    );
    final offlineStorage = AuthStorage(inMemoryOnly: true);
    await offlineStorage.saveSession(token: 'tok-legacy', user: admin);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ispApiProvider.overrideWithValue(
            _FakeIspApi(loginUser: admin, failMeOffline: true),
          ),
          authStorageProvider.overrideWithValue(offlineStorage),
          appInfoClientProvider.overrideWithValue(_FakeAppInfoClient()),
          nativeFcmClientProvider.overrideWithValue(_FakeFcmClient()),
          appUpdateFetcherProvider.overrideWithValue(
            (_) async => const RemoteReleaseInfo(
              latestVersion: '1.0.0',
              latestBuild: 1,
              minSupportedBuild: 1,
              apkUrl: '',
              changelog: '',
              updatedAt: '',
            ),
          ),
        ],
        child: AranesTechApp(
          mapBuilder: (_) => const Scaffold(body: Center(child: Text('Map Stub'))),
          routersBuilder: (_) => const Scaffold(body: Center(child: Text('Routers Stub'))),
          juanfiBuilder: (_) => const Scaffold(body: Center(child: Text('JuanFi Stub'))),
          clientsBuilder: (_) => const Scaffold(body: Center(child: Text('Clients Stub'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
    expect(await offlineStorage.readToken(), 'tok-legacy');

    // Now simulate server returning refreshedToken to upgrade legacy token
    final upgradeStorage = AuthStorage(inMemoryOnly: true);
    await upgradeStorage.saveSession(token: 'tok-legacy', user: admin);
    final upgradeContainer = ProviderContainer(
      overrides: [
        ispApiProvider.overrideWithValue(
          _FakeIspApi(loginUser: admin, refreshedMeToken: 'tok-perm-upgraded'),
        ),
        authStorageProvider.overrideWithValue(upgradeStorage),
        appInfoClientProvider.overrideWithValue(_FakeAppInfoClient()),
        nativeFcmClientProvider.overrideWithValue(_FakeFcmClient()),
      ],
    );
    addTearDown(upgradeContainer.dispose);
    upgradeContainer.read(authControllerProvider);
    await tester.pump(const Duration(milliseconds: 50));
    expect(await upgradeStorage.readToken(), 'tok-perm-upgraded');
    expect(upgradeContainer.read(authControllerProvider).token, 'tok-perm-upgraded');
  });

  testWidgets('Google Sign-In button initiates handoff, supports Cancel, and enters AppShell when ready',
      (tester) async {
    const admin = IspUser(
      id: 'a1',
      username: 'admin',
      fullName: 'Main Admin',
      role: 'admin',
    );
    final fakeApi = _FakeIspApi(loginUser: admin);
    final storage = AuthStorage(inMemoryOnly: true);
    final container = ProviderContainer(
      overrides: [
        ispApiProvider.overrideWithValue(fakeApi),
        authStorageProvider.overrideWithValue(storage),
        appInfoClientProvider.overrideWithValue(_FakeAppInfoClient()),
        nativeFcmClientProvider.overrideWithValue(_FakeFcmClient()),
        appUpdateFetcherProvider.overrideWithValue(
          (_) async => const RemoteReleaseInfo(
            latestVersion: '1.0.0',
            latestBuild: 1,
            minSupportedBuild: 1,
            apkUrl: '',
            changelog: '',
            updatedAt: '',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AranesTechApp(
          mapBuilder: (_) => const Scaffold(body: Center(child: Text('Map Stub'))),
          routersBuilder: (_) => const Scaffold(body: Center(child: Text('Routers Stub'))),
          juanfiBuilder: (_) => const Scaffold(body: Center(child: Text('JuanFi Stub'))),
          clientsBuilder: (_) => const Scaffold(body: Center(child: Text('Clients Stub'))),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.tap(find.text('Continue with Google'));
    await tester.pump();
    expect(find.text('Waiting for Google...'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    // Cancel clears waiting state
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(find.text('Continue with Google'), findsOneWidget);

    // Start again and simulate Google auth completed
    fakeApi.googlePollAuthenticated = true;
    await tester.tap(find.text('Continue with Google'));
    await tester.pump();
    await container.read(authControllerProvider.notifier).pollGoogleNow();
    await tester.pumpAndSettle();

    expect(find.byType(AppShell), findsOneWidget);
    expect(await storage.readToken(), 'tok-google-perm');
  });
}
