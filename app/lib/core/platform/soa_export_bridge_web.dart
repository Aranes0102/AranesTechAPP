import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<bool> exportSoaBytesWeb({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) async {
  final blob = web.Blob(
    <JSUint8Array>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.download = fileName;
  anchor.target = '_blank';
  anchor.style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  Future<void>.delayed(
    const Duration(seconds: 10),
    () => web.URL.revokeObjectURL(url),
  );
  return true;
}

Future<String?> pickSoaLogoDataUrlWeb() async {
  final completer = Completer<String?>();
  final input = web.document.createElement('input') as web.HTMLInputElement
    ..type = 'file'
    ..accept = 'image/png,image/jpeg,image/webp'
    ..style.display = 'none';

  void cleanup() {
    input.remove();
  }

  input.addEventListener(
    'change',
    ((web.Event _) {
      final files = input.files;
      if (files == null || files.length == 0) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final file = files.item(0);
      if (file == null) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final reader = web.FileReader();
      reader.addEventListener(
        'load',
        ((web.Event _) {
          final rawResult = reader.result;
          final dataUrl = rawResult != null ? (rawResult as JSString).toDart : '';
          if (dataUrl.isEmpty) {
            cleanup();
            if (!completer.isCompleted) completer.complete(null);
            return;
          }
          final img = web.HTMLImageElement();
          img.addEventListener(
            'load',
            ((web.Event _) {
              try {
                const maxSide = 256;
                final w = img.naturalWidth;
                final h = img.naturalHeight;
                final scale = w > h ? maxSide / w : maxSide / h;
                final outW = (scale < 1 ? w * scale : w).round().clamp(1, maxSide);
                final outH = (scale < 1 ? h * scale : h).round().clamp(1, maxSide);
                final canvas = web.document.createElement('canvas') as web.HTMLCanvasElement
                  ..width = outW
                  ..height = outH;
                final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
                ctx?.drawImage(img, 0, 0, outW, outH);
                var result = canvas.toDataURL('image/png');
                if (result.length > 200000) {
                  result = canvas.toDataURL('image/jpeg', 0.85.toJS);
                }
                cleanup();
                if (!completer.isCompleted) completer.complete(result);
              } catch (_) {
                cleanup();
                if (!completer.isCompleted) completer.complete(null);
              }
            }).toJS,
          );
          img.addEventListener(
            'error',
            ((web.Event _) {
              cleanup();
              if (!completer.isCompleted) completer.complete(null);
            }).toJS,
          );
          img.src = dataUrl;
        }).toJS,
      );
      reader.addEventListener(
        'error',
        ((web.Event _) {
          cleanup();
          if (!completer.isCompleted) completer.complete(null);
        }).toJS,
      );
      reader.readAsDataURL(file);
    }).toJS,
  );

  web.document.body?.appendChild(input);
  input.click();
  return completer.future.timeout(
    const Duration(minutes: 2),
    onTimeout: () {
      cleanup();
      return null;
    },
  );
}
