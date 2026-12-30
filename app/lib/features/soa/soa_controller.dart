import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/isp_api.dart';
import '../../core/models/soa_models.dart';
import '../../core/printer/thermal_printer_service.dart';

class SoaSettingsState {
  const SoaSettingsState({
    this.settings = const SoaSettings(),
    this.printer = const PrinterConfig(),
    this.canEdit = false,
    this.loading = false,
    this.saving = false,
    this.error,
  });

  final SoaSettings settings;
  final PrinterConfig printer;
  final bool canEdit;
  final bool loading;
  final bool saving;
  final String? error;

  SoaSettingsState copyWith({
    SoaSettings? settings,
    PrinterConfig? printer,
    bool? canEdit,
    bool? loading,
    bool? saving,
    String? error,
    bool clearError = false,
  }) =>
      SoaSettingsState(
        settings: settings ?? this.settings,
        printer: printer ?? this.printer,
        canEdit: canEdit ?? this.canEdit,
        loading: loading ?? this.loading,
        saving: saving ?? this.saving,
        error: clearError ? null : (error ?? this.error),
      );
}

class SoaSettingsController extends Notifier<SoaSettingsState> {
  @override
  SoaSettingsState build() => const SoaSettingsState();

  IspApi get _api => ref.read(ispApiProvider);
  ThermalPrinterService get _printer => ref.read(thermalPrinterServiceProvider);

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final printerCfg = await _printer.loadConfig();
      final res = await _api.getSoaSettings();
      state = state.copyWith(
        settings: res.settings,
        canEdit: res.canEdit,
        printer: printerCfg,
        loading: false,
        clearError: true,
      );
    } on IspApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: 'Hindi ma-load ang SOA settings.',
      );
    }
  }

  Future<void> saveSettings(SoaSettings next) async {
    state = state.copyWith(saving: true, clearError: true);
    try {
      final saved = await _api.saveSoaSettings(next);
      state = state.copyWith(settings: saved, saving: false, clearError: true);
    } on IspApiException catch (e) {
      state = state.copyWith(saving: false, error: e.message);
      rethrow;
    } catch (_) {
      state = state.copyWith(
        saving: false,
        error: 'Hindi ma-save ang SOA settings.',
      );
      rethrow;
    }
  }

  Future<void> savePrinter(PrinterConfig cfg) async {
    await _printer.saveConfig(cfg);
    state = state.copyWith(printer: cfg);
  }

  Future<List<PairedBluetoothPrinter>> getPairedPrinters() =>
      _printer.getPairedPrinters();

  Future<String?> pickLogoDataUrl() => _printer.pickLogoDataUrl();

  Future<void> sendTestEmail({
    required String email,
    required String serviceType,
  }) =>
      _api.sendSoaTestEmail(email: email, serviceType: serviceType);

  Future<void> testPrintBluetooth(String serviceType) async {
    final cfg = state.printer;
    if (!cfg.hasPrinter) {
      throw const IspApiException('Pumili muna ng paired Bluetooth printer.');
    }
    if (cfg.mode == 'image') {
      final png = await _api.fetchSoaPreviewThermalPngBytes(serviceType);
      await _printer.printImage(address: cfg.address, pngBytes: png);
    } else {
      final lines = await _api.fetchSoaPreviewThermalLines(serviceType);
      await _printer.printLines(address: cfg.address, lines: lines);
    }
  }

  Future<void> sharePreviewThermal(String serviceType) async {
    final png = await _api.fetchSoaPreviewThermalPngBytes(serviceType);
    await _printer.shareOrDownloadFile(
      bytes: png,
      fileName: 'SOA-preview-$serviceType-58mm.png',
      mimeType: 'image/png',
      title: 'Print / Share 58mm SOA (Fun Print)',
    );
  }

  Future<Uint8List> fetchPreviewThermalPng(String serviceType) =>
      _api.fetchSoaPreviewThermalPngBytes(serviceType);
}

final soaSettingsControllerProvider =
    NotifierProvider<SoaSettingsController, SoaSettingsState>(
        SoaSettingsController.new);

class SoaHistoryState {
  const SoaHistoryState({
    this.items = const [],
    this.loading = false,
    this.error,
    this.serviceFilter = 'all',
  });

  final List<SoaRecord> items;
  final bool loading;
  final String? error;
  final String serviceFilter;

  SoaHistoryState copyWith({
    List<SoaRecord>? items,
    bool? loading,
    String? error,
    bool clearError = false,
    String? serviceFilter,
  }) =>
      SoaHistoryState(
        items: items ?? this.items,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        serviceFilter: serviceFilter ?? this.serviceFilter,
      );
}

class SoaHistoryController extends Notifier<SoaHistoryState> {
  @override
  SoaHistoryState build() => const SoaHistoryState();

  IspApi get _api => ref.read(ispApiProvider);
  ThermalPrinterService get _printer => ref.read(thermalPrinterServiceProvider);

  Future<void> load({String query = ''}) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final list = await _api.getSoaRecords(
        serviceType: state.serviceFilter,
        query: query,
      );
      state = state.copyWith(items: list, loading: false, clearError: true);
    } on IspApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: 'Hindi ma-load ang SOA history.',
      );
    }
  }

  void setFilter(String filter, {String query = ''}) {
    state = state.copyWith(serviceFilter: filter);
    load(query: query);
  }

  Future<SoaRecord> resendEmail(String recordId, {String? email}) async {
    final updated = await _api.resendSoaEmail(recordId, email: email);
    state = state.copyWith(
      items: [
        for (final it in state.items) if (it.id == updated.id) updated else it,
      ],
    );
    return updated;
  }

  Future<void> printBluetooth(SoaRecord record) async {
    final cfg = await _printer.loadConfig();
    if (!cfg.hasPrinter) {
      throw const IspApiException(
        'Walang napiling Bluetooth printer. Pumunta sa SOA Format & Printer Settings.',
      );
    }
    if (cfg.mode == 'image') {
      final png = await _api.fetchSoaThermalPngBytes(record.id);
      await _printer.printImage(address: cfg.address, pngBytes: png);
    } else {
      final lines = await _api.fetchSoaThermalLines(record.id);
      await _printer.printLines(address: cfg.address, lines: lines);
    }
  }

  Future<void> shareThermalPng(SoaRecord record) async {
    final png = await _api.fetchSoaThermalPngBytes(record.id);
    await _printer.shareOrDownloadFile(
      bytes: png,
      fileName: '${record.soaNo}-58mm.png',
      mimeType: 'image/png',
      title: 'Print 58mm (${record.soaNo})',
    );
  }

  Future<void> sharePdf(SoaRecord record) async {
    final pdf = await _api.fetchSoaPdfBytes(record.id);
    await _printer.shareOrDownloadFile(
      bytes: pdf,
      fileName: '${record.soaNo}.pdf',
      mimeType: 'application/pdf',
      title: 'Share ${record.soaNo}.pdf',
    );
  }

  Future<SoaRecord> ensureForPayment(String paymentId) =>
      _api.ensureSoaForPayment(paymentId);
}

final soaHistoryControllerProvider =
    NotifierProvider<SoaHistoryController, SoaHistoryState>(
        SoaHistoryController.new);
