import 'package:aranestech_isp_app/core/models/isp_dashboard_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses SavedRouter, RouterStatus, and RouterSummary with MikroTik keys', () {
    final router = SavedRouter.fromJson({
      'id': 'r1',
      'label': 'Main Iriga',
      'host': '10.0.0.1',
      'port': '8728',
      'user': 'api',
    });
    expect(router.displayName, 'Main Iriga');
    expect(router.port, 8728);

    final status = RouterStatus.fromJson({
      'cpu-load': '34',
      'uptime': '5d12h10m',
      'free-memory': '104857600',
      'total-memory': '268435456',
      'version': '7.16',
      'board-name': 'hEX S',
    }, identity: 'AranesTech-Main');
    expect(status.identity, 'AranesTech-Main');
    expect(status.cpuLoad, 34);
    expect(status.memoryUsedFraction, closeTo(0.609, 0.01));
    expect(formatBytes(status.totalMemory), '256.0 MB');

    final summary = RouterSummary.fromJson({
      'hotspot': {
        'active': 18,
        'total': 120,
        'activeOneDayPlus': [{'user': 'a'}, {'user': 'b'}],
      },
      'ppp': {
        'active': 42,
        'total': 48,
        'offline': [{'name': 'u1'}],
      },
    });
    expect(summary.hotspotActive, 18);
    expect(summary.hotspotTotalUsers, 120);
    expect(summary.activeOneDayPlusCount, 2);
    expect(summary.pppActive, 42);
    expect(summary.pppTotalSecrets, 48);
    expect(summary.pppOfflineCount, 1);
  });

  test('parses JuanfiDevice and JuanfiCoins defensively', () {
    final dev = JuanfiDevice.fromJson({
      'routerId': 'r1',
      'routerLabel': 'Main',
      'deviceId': 'd5',
      'name': 'Vendo Marmol',
      'ip': '10.0.0.5',
    });
    expect(dev.key, 'r1:d5');

    final coins = JuanfiCoins.fromJson({
      'totalCoins': '12500',
      'coins': '1450',
      'customers': '23',
      'netOnline': true,
      'version': 'v3.2',
    });
    expect(coins.totalCoins, 12500);
    expect(coins.coins, 1450);
    expect(coins.customers, 23);
    expect(coins.netOnline, isTrue);
  });

  test('parses PPPoE and Hotspot models with string booleans and hyphen keys', () {
    final pppActive = PppActiveSession.fromJson({
      'name': 'juan-home',
      'address': '10.10.0.15',
      'caller-id': 'AA:BB:CC:11:22:33',
      'uptime': '2h5m',
      'service': 'pppoe',
    });
    expect(pppActive.callerId, 'AA:BB:CC:11:22:33');

    final pppSecret = PppSecret.fromJson({
      'name': 'maria-home',
      'profile': '10Mbps',
      'disabled': 'true',
      'last-logged-out': 'dec/26/2026 10:00:00',
    });
    expect(pppSecret.disabled, isTrue);
    expect(pppSecret.lastLoggedOut, contains('2026'));

    final hsActive = HotspotActiveSession.fromJson({
      'user': 'VC-9988',
      'address': '10.0.1.25',
      'mac-address': '11:22:33:44:55:66',
      'limit-uptime': '3h',
      'session-time-left': '1h15m',
      'server': 'hotspot1',
    });
    expect(hsActive.macAddress, '11:22:33:44:55:66');
    expect(hsActive.sessionTimeLeft, '1h15m');

    final binding = HotspotBinding.fromJson({
      'mac': 'AA:11:22:33:44:55',
      'name': 'Pedro IPoE',
      'bound': 'true',
      'permanent': false,
      'maxLimit': '10M/10M',
      'unbindAt': '2027-01-15',
    });
    expect(binding.bound, isTrue);
    expect(binding.maxLimit, '10M/10M');
  });
}
