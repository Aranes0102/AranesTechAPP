import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

Stream<double> deviceCompassStream() {
  final controller = StreamController<double>.broadcast();
  JSFunction? handler;

  void onEvent(web.Event event) {
    final oe = event as web.DeviceOrientationEvent;
    final alpha = oe.alpha;
    if (alpha != null) {
      final heading = (360 - alpha) % 360;
      controller.add(heading);
    }
  }

  controller.onListen = () {
    handler = onEvent.toJS;
    web.window.addEventListener('deviceorientation', handler);
  };
  controller.onCancel = () {
    if (handler != null) {
      web.window.removeEventListener('deviceorientation', handler);
      handler = null;
    }
  };
  return controller.stream;
}
