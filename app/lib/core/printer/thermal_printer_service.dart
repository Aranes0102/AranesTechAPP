import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/soa_models.dart';
import '../platform/soa_export_bridge.dart';

const _printerChannel = MethodChannel('com.aranestech.isp_app/printer');

class ThermalPrinterService {
  ThermalPrinterService({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _addrKey = 'aranestech_bt_printer_addr';
  static const _nameKey = 'aranestech_bt_printer_name';
  static const _modeKey = 'aranestech_bt_printer_mode';

  final FlutterSecureStorage _storage;

  Future<PrinterConfig> loadConfig() async {
    try {
      final addr = await _storage.read(key: _addrKey) ?? '';
      final name = await _storage.read(key: _nameKey) ?? '';
      final mode = await _storage.read(key: _modeKey) ?? 'text';
      return PrinterConfig(
        address: addr,
        name: name,
        mode: mode == 'image' ? 'image' : 'text',
      );
    } catch (_) {
      return const PrinterConfig();
    }
  }

  Future<void> saveConfig(PrinterConfig cfg) async {
    try {
      await _storage.write(key: _addrKey, value: cfg.address);
      await _storage.write(key: _nameKey, value: cfg.name);
      await _storage.write(key: _modeKey, value: cfg.mode);
    } catch (_) {}
  }

  Future<List<PairedBluetoothPrinter>> getPairedPrinters() async {
    if (kIsWeb) return const [];
    final raw = await _printerChannel.invokeMethod<List<dynamic>>(
      'getPairedPrinters',
    );
    if (raw == null) return const [];
    return raw
        .whereType<Map>()
        .map((m) => PairedBluetoothPrinter(
              name: (m['name'] ?? 'Printer').toString(),
              address: (m['address'] ?? '').toString(),
            ))
        .where((p) => p.address.isNotEmpty)
        .toList();
  }

  Future<void> printLines({
    required String address,
    required List<ThermalPrintLine> lines,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError(
        'Direct Bluetooth printing is available on the Android APK. Gamitin ang Fun Print / 58mm download sa browser.',
      );
    }
    await _printerChannel.invokeMethod<bool>('printText', {
      'address': address,
      'lines': lines.map((l) => l.toMap()).toList(),
    });
  }

  Future<void> printImage({
    required String address,
    required Uint8List pngBytes,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError(
        'Direct Bluetooth printing is available on the Android APK.',
      );
    }
    await _printerChannel.invokeMethod<bool>('printImage', {
      'address': address,
      'bytes': pngBytes,
    });
  }

  Future<bool> shareOrDownloadFile({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    String title = 'Share SOA',
  }) async {
    if (kIsWeb) {
      return exportSoaBytesWeb(
        bytes: bytes,
        fileName: fileName,
        mimeType: mimeType,
      );
    }
    final ok = await _printerChannel.invokeMethod<bool>('shareFile', {
      'bytes': bytes,
      'fileName': fileName,
      'mimeType': mimeType,
      'title': title,
    });
    return ok ?? false;
  }

  Future<String?> pickLogoDataUrl() async {
    if (kIsWeb) {
      return pickSoaLogoDataUrlWeb();
    }
    return _printerChannel.invokeMethod<String>('pickLogoImage');
  }
}

final thermalPrinterServiceProvider = Provider<ThermalPrinterService>(
  (ref) => ThermalPrinterService(),
);
