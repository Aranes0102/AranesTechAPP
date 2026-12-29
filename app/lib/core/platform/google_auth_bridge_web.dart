import 'package:web/web.dart' as web;

({String? code, String? error}) consumeWebGoogleCallback() {
  final uri = Uri.base;
  final code = uri.queryParameters['google_code'];
  final error = uri.queryParameters['google_error'];
  if ((code == null || code.isEmpty) && (error == null || error.isEmpty)) {
    return (code: null, error: null);
  }
  final nextParams = Map<String, String>.from(uri.queryParameters)
    ..remove('google_code')
    ..remove('google_error');
  final cleanUri = uri.replace(
    queryParameters: nextParams.isEmpty ? null : nextParams,
  );
  web.window.history.replaceState(null, '', cleanUri.toString());
  return (
    code: (code != null && code.isNotEmpty) ? code : null,
    error: (error != null && error.isNotEmpty) ? error : null,
  );
}

bool navigateWebToUrl(String url) {
  final clean = url.trim();
  if (clean.isEmpty) return false;
  web.window.location.href = clean;
  return true;
}
