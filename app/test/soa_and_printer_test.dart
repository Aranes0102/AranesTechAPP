import 'dart:typed_data';

import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/soa_models.dart';
import 'package:aranestech_isp_app/core/printer/thermal_printer_service.dart';
import 'package:aranestech_isp_app/features/soa/soa_history_screen.dart';
import 'package:aranestech_isp_app/features/soa/soa_settings_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSoaApi extends IspApi {
  _FakeSoaApi() : super(baseUrl: 'https://test.local');

  SoaSettings saved = const SoaSettings(
    ispName: 'FiberTest ISP',
    contact: '09171112222',
    vpnTemplate: SoaServiceTemplate(
      subject: 'VPN Ack {{soaNo}}',
      thankYou: 'Thanks {{customerName}} +{{creditsAdded}} cr',
    ),
  );
  bool saveCalled = false;
  bool resendCalled = false;
  String lastFilter = 'all';

  @override
  Future<({SoaSettings settings, bool canEdit, bool isSuperAdmin})>
      getSoaSettings() async =>
          (settings: saved, canEdit: true, isSuperAdmin: true);

  @override
  Future<SoaSettings> saveSoaSettings(SoaSettings settings) async {
    saveCalled = true;
    saved = settings;
    return settings;
  }

  @override
  Future<List<SoaRecord>> getSoaRecords({
    String serviceType = 'all',
    String query = '',
  }) async {
    lastFilter = serviceType;
    final all = const [
      SoaRecord(
        id: 'r1',
        soaNo: 'SOA-20261230-0001',
        serviceType: 'pppoe',
        customerUsername: 'juan',
        customerName: 'Juan Dela Cruz',
        customerEmail: 'juan@example.com',
        amount: 1299,
        emailStatus: 'sent',
      ),
      SoaRecord(
        id: 'r2',
        soaNo: 'SOA-20261230-0002',
        serviceType: 'vpn',
        customerUsername: 'vpn1',
        customerName: 'VPN Operator',
        customerEmail: 'vpn@example.com',
        amount: 100,
        creditsAdded: 1500,
        creditsBalance: 1620,
        daysLeft: '270',
        emailStatus: 'sent',
      ),
    ];
    if (serviceType == 'all') return all;
    return all.where((r) => r.serviceType == serviceType).toList();
  }

  @override
  Future<SoaRecord> resendSoaEmail(String recordId, {String? email}) async {
    resendCalled = true;
    return SoaRecord(
      id: recordId,
      soaNo: 'SOA-20261230-0002',
      serviceType: 'vpn',
      customerUsername: 'vpn1',
      customerName: 'VPN Operator',
      customerEmail: email ?? 'vpn@example.com',
      amount: 100,
      emailStatus: 'sent',
    );
  }

  @override
  Future<List<ThermalPrintLine>> fetchSoaThermalLines(String recordId) async =>
      const [ThermalPrintLine(text: 'SOA TEST', align: 'center', bold: true)];
}

class _FakePrinterService extends ThermalPrinterService {
  bool printed = false;

  @override
  Future<PrinterConfig> loadConfig() async => const PrinterConfig(
        address: 'AA:BB:CC:DD:EE:FF',
        name: 'P210-BT',
        mode: 'text',
      );

  @override
  Future<void> saveConfig(PrinterConfig cfg) async {}

  @override
  Future<void> printLines({
    required String address,
    required List<ThermalPrintLine> lines,
  }) async {
    printed = true;
  }

  @override
  Future<bool> shareOrDownloadFile({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    String title = 'Share SOA',
  }) async =>
      true;
}

void main() {
  test('SoaSettings and SoaRecord round-trip JSON cleanly', () {
    final s = SoaSettings.fromJson({
      'ispName': 'AranesTech',
      'soaPrefix': 'SOA',
      'autoSend': {'gcash': true, 'vpnTopup': true, 'paymongo': false, 'cash': false},
      'templates': {
        'vpn': {'subject': 'Subj', 'thankYou': 'Thanks {{creditsAdded}}'},
      },
    });
    expect(s.toJson()['ispName'], 'AranesTech');
    expect(s.autoSend.vpnTopup, isTrue);
    expect(s.vpnTemplate.thankYou, 'Thanks {{creditsAdded}}');

    final r = SoaRecord.fromJson({
      'id': 'id1',
      'soaNo': 'SOA-20261230-0009',
      'serviceType': 'vpn',
      'customerName': 'Alex',
      'amount': '100',
      'creditsAdded': 1500,
      'creditsBalance': 1620,
      'daysLeft': 270,
      'emailStatus': 'sent',
    });
    expect(r.creditsAdded, 1500);
    expect(r.creditsBalance, 1620);
    expect(r.daysLeft, '270');
  });

  testWidgets('SoaSettingsScreen switches IPoE/PPPoE/VPN tabs and saves',
      (tester) async {
    final api = _FakeSoaApi();
    final printer = _FakePrinterService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ispApiProvider.overrideWithValue(api),
          thermalPrinterServiceProvider.overrideWithValue(printer),
        ],
        child: const MaterialApp(home: SoaSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FiberTest ISP'), findsOneWidget);
    final listScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('VPN'),
      250,
      scrollable: listScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('PPPoE'), findsOneWidget);
    await tester.tap(find.text('VPN'));
    await tester.pumpAndSettle();
    expect(find.text('VPN Ack {{soaNo}}'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Save SOA Settings'),
      300,
      scrollable: listScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save SOA Settings'));
    await tester.pumpAndSettle();
    expect(api.saveCalled, isTrue);
  });

  testWidgets('SoaHistoryScreen filters VPN, prints 58mm BT, and resends email',
      (tester) async {
    final api = _FakeSoaApi();
    final printer = _FakePrinterService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ispApiProvider.overrideWithValue(api),
          thermalPrinterServiceProvider.overrideWithValue(printer),
        ],
        child: const MaterialApp(home: SoaHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SOA-20261230-0001'), findsOneWidget);
    expect(find.text('SOA-20261230-0002'), findsOneWidget);

    await tester.tap(find.text('VPN'));
    await tester.pumpAndSettle();
    expect(api.lastFilter, 'vpn');
    expect(find.text('SOA-20261230-0002'), findsOneWidget);

    await tester.tap(find.text('Print 58mm'));
    await tester.pumpAndSettle();
    expect(printer.printed, isTrue);

    await tester.tap(find.text('Resend'));
    await tester.pumpAndSettle();
    expect(api.resendCalled, isTrue);
  });
}
