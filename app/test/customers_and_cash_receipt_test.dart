import 'dart:typed_data';

import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/customer_models.dart';
import 'package:aranestech_isp_app/core/models/isp_dashboard_models.dart';
import 'package:aranestech_isp_app/core/models/soa_models.dart';
import 'package:aranestech_isp_app/core/printer/thermal_printer_service.dart';
import 'package:aranestech_isp_app/features/customers/customers_screen.dart';
import 'package:aranestech_isp_app/features/soa/cash_receipt_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeCustomersApi extends IspApi {
  _FakeCustomersApi() : super(baseUrl: 'https://test.local');

  bool created = false;
  Map<String, dynamic>? updatedPayload;
  String? updatedUsername;

  @override
  Future<({List<SavedRouter> routers, String? lastId})> getSavedRouters() async => (
        routers: const [
          SavedRouter(id: 'r1', label: 'Main Router', host: '10.0.0.1', port: 8728, user: 'api'),
        ],
        lastId: 'r1',
      );

  @override
  Future<List<CustomerAccount>> getCustomers() async => const [
        CustomerAccount(
          id: 'c1',
          username: 'juan_ppp',
          fullName: 'Juan Dela Cruz',
          customerType: 'pppoe',
          routerId: 'r1',
          routerLabel: 'Main Router',
          linkRef: 'juan',
          email: 'juan@example.com',
          amount: '1299',
          schedule: '15',
          nextDue: '2027-01-15',
        ),
        CustomerAccount(
          id: 'c2',
          username: 'maria_ipoe',
          fullName: 'Maria Santos',
          customerType: 'ipoe',
          routerId: 'r1',
          routerLabel: 'Main Router',
          linkRef: 'AA:BB:CC:DD:EE:01',
          email: '',
          amount: '999',
          schedule: '20',
        ),
      ];

  @override
  Future<List<CustomerLinkChoice>> getCustomerLinkChoices({
    required String routerId,
    required String type,
  }) async =>
      const [];

  @override
  Future<void> createCustomer(Map<String, dynamic> payload) async {
    created = true;
  }

  @override
  Future<void> updateCustomer(
    String username,
    Map<String, dynamic> payload,
  ) async {
    updatedUsername = username;
    updatedPayload = payload;
  }

  @override
  Future<List<ThermalPrintLine>> fetchSoaThermalLines(String recordId) async =>
      const [ThermalPrintLine(text: 'CASH RECEIPT', align: 'center', bold: true)];
}

class _FakePrinter extends ThermalPrinterService {
  bool printed = false;

  @override
  Future<PrinterConfig> loadConfig() async => const PrinterConfig(
        address: '11:22:33:44:55:66',
        name: 'P210-BT',
        mode: 'text',
      );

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
  test('CustomerAccount parses PPPoE/IPoE/Vendo fields cleanly', () {
    final c = CustomerAccount.fromJson({
      'id': 'u1',
      'username': 'maria',
      'fullName': 'Maria',
      'customerType': 'ipoe',
      'routerId': 'r1',
      'email': 'maria@example.com',
      'amount': '999',
      'schedule': '15',
    });
    expect(c.isMonthly, isTrue);
    expect(c.hasEmail, isTrue);
    expect(c.numericAmount, 999);
  });

  testWidgets('CustomersScreen filters No Email and edits customer email',
      (tester) async {
    final api = _FakeCustomersApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ispApiProvider.overrideWithValue(api)],
        child: const MaterialApp(home: CustomersScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Juan Dela Cruz'), findsOneWidget);
    expect(find.text('Maria Santos'), findsOneWidget);

    await tester.tap(find.text('No Email (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Juan Dela Cruz'), findsNothing);
    expect(find.text('Maria Santos'), findsOneWidget);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email (for SOA PDF)'),
      'maria.new@example.com',
    );
    final sheetScroll = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Save Changes'),
      250,
      scrollable: sheetScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(api.updatedUsername, 'maria_ipoe');
    expect(api.updatedPayload?['email'], 'maria.new@example.com');
  });

  testWidgets('CashReceiptSheet prints 58mm thermal receipt via Bluetooth',
      (tester) async {
    final api = _FakeCustomersApi();
    final printer = _FakePrinter();
    const rec = SoaRecord(
      id: 'soa-1',
      soaNo: 'SOA-20261230-0099',
      serviceType: 'pppoe',
      customerUsername: 'juan',
      customerName: 'Juan Dela Cruz',
      amount: 1299,
      method: 'cash',
      nextDue: '2027-01-30',
      emailStatus: 'skipped_disabled',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ispApiProvider.overrideWithValue(api),
          thermalPrinterServiceProvider.overrideWithValue(printer),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (ctx, ref, _) => Center(
                child: ElevatedButton(
                  onPressed: () => showCashReceiptSheet(ctx, ref, rec),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Payment Recorded!'), findsOneWidget);
    expect(find.text('SOA-20261230-0099'), findsOneWidget);
    await tester.tap(find.text('Print 58mm (Bluetooth)'));
    await tester.pumpAndSettle();
    expect(printer.printed, isTrue);
  });
}
