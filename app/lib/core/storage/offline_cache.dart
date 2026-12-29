import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/map_models.dart';

abstract class CacheStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

class InMemoryCacheStore implements CacheStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _data.remove(key);
  }
}

class SecureCacheStore implements CacheStore {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Map<String, String> _memory = {};

  @override
  Future<String?> read(String key) async {
    if (_memory.containsKey(key)) return _memory[key];
    try {
      final v = await _storage.read(key: key);
      if (v != null) _memory[key] = v;
      return v;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    _memory[key] = value;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }

  @override
  Future<void> remove(String key) async {
    _memory.remove(key);
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }
}

class CachedMapSnapshot {
  const CachedMapSnapshot({
    this.vendos = const [],
    this.tasks = const [],
    this.netmapNodes = const [],
    this.netmapLinks = const {},
    this.netmapRoles = const {},
    this.savedAtIso = '',
  });

  final List<HarvestVendo> vendos;
  final List<ScheduleTask> tasks;
  final List<NetMapNode> netmapNodes;
  final Map<String, String> netmapLinks;
  final Map<String, String> netmapRoles;
  final String savedAtIso;

  bool get hasAny => vendos.isNotEmpty || tasks.isNotEmpty || netmapNodes.isNotEmpty;
}

class OfflineCache {
  OfflineCache({CacheStore? store}) : _store = store ?? SecureCacheStore();

  final CacheStore _store;

  String _key(String username) => 'isp_map_cache_${username.trim().toLowerCase()}';

  Future<void> saveSnapshot({
    required String username,
    required List<HarvestVendo> vendos,
    required List<ScheduleTask> tasks,
    required List<NetMapNode> netmapNodes,
    Map<String, String> netmapLinks = const {},
    Map<String, String> netmapRoles = const {},
  }) async {
    final payload = {
      'savedAt': DateTime.now().toUtc().toIso8601String(),
      'vendos': vendos.map((v) => v.toJson()).toList(),
      'tasks': tasks.map((t) => t.toJson()).toList(),
      'netmapNodes': netmapNodes.map((n) => n.toJson()).toList(),
      'netmapLinks': netmapLinks,
      'netmapRoles': netmapRoles,
    };
    await _store.write(_key(username), jsonEncode(payload));
  }

  Future<CachedMapSnapshot> loadSnapshot(String username) async {
    final raw = await _store.read(_key(username));
    if (raw == null || raw.isEmpty) return const CachedMapSnapshot();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final vendos = (map['vendos'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => HarvestVendo.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      final tasks = (map['tasks'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => ScheduleTask.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      final nodes = (map['netmapNodes'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => NetMapNode.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      final links = <String, String>{};
      final rawLinks = map['netmapLinks'];
      if (rawLinks is Map) {
        rawLinks.forEach((k, v) {
          if (v != null) links[k.toString()] = v.toString();
        });
      }
      final roles = <String, String>{};
      final rawRoles = map['netmapRoles'];
      if (rawRoles is Map) {
        rawRoles.forEach((k, v) {
          if (v != null) roles[k.toString()] = v.toString();
        });
      }
      return CachedMapSnapshot(
        vendos: vendos,
        tasks: tasks,
        netmapNodes: nodes,
        netmapLinks: links,
        netmapRoles: roles,
        savedAtIso: (map['savedAt'] ?? '').toString(),
      );
    } catch (_) {
      return const CachedMapSnapshot();
    }
  }

  Future<void> clearForUser(String username) => _store.remove(_key(username));
}

final offlineCacheProvider = Provider<OfflineCache>((ref) => OfflineCache());
