import 'google_auth_bridge_stub.dart'
    if (dart.library.js_interop) 'google_auth_bridge_web.dart' as impl;

({String? code, String? error}) consumeWebGoogleCallback() =>
    impl.consumeWebGoogleCallback();

bool navigateWebToUrl(String url) => impl.navigateWebToUrl(url);
