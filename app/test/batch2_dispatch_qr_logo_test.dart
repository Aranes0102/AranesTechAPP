import 'dart:convert';
import 'dart:typed_data';

import 'package:aranestech_isp_app/core/api/isp_api.dart';
import 'package:aranestech_isp_app/core/models/isp_user.dart';
import 'package:aranestech_isp_app/core/models/ops_models.dart';
import 'package:aranestech_isp_app/core/models/soa_models.dart';
import 'package:aranestech_isp_app/core/printer/thermal_printer_service.dart';
import 'package:aranestech_isp_app/core/storage/auth_storage.dart';
import 'package:aranestech_isp_app/core/update/app_update_service.dart';
import 'package:aranestech_isp_app/features/auth/auth_controller.dart';
import 'package:aranestech_isp_app/features/ops/assign_job_sheet.dart';
import 'package:aranestech_isp_app/features/ops/qr_payments_screen.dart';
import 'package:aranestech_isp_app/features/soa/soa_settings_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Minimal 1x1 transparent PNG
const _tinyPngDataUrl =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=';

class _FakeBatch2Api extends IspApi {
  _FakeBatch2Api() : super(baseUrl: 'https://test.local');

  String? approvedId;
  String? approvedRef;
  String? rejectedId;
  String? rejectedReason;
  String? createdStaff;
  String? createdUnit;
  String? createdKind;
  SoaSettings? savedSoa;

  @override
  Future<IspUser> me() async => const IspUser(
        id: 'sa1',
        username: 'superadmin',
        fullName: 'Super Admin',
        role: 'super-admin',
      );

  @override
  Future<List<StaffMember>> getStaffList() async => const [
        StaffMember(id: 's1', username: 'crew1', fullName: 'Juan Crew'),
        StaffMember(id: 's2', username: 'crew2', fullName: 'Pedro Crew'),
      ];

  @override
  Future<void> createStaffJob({
    required String staff,
    required String kind,
    required String unit,
    String note = '',
    String? at,
    bool done = false,
  }) async {
    createdStaff = staff;
    createdKind = kind;
    createdUnit = unit;
  }

  @override
  Future<StaffPaySnapshot> getStaffPay({String? week}) async =>
      const StaffPaySnapshot(
        week: '2026-12-28',
        weekEnd: '2027-01-03',
        iAmStaff: false,
        rows: [],
      );

  @override
  Future<({List<AdminQrPayment> items, Map<String, int> counts})>
      getAdminQrPayments({String filter = 'needs_action'}) async => (
            items: const [
              AdminQrPayment(
                id: 'qr-vpn-1',
                username: 'vpn_op',
                userFullName: 'VPN Operator',
                userEmail: 'vpn@example.com',
                purpose: 'vpn_topup',
                label: '1,500 credits',
                expectedAmount: 100,
                status: 'pending_verification',
                extractedRefNo: '900123456789',
                hasReceipt: false,
              ),
              AdminQrPayment(
                id: 'qr-bill-1',
                username: 'cust_1',
                userFullName: 'Home Customer',
                purpose: 'customer_bill',
                label: 'Plan 999',
                expectedAmount: 999,
                status: 'pending_verification',
                extractedRefNo: '800987654321',
                hasReceipt: false,
              ),
            ],
            counts: const {'needs_action': 2},
          );

  @override
  Future<void> approveQrPayment({
    required String orderId,
    required String refNo,
  }) async {
    approvedId = orderId;
    approvedRef = refNo;
  }

  @override
  Future<void> rejectQrPayment({
    required String orderId,
    required String reason,
  }) async {
    rejectedId = orderId;
    rejectedReason = reason;
  }

  @override
  Future<({SoaSettings settings, bool canEdit, bool isSuperAdmin})>
      getSoaSettings() async => (
            settings: const SoaSettings(ispName: 'AranesTech'),
            canEdit: true,
            isSuperAdmin: true,
          );

  @override
  Future<SoaSettings> saveSoaSettings(SoaSettings settings) async {
    savedSoa = settings;
    return settings;
  }
}

class _FakeAppInfo extends AppInfoClient {
  @override
  Future<String?> getInitialAuthLink() async => null;

  @override
  Future<AppVersionInfo> getInstalledVersion() async =>
      const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);

  @override
  Future<bool> openUrl(String url) async => true;
}

class _FakeLogoPrinter extends ThermalPrinterService {
  @override
  Future<PrinterConfig> loadConfig() async => const PrinterConfig();

  @override
  Future<String?> pickLogoDataUrl() async => _tinyPngDataUrl;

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
  test('AdminQrPayment, StaffMember, and IspUser.isSuperAdmin parse cleanly', () {
    const sa = IspUser(
      id: '1',
      username: 'sa',
      fullName: 'Owner',
      role: 'super-admin',
    );
    expect(sa.isSuperAdmin, isTrue);
    expect(sa.isAdmin, isTrue);

    final sm = StaffMember.fromJson({
      'id': 's1',
      'username': 'crew1',
      'fullName': 'Juan',
      'status': 'active',
    });
    expect(sm.displayName, 'Juan (@crew1)');

    final qr = AdminQrPayment.fromJson({
      'id': 'ord1',
      'username': 'vpn1',
      'purpose': 'vpn_topup',
      'expectedAmount': '100',
      'status': 'pending_verification',
      'extractedRefNo': '123456',
    });
    expect(qr.isVpnTopup, isTrue);
    expect(qr.isPending, isTrue);
    expect(qr.purposeLabel, 'VPN TOP-UP');
    expect(qr.expectedAmount, 100);
  });

  testWidgets('QrPaymentsScreen filters VPN Only and approves with prefilled ref #',
      (tester) async {
    final api = _FakeBatch2Api();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ispApiProvider.overrideWithValue(api)],
        child: const MaterialApp(home: QrPaymentsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('VPN Operator'), findsOneWidget);
    expect(find.text('Home Customer'), findsOneWidget);

    await tester.tap(find.text('VPN Only'));
    await tester.pumpAndSettle();
    expect(find.text('Home Customer'), findsNothing);
    expect(find.text('VPN Operator'), findsOneWidget);

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.text('900123456789'), findsOneWidget);
    await tester.tap(find.text('Approve & Credit'));
    await tester.pumpAndSettle();
    expect(api.approvedId, 'qr-vpn-1');
    expect(api.approvedRef, '900123456789');

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
    await tester.pumpAndSettle();
    expect(api.rejectedId, 'qr-vpn-1');
    expect(api.rejectedReason, isNotEmpty);
  });

  testWidgets('AssignJobSheet loads staff and creates job', (tester) async {
    final api = _FakeBatch2Api();
    final storage = AuthStorage(inMemoryOnly: true);
    await storage.saveSession(
      token: 'tok-sa',
      user: const IspUser(
        id: 'sa1',
        username: 'superadmin',
        fullName: 'Super Admin',
        role: 'super-admin',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ispApiProvider.overrideWithValue(api),
          authStorageProvider.overrideWithValue(storage),
          appInfoClientProvider.overrideWithValue(_FakeAppInfo()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (ctx, ref, _) {
                ref.watch(authControllerProvider);
                return Center(
                  child: ElevatedButton(
                    onPressed: () => showAssignJobSheet(ctx, ref),
                    child: const Text('Dispatch'),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dispatch'));
    await tester.pumpAndSettle();

    expect(find.text('Assign Job / Dispatch Staff'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Unit / Customer *'),
      'Vendo San Jose',
    );
    final sheetScroll = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Save Job'),
      200,
      scrollable: sheetScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Job'));
    await tester.pumpAndSettle();
    expect(api.createdStaff, 'crew1');
    expect(api.createdUnit, 'Vendo San Jose');
    expect(api.createdKind, 'install');
  });

  testWidgets('SoaSettingsScreen uploads logo data URL and saves it',
      (tester) async {
    final api = _FakeBatch2Api();
    final printer = _FakeLogoPrinter();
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

    final listScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Upload Logo'),
      200,
      scrollable: listScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload Logo'));
    await tester.pumpAndSettle();
    expect(find.text('Remove'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Save SOA Settings'),
      300,
      scrollable: listScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save SOA Settings'));
    await tester.pumpAndSettle();
    expect(api.savedSoa?.logoDataUrl, _tinyPngDataUrl);
    // Sanity check base64 decodes cleanly
    expect(base64Decode(_tinyPngDataUrl.split(',')[1]).isNotEmpty, isTrue);
  });
}
