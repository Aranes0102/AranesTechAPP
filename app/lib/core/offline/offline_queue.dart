import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../features/auth/auth_controller.dart';
import '../api/isp_api.dart';
import '../storage/offline_cache.dart';

enum OfflineActionKind { harvest, cashPayment, pinCoord }

class OfflineQueueItem {
  const OfflineQueueItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.payload,
    required this.createdAtIso,
    this.attempts = 0,
    this.lastError = '',
  });

  factory OfflineQueueItem.fromJson(Map<String, dynamic> json) {
    final kindStr = (json['kind'] ?? 'harvest').toString();
    final kind = switch (kindStr) {
      'cashPayment' => OfflineActionKind.cashPayment,
      'pinCoord' => OfflineActionKind.pinCoord,
      _ => OfflineActionKind.harvest,
    };
    return OfflineQueueItem(
      id: (json['id'] ?? '').toString(),
      kind: kind,
      title: (json['title'] ?? '').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      payload: json['payload'] is Map
          ? Map<String, dynamic>.from(json['payload'] as Map)
          : const <String, dynamic>{},
      createdAtIso: (json['createdAtIso'] ?? '').toString(),
      attempts: json['attempts'] is num ? (json['attempts'] as num).toInt() : 0,
      lastError: (json['lastError'] ?? '').toString(),
    );
  }

  final String id;
  final OfflineActionKind kind;
  final String title;
  final String subtitle;
  final Map<String, dynamic> payload;
  final String createdAtIso;
  final int attempts;
  final String lastError;

  String get kindLabel => switch (kind) {
        OfflineActionKind.harvest => 'HARVEST',
        OfflineActionKind.cashPayment => 'CASH PAY',
        OfflineActionKind.pinCoord => 'PIN GPS',
      };

  OfflineQueueItem copyWith({
    int? attempts,
    String? lastError,
  }) =>
      OfflineQueueItem(
        id: id,
        kind: kind,
        title: title,
        subtitle: subtitle,
        payload: payload,
        createdAtIso: createdAtIso,
        attempts: attempts ?? this.attempts,
        lastError: lastError ?? this.lastError,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'subtitle': subtitle,
        'payload': payload,
        'createdAtIso': createdAtIso,
        'attempts': attempts,
        'lastError': lastError,
      };
}

class OfflineQueueStore {
  OfflineQueueStore({CacheStore? store}) : _store = store ?? SecureCacheStore();

  final CacheStore _store;

  String _key(String username) =>
      'isp_offline_queue_${username.trim().toLowerCase()}';

  Future<List<OfflineQueueItem>> load(String username) async {
    if (username.trim().isEmpty) return const [];
    final raw = await _store.read(_key(username));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => OfflineQueueItem.fromJson(Map<String, dynamic>.from(m)))
          .where((item) => item.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> save(String username, List<OfflineQueueItem> items) async {
    if (username.trim().isEmpty) return;
    await _store.write(
      _key(username),
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> clear(String username) => _store.remove(_key(username));
}

final offlineQueueStoreProvider = Provider<OfflineQueueStore>(
  (ref) => OfflineQueueStore(),
);

class OfflineQueueState {
  const OfflineQueueState({
    this.items = const [],
    this.syncing = false,
    this.lastSyncedAtIso = '',
    this.lastSyncSummary = '',
  });

  final List<OfflineQueueItem> items;
  final bool syncing;
  final String lastSyncedAtIso;
  final String lastSyncSummary;

  int get pendingCount => items.length;
  bool get hasPending => items.isNotEmpty;

  OfflineQueueState copyWith({
    List<OfflineQueueItem>? items,
    bool? syncing,
    String? lastSyncedAtIso,
    String? lastSyncSummary,
  }) =>
      OfflineQueueState(
        items: items ?? this.items,
        syncing: syncing ?? this.syncing,
        lastSyncedAtIso: lastSyncedAtIso ?? this.lastSyncedAtIso,
        lastSyncSummary: lastSyncSummary ?? this.lastSyncSummary,
      );
}

class OfflineQueueController extends Notifier<OfflineQueueState> {
  Timer? _autoSyncTimer;
  String _loadedUser = '';

  @override
  OfflineQueueState build() {
    final username = ref.watch(currentUserProvider)?.username ?? '';
    _loadedUser = username;
    _autoSyncTimer?.cancel();
    if (username.isNotEmpty) {
      Future.microtask(() => _loadForUser(username));
      _autoSyncTimer = Timer.periodic(
        const Duration(seconds: 45),
        (_) {
          if (state.hasPending && !state.syncing) {
            syncNow();
          }
        },
      );
    }
    ref.onDispose(() => _autoSyncTimer?.cancel());
    return const OfflineQueueState();
  }

  IspApi get _api => ref.read(ispApiProvider);
  OfflineQueueStore get _store => ref.read(offlineQueueStoreProvider);
  String get _username => ref.read(currentUserProvider)?.username ?? _loadedUser;

  Future<void> _loadForUser(String username) async {
    final items = await _store.load(username);
    if (!ref.mounted || _username != username) return;
    state = state.copyWith(items: items);
  }

  Future<void> _persist(List<OfflineQueueItem> next) async {
    if (!ref.mounted) return;
    state = state.copyWith(items: next);
    await _store.save(_username, next);
  }

  Future<void> enqueueHarvest({
    required String username,
    required String displayName,
    required double coins,
    required double charged,
    required double internet,
    required String at,
    required String reqId,
    String notes = '',
  }) async {
    final id = reqId.trim().isNotEmpty ? reqId.trim() : const Uuid().v4();
    if (state.items.any((it) => it.id == id)) return;
    final item = OfflineQueueItem(
      id: id,
      kind: OfflineActionKind.harvest,
      title: 'Harvest · $displayName',
      subtitle: '₱${coins.toStringAsFixed(0)} · $at',
      payload: {
        'username': username,
        'coins': coins,
        'charged': charged,
        'internet': internet,
        'at': at,
        'reqId': id,
        'notes': notes,
      },
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    await _persist([...state.items, item]);
  }

  Future<String> enqueueCashPayment({
    required String username,
    required String displayName,
    required double amount,
    String? reqId,
  }) async {
    final id = (reqId != null && reqId.trim().isNotEmpty)
        ? reqId.trim()
        : const Uuid().v4();
    if (!state.items.any((it) => it.id == id)) {
      final item = OfflineQueueItem(
        id: id,
        kind: OfflineActionKind.cashPayment,
        title: 'Cash · $displayName',
        subtitle: '₱${amount.toStringAsFixed(0)}',
        payload: {
          'username': username,
          'amount': amount,
          'reqId': id,
        },
        createdAtIso: DateTime.now().toUtc().toIso8601String(),
      );
      await _persist([...state.items, item]);
    }
    return id;
  }

  Future<void> enqueuePinCoord({
    required String targetKind, // 'job' | 'customer'
    required String targetId,
    required String targetTitle,
    required double lat,
    required double lng,
  }) async {
    final mapCoord = '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
    final filtered = state.items.where((it) {
      if (it.kind != OfflineActionKind.pinCoord) return true;
      return !(it.payload['targetKind'] == targetKind &&
          it.payload['targetId'] == targetId);
    }).toList();
    final item = OfflineQueueItem(
      id: const Uuid().v4(),
      kind: OfflineActionKind.pinCoord,
      title: 'Pin GPS · $targetTitle',
      subtitle: mapCoord,
      payload: {
        'targetKind': targetKind,
        'targetId': targetId,
        'mapCoord': mapCoord,
      },
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    await _persist([...filtered, item]);
  }

  Future<void> removeItem(String id) async {
    final next = state.items.where((it) => it.id != id).toList();
    await _persist(next);
  }

  Future<({int synced, int failed})> syncNow() async {
    if (state.syncing || state.items.isEmpty) {
      return (synced: 0, failed: 0);
    }
    state = state.copyWith(syncing: true);
    int synced = 0;
    int failed = 0;
    final remaining = <OfflineQueueItem>[];
    final snapshot = List<OfflineQueueItem>.from(state.items);

    bool stopOffline = false;
    for (int i = 0; i < snapshot.length; i += 1) {
      final item = snapshot[i];
      if (stopOffline) {
        remaining.add(item);
        continue;
      }
      try {
        await _executeItem(item);
        synced += 1;
      } on IspApiException catch (e) {
        failed += 1;
        if (e.isUnauthorized) {
          remaining.add(item);
          stopOffline = true;
        } else if (e.isNetworkError) {
          remaining.add(
            item.copyWith(attempts: item.attempts + 1, lastError: e.message),
          );
          stopOffline = true;
        } else {
          remaining.add(
            item.copyWith(attempts: item.attempts + 1, lastError: e.message),
          );
        }
      } catch (e) {
        failed += 1;
        remaining.add(
          item.copyWith(
            attempts: item.attempts + 1,
            lastError: e.toString(),
          ),
        );
        stopOffline = true;
      }
    }

    final summary = synced > 0
        ? 'Synced $synced${failed > 0 ? ', $failed pending' : ''}.'
        : (failed > 0 ? '$failed item(s) naghihintay pa ng signal.' : '');

    if (!ref.mounted) return (synced: synced, failed: failed);
    state = state.copyWith(
      items: remaining,
      syncing: false,
      lastSyncedAtIso: synced > 0
          ? DateTime.now().toUtc().toIso8601String()
          : state.lastSyncedAtIso,
      lastSyncSummary: summary,
    );
    await _store.save(_username, remaining);
    return (synced: synced, failed: failed);
  }

  Future<void> _executeItem(OfflineQueueItem item) async {
    final p = item.payload;
    switch (item.kind) {
      case OfflineActionKind.harvest:
        await _api.submitHarvest(
          username: (p['username'] ?? '').toString(),
          coins: (p['coins'] as num?)?.toDouble() ?? 0,
          charged: (p['charged'] as num?)?.toDouble() ?? 0,
          internet: (p['internet'] as num?)?.toDouble() ?? 0,
          at: (p['at'] ?? '').toString(),
          reqId: (p['reqId'] ?? item.id).toString(),
          notes: (p['notes'] ?? '').toString(),
        );
        break;
      case OfflineActionKind.cashPayment:
        await _api.recordCustomerPayment(
          username: (p['username'] ?? '').toString(),
          amount: (p['amount'] as num?)?.toDouble() ?? 0,
          reqId: (p['reqId'] ?? item.id).toString(),
        );
        break;
      case OfflineActionKind.pinCoord:
        final mapCoord = (p['mapCoord'] ?? '').toString();
        final targetId = (p['targetId'] ?? '').toString();
        if (p['targetKind'] == 'job') {
          await _api.updateJobCoord(jobId: targetId, mapCoord: mapCoord);
        } else {
          await _api.updateCustomerCoord(username: targetId, mapCoord: mapCoord);
        }
        break;
    }
  }
}

final offlineQueueControllerProvider =
    NotifierProvider<OfflineQueueController, OfflineQueueState>(
  OfflineQueueController.new,
);
