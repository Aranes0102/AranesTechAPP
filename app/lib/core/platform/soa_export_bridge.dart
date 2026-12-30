import 'dart:typed_data';

import 'soa_export_bridge_stub.dart'
    if (dart.library.js_interop) 'soa_export_bridge_web.dart' as impl;

Future<bool> exportSoaBytesWeb({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) =>
    impl.exportSoaBytesWeb(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
    );

Future<String?> pickSoaLogoDataUrlWeb() => impl.pickSoaLogoDataUrlWeb();
