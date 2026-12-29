import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/config.dart';
import '../../core/models/isp_user.dart';
import '../../core/notifications/push_service.dart';
import '../../core/storage/auth_storage.dart';

class AuthState {
  const AuthState({
    this.initialized = false,
    this.loading = false,
    this.token,
    this.user,
    this.error,
  });

  final bool initialized;
  final bool loading;
  final String? token;
  final IspUser? user;
  final String? error;

  bool get isSignedIn => token != null && token!.isNotEmpty && user != null;

  AuthState copyWith({
    bool? initialized,
    bool? loading,
    String? token,
    IspUser? user,
    String? error,
    bool clearSession = false,
    bool clearError = false,
  }) =>
      AuthState(
        initialized: initialized ?? this.initialized,
        loading: loading ?? this.loading,
        token: clearSession ? null : (token ?? this.token),
        user: clearSession ? null : (user ?? this.user),
        error: clearError ? null : (error ?? this.error),
      );
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    ref.read(ispApiProvider).setUnauthorizedHandler(handleUnauthorized);
    Future.microtask(_restore);
    return const AuthState();
  }

  IspApi get _api => ref.read(ispApiProvider);
  AuthStorage get _storage => ref.read(authStorageProvider);

  Future<void> _restore() async {
    try {
      final token = await _storage.readToken();
      final cachedUser = await _storage.readUser();
      if (token == null || token.isEmpty || cachedUser == null) {
        state = state.copyWith(initialized: true, clearSession: true);
        return;
      }
      _api.setToken(token);
      state = state.copyWith(
        initialized: true,
        token: token,
        user: cachedUser,
        clearError: true,
      );
      // Refresh profile & live privileges silently; revoke only on 401.
      try {
        final fresh = await _api.me();
        await _storage.saveUser(fresh);
        state = state.copyWith(user: fresh);
      } on IspApiException catch (e) {
        if (e.isUnauthorized) {
          await _storage.clear();
          _api.setToken(null);
          state = state.copyWith(
            clearSession: true,
            error: 'Session expired. Mag-login ulit.',
          );
        }
      } catch (_) {
        // Keep cached session offline.
      }
    } catch (_) {
      state = state.copyWith(initialized: true, clearSession: true);
    }
  }

  Future<bool> login({required String username, required String password}) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final res = await _api.login(username: username, password: password);
      await _storage.saveSession(token: res.token, user: res.user);
      state = state.copyWith(
        initialized: true,
        loading: false,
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

  Future<void> logout() async {
    state = state.copyWith(loading: true, clearError: true);
    await ref.read(pushControllerProvider.notifier).unregisterOnLogout();
    await _api.logout();
    await _storage.clear();
    _api.setToken(null);
    state = const AuthState(initialized: true);
  }

  Future<void> handleUnauthorized() async {
    await _storage.clear();
    _api.setToken(null);
    state = const AuthState(
      initialized: true,
      error: 'Session expired. Mag-login ulit.',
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
