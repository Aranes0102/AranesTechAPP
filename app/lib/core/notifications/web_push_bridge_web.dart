import 'dart:convert';
import 'dart:js_interop';
import 'web_push_bridge.dart';

@JS('ispWebPush')
external _IspWebPushJs? get _ispWebPush;

extension type _IspWebPushJs(JSObject _) implements JSObject {
  external JSPromise<JSString> getStatus();
  external JSPromise<JSString> subscribe(JSString vapidPublicKey);
  external JSPromise<JSString> unsubscribe();
}

class _BrowserWebPushBridge implements WebPushBridge {
  const _BrowserWebPushBridge();

  @override
  Future<WebPushStatus> getStatus() async {
    final js = _ispWebPush;
    if (js == null) return const WebPushStatus();
    try {
      final raw = (await js.getStatus().toDart).toDart;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return WebPushStatus.fromJson(decoded);
    } catch (_) {
      return const WebPushStatus();
    }
  }

  @override
  Future<WebPushSubscribeResult> subscribe(String vapidPublicKey) async {
    final js = _ispWebPush;
    if (js == null) {
      return const WebPushSubscribeResult(error: 'unsupported');
    }
    try {
      final raw = (await js.subscribe(vapidPublicKey.toJS).toDart).toDart;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return WebPushSubscribeResult.fromJson(decoded);
    } catch (e) {
      return WebPushSubscribeResult(error: e.toString());
    }
  }

  @override
  Future<String?> unsubscribe() async {
    final js = _ispWebPush;
    if (js == null) return null;
    try {
      final raw = (await js.unsubscribe().toDart).toDart;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded['endpoint'] as String?;
    } catch (_) {
      return null;
    }
  }
}

WebPushBridge createWebPushBridgeImpl() => const _BrowserWebPushBridge();
