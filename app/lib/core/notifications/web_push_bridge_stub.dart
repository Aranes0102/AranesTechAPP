import 'web_push_bridge.dart';

class _StubWebPushBridge implements WebPushBridge {
  const _StubWebPushBridge();

  @override
  Future<WebPushStatus> getStatus() async => const WebPushStatus();

  @override
  Future<WebPushSubscribeResult> subscribe(String vapidPublicKey) async =>
      const WebPushSubscribeResult(error: 'unsupported');

  @override
  Future<String?> unsubscribe() async => null;
}

WebPushBridge createWebPushBridgeImpl() => const _StubWebPushBridge();
