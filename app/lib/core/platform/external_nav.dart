import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'external_nav_stub.dart'
    if (dart.library.js_interop) 'external_nav_web.dart';

const _navChannel = MethodChannel('com.aranestech.isp_app/navigation');

Future<bool> openGoogleMapsNavigation({
  required double lat,
  required double lng,
  String label = '',
}) async {
  final webUrl =
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving';
  if (kIsWeb) {
    return openExternalBrowserUrl(webUrl);
  }
  try {
    final ok = await _navChannel.invokeMethod<bool>('openGoogleMaps', {
      'lat': lat,
      'lng': lng,
      'label': label,
    });
    return ok ?? false;
  } catch (_) {
    return false;
  }
}
