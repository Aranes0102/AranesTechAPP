import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/isp_user.dart';

class AuthStorage {
  AuthStorage({this._inMemoryOnly = false});

  static const _tokenKey = 'aranestech_isp_token';
  static const _userKey = 'aranestech_isp_user';

  final bool _inMemoryOnly;
  final Map<String, String> _memory = {};
  final FlutterSecureStorage _secure = const FlutterSecureStorage();

  Future<String?> _read(String key) async {
    if (_inMemoryOnly) return _memory[key];
    try {
      return await _secure.read(key: key);
    } catch (_) {
      return _memory[key];
    }
  }

  Future<void> _write(String key, String value) async {
    _memory[key] = value;
    if (_inMemoryOnly) return;
    try {
      await _secure.write(key: key, value: value);
    } catch (_) {
      if (kDebugMode) {
        // Fallback already stored in _memory for unsupported test environments.
      }
    }
  }

  Future<void> _delete(String key) async {
    _memory.remove(key);
    if (_inMemoryOnly) return;
    try {
      await _secure.delete(key: key);
    } catch (_) {}
  }

  Future<String?> readToken() => _read(_tokenKey);

  Future<IspUser?> readUser() async {
    final raw = await _read(_userKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return IspUser.fromJson(decoded);
    } catch (_) {}
    return null;
  }

  Future<void> saveSession({required String token, required IspUser user}) async {
    await _write(_tokenKey, token);
    await _write(_userKey, jsonEncode(user.toJson()));
  }

  Future<void> saveUser(IspUser user) => _write(_userKey, jsonEncode(user.toJson()));

  Future<void> clear() async {
    await _delete(_tokenKey);
    await _delete(_userKey);
  }
}

final authStorageProvider = Provider<AuthStorage>((ref) => AuthStorage());
