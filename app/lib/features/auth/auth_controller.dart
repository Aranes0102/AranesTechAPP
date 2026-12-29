import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/config.dart';
import '../../core/models/isp_user.dart';
import '../../core/notifications/push_service.dart';
import '../../core/platform/google_auth_bridge.dart';
import '../../core/storage/auth_storage.dart';
import '../../core/update/app_update_service.dart';

const _appInfoAuthChannel = MethodChannel('com.aranestech.isp_app/app_info');

class AuthState {
  const AuthState({
    this.initialized = false,
    this.loading = false,
    this.googleLoading = false,
    this.token,
    this.user,
    this.error,
  });

  final bool initialized;
  final bool loading;
  final bool googleLoading;
  final String? token;
  final IspUser? user;
  final String? error;

  bool get isSignedIn => token != null && token!.isNotEmpty && user != null;

  AuthState copyWith({
    bool? initialized,
    bool? loading,
    bool? googleLoading,
    String? token,
    IspUser? user,
    String? error,
    bool clearSession = false,
    bool clearError = false,
  }) =>
      AuthState(
        initialized: initialized ?? this.initialized,
        loading: loading ?? this.loading,
        googleLoading: googleLoading ?? this.googleLoading,
        token: clearSession ? null : (token ?? this.token),
        user: clearSession ? null : (user ?? this.user),
        error: clearError ? null : (error ?? this.error),
      );
}

class AuthController extends Notifier<AuthState> {
  Timer? _googlePollTimer;
  GoogleHandoffInit? _pendingHandoff;
  int _pollTicks = 0;
  bool _pollInFlight = false;
  bool _exchangeInFlight = false;

  @override
  AuthState build() {
    ref.read(ispApiProvider).setUnauthorizedHandler(handleUnauthorized);
    if (!kIsWeb) {
      try {
        _appInfoAuthChannel.setMethodCallHandler((call) async {
          if (call.method == 'onAuthLink') {
            final raw = call.arguments?.toString() ?? '';
            if (raw.isNotEmpty) {
              await handleGoogleDeepLink(raw);
            }
          }
        });
      } catch (_) {
        // Channel unavailable in headless test environments.
      }
    }
    ref.onDispose(() {
      _stopGooglePolling();
      if (!kIsWeb) {
        try {
          _appInfoAuthChannel.setMethodCallHandler(null);
        } catch (_) {}
      }
    });
    Future.microtask(_restore);
    return const AuthState();
  }

  IspApi get _api => ref.read(ispApiProvider);
  AuthStorage get _storage => ref.read(authStorageProvider);

  void _stopGooglePolling() {
    _googlePollTimer?.cancel();
    _googlePollTimer = null;
    _pendingHandoff = null;
    _pollTicks = 0;
    _pollInFlight = false;
  }

  Future<({String? code, String? error})> _readPendingAuthCallback() async {
    if (kIsWeb) {
      return consumeWebGoogleCallback();
    }
    try {
      final raw = await ref.read(appInfoClientProvider).getInitialAuthLink();
      if (raw != null && raw.isNotEmpty) {
        final uri = Uri.tryParse(raw);
        if (uri != null) {
          final code = uri.queryParameters['code'];
          final error = uri.queryParameters['error'];
          return (
            code: (code != null && code.isNotEmpty) ? code : null,
            error: (error != null && error.isNotEmpty) ? error : null,
          );
        }
      }
    } catch (_) {
      // Channel unavailable in tests/desktop.
    }
    return (code: null, error: null);
  }

  Future<bool> _completeGoogleCodeExchange(String code) async {
    if (_exchangeInFlight) return false;
    _exchangeInFlight = true;
    _stopGooglePolling();
    state = state.copyWith(googleLoading: true, clearError: true);
    try {
      final res = await _api.exchangeGoogleCode(code);
      await _storage.saveSession(token: res.token, user: res.user);
      state = state.copyWith(
        initialized: true,
        loading: false,
        googleLoading: false,
        token: res.token,
        user: res.user,
        clearError: true,
      );
      return true;
    } on IspApiException catch (e) {
      state = state.copyWith(
        initialized: true,
        googleLoading: false,
        error: e.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        initialized: true,
        googleLoading: false,
        error: 'Hindi maka-connect sa aranestech.com.',
      );
      return false;
    } finally {
      _exchangeInFlight = false;
    }
  }

  Future<void> _restore() async {
    try {
      final cb = await _readPendingAuthCallback();
      if (cb.code != null && cb.code!.isNotEmpty) {
        final ok = await _completeGoogleCodeExchange(cb.code!);
        if (ok) return;
      }
      final callbackError = cb.error;

      final token = await _storage.readToken();
      final cachedUser = await _storage.readUser();
      if (token == null || token.isEmpty) {
        state = state.copyWith(
          initialized: true,
          clearSession: true,
          error: callbackError,
        );
        return;
      }

      _api.setToken(token);
      if (cachedUser != null) {
        state = state.copyWith(
          initialized: true,
          token: token,
          user: cachedUser,
          clearError: true,
        );
      }

      // Refresh profile & auto-upgrade legacy tokens to permanent.
      // Revoke ONLY on explicit HTTP 401 from server (never on offline/network error).
      try {
        final fresh = await _api.me();
        final refreshed = _api.takeRefreshedToken();
        if (refreshed != null && refreshed.isNotEmpty) {
          await _storage.saveSession(token: refreshed, user: fresh);
          state = state.copyWith(
            initialized: true,
            token: refreshed,
            user: fresh,
            clearError: true,
          );
        } else {
          await _storage.saveUser(fresh);
          state = state.copyWith(
            initialized: true,
            token: token,
            user: fresh,
            clearError: true,
          );
        }
      } on IspApiException catch (e) {
        if (e.isUnauthorized) {
          await _storage.clear();
          _api.setToken(null);
          state = state.copyWith(
            initialized: true,
            clearSession: true,
            error: 'Na-sign out ang session. Mag-login ulit.',
          );
        } else {
          state = state.copyWith(initialized: true);
        }
      } catch (_) {
        // Keep cached permanent session offline.
        state = state.copyWith(initialized: true);
      }
    } catch (_) {
      state = state.copyWith(initialized: true, clearSession: true);
    }
  }

  Future<bool> login({required String username, required String password}) async {
    _stopGooglePolling();
    state = state.copyWith(loading: true, googleLoading: false, clearError: true);
    try {
      final res = await _api.login(username: username, password: password);
      await _storage.saveSession(token: res.token, user: res.user);
      state = state.copyWith(
        initialized: true,
        loading: false,
        googleLoading: false,
        token: res.token,
        user: res.user,
        clearError: true,
      );
      return true;
    } on IspApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: 'Hindi maka-connect sa aranestech.com.',
      );
      return false;
    }
  }

  Future<bool> loginWithGoogle() async {
    _stopGooglePolling();
    state = state.copyWith(googleLoading: true, clearError: true);
    final baseUrl =
        ref.read(appConfigProvider).apiBaseUrl.replaceAll(RegExp(r'/$'), '');

    if (kIsWeb) {
      final ok = navigateWebToUrl('$baseUrl/api/auth/google/start?mode=isp-app');
      if (!ok) {
        state = state.copyWith(
          googleLoading: false,
          error: 'Hindi mabuksan ang Google Sign-In.',
        );
      }
      return ok;
    }

    try {
      final init = await _api.initGoogleSignIn();
      final fullUrl = '$baseUrl${init.startUrl}';
      final opened = await ref.read(appInfoClientProvider).openUrl(fullUrl);
      if (!opened) {
        state = state.copyWith(
          googleLoading: false,
          error: 'Hindi mabuksan ang browser para sa Google Sign-In.',
        );
        return false;
      }
      _pendingHandoff = init;
      _pollTicks = 0;
      _googlePollTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => pollGoogleNow(),
      );
      return true;
    } on IspApiException catch (e) {
      state = state.copyWith(googleLoading: false, error: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        googleLoading: false,
        error: 'Hindi maka-connect sa aranestech.com.',
      );
      return false;
    }
  }

  Future<void> pollGoogleNow() async {
    final handoff = _pendingHandoff;
    if (handoff == null || _pollInFlight || _exchangeInFlight) return;
    _pollTicks += 1;
    if (_pollTicks > 90) {
      _stopGooglePolling();
      state = state.copyWith(
        googleLoading: false,
        error: 'Nag-expire ang Google Sign-In. Subukan ulit.',
      );
      return;
    }
    _pollInFlight = true;
    try {
      final res = await _api.pollGoogleSignIn(
        handoffId: handoff.handoffId,
        pollSecret: handoff.pollSecret,
      );
      if (_pendingHandoff == null) return;
      if (res.status == 'authenticated' && res.login != null) {
        _stopGooglePolling();
        await _storage.saveSession(
          token: res.login!.token,
          user: res.login!.user,
        );
        state = state.copyWith(
          initialized: true,
          loading: false,
          googleLoading: false,
          token: res.login!.token,
          user: res.login!.user,
          clearError: true,
        );
      } else if (res.status == 'error') {
        _stopGooglePolling();
        state = state.copyWith(
          googleLoading: false,
          error: res.error ?? 'Nabigo ang pag-sign in sa Google.',
        );
      }
    } on IspApiException catch (e) {
      if (e.statusCode == 410 || e.statusCode == 401) {
        _stopGooglePolling();
        state = state.copyWith(googleLoading: false, error: e.message);
      }
    } catch (_) {
      // Transient network hiccup while browser is open — keep polling.
    } finally {
      _pollInFlight = false;
    }
  }

  Future<void> handleGoogleDeepLink(String rawUri) async {
    final uri = Uri.tryParse(rawUri);
    if (uri == null) return;
    final code = uri.queryParameters['code'];
    final error = uri.queryParameters['error'];
    if (code != null && code.isNotEmpty) {
      await _completeGoogleCodeExchange(code);
    } else if (error != null && error.isNotEmpty) {
      _stopGooglePolling();
      state = state.copyWith(
        initialized: true,
        googleLoading: false,
        error: error,
      );
    }
  }

  void cancelGoogleLogin() {
    _stopGooglePolling();
    state = state.copyWith(googleLoading: false);
  }

  Future<void> logout() async {
    _stopGooglePolling();
    state = state.copyWith(loading: true, googleLoading: false, clearError: true);
    await ref.read(pushControllerProvider.notifier).unregisterOnLogout();
    await _api.logout();
    await _storage.clear();
    _api.setToken(null);
    state = const AuthState(initialized: true);
  }

  Future<void> handleUnauthorized() async {
    if (!state.isSignedIn) return;
    _stopGooglePolling();
    await _storage.clear();
    _api.setToken(null);
    state = const AuthState(
      initialized: true,
      error: 'Na-sign out ang session. Mag-login ulit.',
    );
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

final currentUserProvider = Provider<IspUser?>(
  (ref) => ref.watch(authControllerProvider).user,
);

/// Wired ISP API provider that automatically reads the current token and
/// clears auth state on HTTP 401.
final wiredIspApiProvider = Provider<IspApi>((ref) {
  final cfg = ref.watch(appConfigProvider);
  return IspApi(
    baseUrl: cfg.apiBaseUrl,
    tokenReader: () => ref.read(authControllerProvider).token,
    onUnauthorized: () =>
        ref.read(authControllerProvider.notifier).handleUnauthorized(),
  );
});
