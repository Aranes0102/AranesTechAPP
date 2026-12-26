import 'package:aranestech_isp_app/core/location/routing_service.dart';
import 'package:aranestech_isp_app/core/models/isp_user.dart';
import 'package:aranestech_isp_app/core/models/map_models.dart';
import 'package:aranestech_isp_app/core/storage/offline_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('IspUser permissions (2A split)', () {
    test('admin has all permissions', () {
      const admin = IspUser(
        id: '1',
        username: 'admin',
        fullName: 'Boss',
        role: 'admin',
      );
      expect(admin.isAdmin, isTrue);
      expect(admin.canViewMap, isTrue);
      expect(admin.canPinGps, isTrue);
      expect(admin.canLogHarvest, isTrue);
      expect(admin.canViewRouters, isTrue);
      expect(admin.canViewJuanfi, isTrue);
      expect(admin.canViewClients, isTrue);
    });

    test('staff with taskmap+schedule can view map & pin GPS, NOT log harvest', () {
      const staff = IspUser(
        id: '2',
        username: 'crew1',
        fullName: 'Crew One',
        role: 'staff',
        owner: 'admin',
        privileges: ['taskmap', 'schedule'],
      );
      expect(staff.isAdmin, isFalse);
      expect(staff.canViewMap, isTrue);
      expect(staff.canPinGps, isTrue);
      expect(staff.canLogHarvest, isFalse);
      expect(staff.canViewRouters, isFalse);
      expect(staff.canViewJuanfi, isFalse);
      expect(staff.canViewClients, isFalse);
    });

    test('staff with harvest & status privileges gets harvest + routers', () {
      const staff = IspUser(
        id: '3',
        username: 'crew2',
        fullName: 'Crew Two',
        role: 'staff',
        owner: 'admin',
        privileges: ['harvest', 'status'],
      );
      expect(staff.canLogHarvest, isTrue);
      expect(staff.canPinGps, isTrue);
      expect(staff.canViewRouters, isTrue);
      expect(staff.canViewJuanfi, isFalse);
    });
  });

  group('parseMapCoord & Vendo status classifier', () {
    test('parses valid coordinates and rejects invalid inputs', () {
      final c = parseMapCoord(' 13.659455 , 123.49889 ');
      expect(c, isNotNull);
      expect(c!.lat, closeTo(13.659455, 1e-6));
      expect(c.lng, closeTo(123.49889, 1e-6));
      expect(parseMapCoord(''), isNull);
      expect(parseMapCoord('95,123'), isNull);
      expect(parseMapCoord('abc,def'), isNull);
    });

    test('classifies doneToday, due, upcoming, scheduled', () {
      expect(
        classifyVendoStatus(
          lastHarvestAt: '2026-12-27T01:00:00Z',
          nextHarvest: '2027-01-10',
          harvestOverdue: false,
          todayYmd: '2026-12-27',
        ),
        VendoPinStatus.doneToday,
      );
      expect(
        classifyVendoStatus(
          lastHarvestAt: '',
          nextHarvest: '2026-12-27',
          harvestOverdue: false,
          todayYmd: '2026-12-27',
        ),
        VendoPinStatus.due,
      );
      expect(
        classifyVendoStatus(
          lastHarvestAt: '',
          nextHarvest: '2026-12-29',
          harvestOverdue: false,
          todayYmd: '2026-12-27',
        ),
        VendoPinStatus.upcoming,
      );
      expect(
        classifyVendoStatus(
          lastHarvestAt: '',
          nextHarvest: '2027-01-05',
          harvestOverdue: false,
          todayYmd: '2026-12-27',
        ),
        VendoPinStatus.scheduled,
      );
    });
  });

  group('ScheduleTask & StaffGpsPing parsing', () {
    test('parses all 4 schedule task kinds including trabaho job fields', () {
      final job = ScheduleTask.fromJson({
        'kind': 'trabaho',
        'date': '2026-12-27',
        'overdue': true,
        'username': 'crew1',
        'fullName': 'Crew One',
        'link': 'Vendo Marmol',
        'detail': 'Palit coinslot',
        'mapCoord': '13.396,123.461',
        'jobId': 'j-100',
        'jobKind': 'repair',
        'jobUnit': 'Vendo Marmol',
      });
      expect(job.isJob, isTrue);
      expect(job.displayTitle, 'Repair · Vendo Marmol');
      expect(job.coord, isNotNull);
      expect(job.uniqueKey, 'trabaho:j-100');

      final harvest = ScheduleTask.fromJson({
        'kind': 'harvest',
        'date': '2026-12-28',
        'overdue': false,
        'username': 'v1',
        'fullName': 'Vendo One',
        'lockCode': '4455',
      });
      expect(harvest.isHarvest, isTrue);
      expect(harvest.kindLabel, 'Harvest');

      final billing = ScheduleTask.fromJson({
        'kind': 'billing',
        'date': '2026-12-30',
        'username': 'pppoe1',
        'fullName': 'Juan',
        'amount': '999',
        'dueTotal': 999,
      });
      expect(billing.kindLabel, 'Billing');

      final unbind = ScheduleTask.fromJson({
        'kind': 'unbind',
        'date': '2026-12-29',
        'username': 'ipoe1',
        'fullName': 'Maria',
      });
      expect(unbind.kindLabel, 'Unbind');
    });

    test('parses StaffGpsPing routePoints and flags', () {
      final p = StaffGpsPing.fromJson({
        'username': 'crew1',
        'fullName': 'Crew One',
        'role': 'staff',
        'lat': 13.4,
        'lng': 123.45,
        'stale': true,
        'targetLabel': 'Vendo Marmol',
        'destinationLat': 13.42,
        'destinationLng': 123.47,
        'routePoints': [
          [13.4, 123.45],
          [13.42, 123.47],
        ],
      });
      expect(p.stale, isTrue);
      expect(p.hasDestination, isTrue);
      expect(p.routePoints, hasLength(2));
    });
  });

  group('OfflineCache & routing helpers', () {
    test('OfflineCache round-trips snapshot isolated per username', () async {
      final cache = OfflineCache(store: InMemoryCacheStore());
      await cache.saveSnapshot(
        username: 'admin',
        vendos: const [
          HarvestVendo(username: 'v1', fullName: 'Vendo 1', lockCode: '1234'),
        ],
        tasks: const [
          ScheduleTask(
            kind: 'trabaho',
            date: '2026-12-27',
            overdue: false,
            username: 'crew1',
            fullName: 'Crew 1',
            jobId: 'j1',
            jobKind: 'install',
          ),
        ],
        netmapNodes: const [
          NetMapNode(id: 'n1', name: 'Marmol', type: 'piso', lat: 13.39, lng: 123.46),
        ],
      );
      final loaded = await cache.loadSnapshot('admin');
      expect(loaded.vendos.single.lockCode, '1234');
      expect(loaded.tasks.single.jobId, 'j1');
      expect(loaded.netmapNodes.single.name, 'Marmol');

      final other = await cache.loadSnapshot('staff2');
      expect(other.hasAny, isFalse);
    });

    test('simplifyRouteForPing caps output length and keeps endpoints', () {
      final pts = List.generate(
        200,
        (i) => LatLng(13.0 + i * 0.001, 123.0 + i * 0.001),
      );
      final simplified = simplifyRouteForPing(pts, maxPoints: 50);
      expect(simplified, hasLength(50));
      expect(simplified.first, [13.0, 123.0]);
      expect(simplified.last[0], closeTo(13.199, 1e-4));
    });
  });
}
