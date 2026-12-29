import 'web_push_bridge_stub.dart'
    if (dart.library.js_interop) 'web_push_bridge_web.dart';

class WebPushStatus {
  const WebPushStatus({
    this.supported = false,
    this.isIos = false,
    this.isStandalone = false,
    this.permission = 'default',
    this.subscribed = false,
    this.endpoint,
  });

  final bool supported;
  final bool isIos;
  final bool isStandalone;
  final String permission;
  final bool subscribed;
  final String? endpoint;

  factory WebPushStatus.fromJson(Map<String, dynamic> json) => WebPushStatus(
        supported: json['supported'] == true,
        isIos: json['isIos'] == true,
        isStandalone: json['isStandalone'] == true,
        permission: (json['permission'] ?? 'default').toString(),
        subscribed: json['subscribed'] == true,
        endpoint: json['endpoint']?.toString(),
      );
}

class WebPushSubscribeResult {
  const WebPushSubscribeResult({
    this.endpoint,
    this.p256dh,
    this.auth,
    this.error,
  });

  final String? endpoint;
  final String? p256dh;
  final String? auth;
  final String? error;

  bool get ok =>
      error == null &&
      endpoint != null &&
      endpoint!.isNotEmpty &&
      p256dh != null &&
      auth != null;

  Map<String, dynamic> toSubscriptionJson() => {
        'endpoint': endpoint,
        'keys': {'p256dh': p256dh, 'auth': auth},
      };

  factory WebPushSubscribeResult.fromJson(Map<String, dynamic> json) =>
      WebPushSubscribeResult(
        endpoint: json['endpoint']?.toString(),
        p256dh: json['p256dh']?.toString(),
        auth: json['auth']?.toString(),
        error: json['error']?.toString(),
      );
}

abstract class WebPushBridge {
  Future<WebPushStatus> getStatus();
  Future<WebPushSubscribeResult> subscribe(String vapidPublicKey);
  Future<String?> unsubscribe();
}

WebPushBridge createWebPushBridge() => createWebPushBridgeImpl();
