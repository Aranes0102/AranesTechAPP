import 'package:web/web.dart' as web;

bool openExternalBrowserUrl(String url) {
  final clean = url.trim();
  if (clean.isEmpty) return false;
  final opened = web.window.open(clean, '_blank');
  if (opened == null) {
    web.window.location.href = clean;
  }
  return true;
}
