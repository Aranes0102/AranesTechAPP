import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/isp_api.dart';
import 'web_push_bridge.dart';

class PushPrefs {
  const PushPrefs({
    this.enabled = true,
    this.dailySchedule = true,
    this.jobs = true,
    this.payments = true,
    this.tickets = true,
  });

  final bool enabled;
  final bool dailySchedule;
  final bool jobs;
  final bool payments;
  final bool tickets;

  PushPrefs copyWith({
    bool? enabled,
    bool? dailySchedule,
    bool? jobs,
    bool? payments,
    bool? tickets,
  }) =>
      PushPrefs(
        enabled: enabled ?? this.enabled,
        dailySchedule: dailySchedule ?? this.dailySchedule,
        jobs: jobs ?? this.jobs,
        payments: payments ?? this.payments,
        tickets: tickets ?? this.tickets,
      );

  factory PushPrefs.fromJson(Map<String, dynamic> json) => PushPrefs(
        enabled: json['enabled'] != false,
        dailySchedule: json['dailySchedule'] != false,
        jobs: json['jobs'] != false,
        payments: json['payments'] != false,
        tickets: json['tickets'] != false,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'dailySchedule': dailySchedule,
        'jobs': jobs,
        'payments': payments,
        'tickets': tickets,
      };
}

class PushConfigResponse {
  const PushConfigResponse({
    this.vapidPublicKey = '',
    this.fcmEnabled = false,
    this.webPushEnabled = false,
    this.prefs = const PushPrefs(),
    this.deviceCount = 0,
  });

  final String vapidPublicKey;
  final bool fcmEnabled;
  final bool webPushEnabled;
  final PushPrefs prefs;
  final int deviceCount;

  factory PushConfigResponse.fromJson(Map<String, dynamic> json) =>
      PushConfigResponse(
        vapidPublicKey: (json['vapidPublicKey'] ?? '').toString(),
        fcmEnabled: json['fcmEnabled'] == true,
        webPushEnabled: json['webPushEnabled'] == true,
        prefs: json['prefs'] is Map
            ? PushPrefs.fromJson(Map<String, dynamic>.from(json['prefs'] as Map))
            : const PushPrefs(),
        deviceCount: json['deviceCount'] is num
            ? (json['deviceCount'] as num).toInt()
            : 0,
      );
}

abstract class NativeFcmClient {
  Future<String?> initAndGetToken({bool requestPermission = false});
  Future<String?> getTokenOnly();
  Future<void> deleteToken();
}

class FirebaseNativeFcmClient implements NativeFcmClient {
  final _local = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _channel = AndroidNotificationChannel(
    'aranestech_alerts',
    'AranesTech ISP Alerts',
    description: 'Schedule reminders, jobs, payments, and support tickets',
    importance: Importance.high,
  );

  @override
  Future<String?> initAndGetToken({bool requestPermission = false}) async {
    if (kIsWeb) return null;
    try {
      if (!_initialized) {
        if (Firebase.apps.isEmpty) {
          await Firebase.initializeApp();
        }
        await _local.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          ),
        );
        final androidPlugin = _local.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(_channel);

        FirebaseMessaging.onMessage.listen((msg) {
          final title = msg.notification?.title ?? msg.data['title']?.toString();
          final body = msg.notification?.body ?? msg.data['body']?.toString();
          if (title != null || body != null) {
            _local.show(
              id: msg.hashCode,
              title: title,
              body: body,
              notificationDetails: const NotificationDetails(
                android: AndroidNotificationDetails(
                  'aranestech_alerts',
                  'AranesTech ISP Alerts',
                  importance: Importance.high,
                  priority: Priority.high,
                ),
              ),
            );
          }
        });
        _initialized = true;
      }

      if (requestPermission) {
        final perm = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        if (perm.authorizationStatus == AuthorizationStatus.denied) {
          return null;
        }
      }
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      // Safe no-op when google-services.json is not yet added.
      return null;
    }
  }

  @override
  Future<String?> getTokenOnly() async {
    if (kIsWeb) return null;
    try {
      if (Firebase.apps.isEmpty) return null;
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> deleteToken() async {
    if (kIsWeb) return;
    try {
      if (Firebase.apps.isEmpty) return;
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }
}

class PushState {
  const PushState({
    this.loading = false,
    this.busy = false,
    this.initialized = false,
    this.vapidPublicKey = '',
    this.fcmEnabled = false,
    this.webPushEnabled = false,
    this.deviceCount = 0,
    this.prefs = const PushPrefs(),
    this.webStatus = const WebPushStatus(),
    this.nativeToken,
    this.message,
  });

  final bool loading;
  final bool busy;
  final bool initialized;
  final String vapidPublicKey;
  final bool fcmEnabled;
  final bool webPushEnabled;
  final int deviceCount;
  final PushPrefs prefs;
  final WebPushStatus webStatus;
  final String? nativeToken;
  final String? message;

  bool get isDeviceActive =>
      kIsWeb ? webStatus.subscribed : (nativeToken != null && nativeToken!.isNotEmpty);

  bool get isIosNeedsHomeScreen =>
      kIsWeb && webStatus.isIos && !webStatus.isStandalone;

  PushState copyWith({
    bool? loading,
    bool? busy,
    bool? initialized,
    String? vapidPublicKey,
    bool? fcmEnabled,
    bool? webPushEnabled,
    int? deviceCount,
    PushPrefs? prefs,
    WebPushStatus? webStatus,
    String? nativeToken,
    bool clearNativeToken = false,
    String? message,
    bool clearMessage = false,
  }) =>
      PushState(
        loading: loading ?? this.loading,
        busy: busy ?? this.busy,
        initialized: initialized ?? this.initialized,
        vapidPublicKey: vapidPublicKey ?? this.vapidPublicKey,
        fcmEnabled: fcmEnabled ?? this.fcmEnabled,
        webPushEnabled: webPushEnabled ?? this.webPushEnabled,
        deviceCount: deviceCount ?? this.deviceCount,
        prefs: prefs ?? this.prefs,
        webStatus: webStatus ?? this.webStatus,
        nativeToken:
            clearNativeToken ? null : (nativeToken ?? this.nativeToken),
        message: clearMessage ? null : (message ?? this.message),
      );
}

final webPushBridgeProvider = Provider<WebPushBridge>(
  (ref) => createWebPushBridge(),
);

final nativeFcmClientProvider = Provider<NativeFcmClient>(
  (ref) => FirebaseNativeFcmClient(),
);

class PushController extends Notifier<PushState> {
  @override
  PushState build() => const PushState();

  IspApi get _api => ref.read(ispApiProvider);
  WebPushBridge get _web => ref.read(webPushBridgeProvider);
  NativeFcmClient get _fcm => ref.read(nativeFcmClientProvider);

  Future<void> initAndSync() async {
    if (state.loading) return;
    state = state.copyWith(loading: true, clearMessage: true);
    try {
      final cfg = await _api.getPushConfig();
      var webStatus = const WebPushStatus();
      String? token;
      if (kIsWeb) {
        webStatus = await _web.getStatus();
      } else if (cfg.prefs.enabled) {
        token = await _fcm.initAndGetToken(requestPermission: false);
        if (token != null && token.isNotEmpty) {
          await _api.registerFcmToken(token).catchError((_) {});
        }
      }
      state = state.copyWith(
        loading: false,
        initialized: true,
        vapidPublicKey: cfg.vapidPublicKey,
        fcmEnabled: cfg.fcmEnabled,
        webPushEnabled: cfg.webPushEnabled,
        deviceCount: cfg.deviceCount,
        prefs: cfg.prefs,
        webStatus: webStatus,
        nativeToken: token,
      );
    } catch (_) {
      state = state.copyWith(loading: false, initialized: true);
    }
  }

  Future<String> enablePush() async {
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      var vapid = state.vapidPublicKey;
      if (vapid.isEmpty) {
        try {
          final cfg = await _api.getPushConfig();
          vapid = cfg.vapidPublicKey;
        } catch (_) {}
      }

      if (kIsWeb) {
        final sub = await _web.subscribe(vapid);
        if (!sub.ok) {
          final msg = switch (sub.error) {
            'ios_needs_homescreen' =>
              'Sa iPhone, i-tap ang Share → Add to Home Screen muna bago i-ON ang notifications.',
            'denied' =>
              'Na-block ang notification permission sa browser settings.',
            'missing_key' => 'Hindi pa naka-configure ang Web Push sa server.',
            'unsupported' =>
              'Hindi suportado ang Web Push sa browser na ito.',
            _ => 'Hindi ma-activate ang Web Push: ${sub.error ?? "error"}.',
          };
          state = state.copyWith(busy: false, message: msg);
          return msg;
        }
        await _api.registerWebPushSubscription(sub.toSubscriptionJson());
        final nextPrefs = state.prefs.copyWith(enabled: true);
        await _api.updatePushPrefs(nextPrefs);
        final status = await _web.getStatus();
        state = state.copyWith(
          busy: false,
          vapidPublicKey: vapid,
          prefs: nextPrefs,
          webStatus: status,
          deviceCount: state.deviceCount < 1 ? 1 : state.deviceCount,
          message: 'Push Notifications enabled!',
        );
        return 'Push Notifications enabled!';
      } else {
        final token = await _fcm.initAndGetToken(requestPermission: true);
        if (token == null || token.isEmpty) {
          const msg =
              'Hindi makuha ang FCM token — i-check ang notification permission o Firebase config.';
          state = state.copyWith(busy: false, message: msg);
          return msg;
        }
        await _api.registerFcmToken(token);
        final nextPrefs = state.prefs.copyWith(enabled: true);
        await _api.updatePushPrefs(nextPrefs);
        state = state.copyWith(
          busy: false,
          prefs: nextPrefs,
          nativeToken: token,
          deviceCount: state.deviceCount < 1 ? 1 : state.deviceCount,
          message: 'Push Notifications enabled!',
        );
        return 'Push Notifications enabled!';
      }
    } catch (_) {
      const msg = 'Hindi ma-enable ang Push Notifications ngayon.';
      state = state.copyWith(busy: false, message: msg);
      return msg;
    }
  }

  Future<String> disablePush() async {
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      if (kIsWeb) {
        final ep = await _web.unsubscribe();
        await _api.unregisterPushDevice(endpoint: ep).catchError((_) {});
        final status = await _web.getStatus();
        final nextPrefs = state.prefs.copyWith(enabled: false);
        await _api.updatePushPrefs(nextPrefs).catchError((_) => nextPrefs);
        state = state.copyWith(
          busy: false,
          prefs: nextPrefs,
          webStatus: status,
          message: 'Push Notifications muted.',
        );
      } else {
        final tok = state.nativeToken ?? await _fcm.getTokenOnly();
        await _api.unregisterPushDevice(token: tok).catchError((_) {});
        final nextPrefs = state.prefs.copyWith(enabled: false);
        await _api.updatePushPrefs(nextPrefs).catchError((_) => nextPrefs);
        state = state.copyWith(
          busy: false,
          prefs: nextPrefs,
          clearNativeToken: true,
          message: 'Push Notifications muted.',
        );
      }
      return 'Push Notifications muted.';
    } catch (_) {
      state = state.copyWith(busy: false);
      return 'Hindi ma-update ang notification setting.';
    }
  }

  Future<void> updatePrefs(PushPrefs next) async {
    state = state.copyWith(prefs: next, busy: true);
    try {
      final saved = await _api.updatePushPrefs(next);
      state = state.copyWith(prefs: saved, busy: false);
    } catch (_) {
      state = state.copyWith(busy: false);
    }
  }

  Future<String> sendTest() async {
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      final res = await _api.sendTestPush();
      final msg = res.sent > 0
          ? 'Test notification sent! (${res.sent} device)'
          : (res.deviceCount == 0
              ? 'I-ON muna ang Push Notifications para ma-register ang device mo.'
              : 'Walang na-deliver (${res.failed} failed). I-check ang server config.');
      state = state.copyWith(busy: false, message: msg);
      return msg;
    } catch (_) {
      const msg = 'Hindi maipadala ang test notification.';
      state = state.copyWith(busy: false, message: msg);
      return msg;
    }
  }

  Future<void> unregisterOnLogout() async {
    try {
      if (kIsWeb) {
        final ep = await _web.unsubscribe();
        if (ep != null && ep.isNotEmpty) {
          await _api.unregisterPushDevice(endpoint: ep);
        }
      } else {
        final tok = state.nativeToken ?? await _fcm.getTokenOnly();
        if (tok != null && tok.isNotEmpty) {
          await _api.unregisterPushDevice(token: tok);
        }
      }
    } catch (_) {
      // Never block logout.
    }
  }
}

final pushControllerProvider =
    NotifierProvider<PushController, PushState>(PushController.new);
