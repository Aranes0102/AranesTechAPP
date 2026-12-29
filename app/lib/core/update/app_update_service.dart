import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../platform/external_nav_stub.dart'
    if (dart.library.js_interop) '../platform/external_nav_web.dart';

const _appInfoChannel = MethodChannel('com.aranestech.isp_app/app_info');

class AppVersionInfo {
  const AppVersionInfo({
    required this.versionName,
    required this.buildNumber,
  });

  final String versionName;
  final int buildNumber;

  String get displayLabel => '$versionName (build $buildNumber)';
}

class RemoteReleaseInfo {
  const RemoteReleaseInfo({
    required this.latestVersion,
    required this.latestBuild,
    required this.minSupportedBuild,
    required this.apkUrl,
    required this.changelog,
    required this.updatedAt,
  });

  factory RemoteReleaseInfo.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic raw, int fallback) {
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      if (raw is String) return int.tryParse(raw.trim()) ?? fallback;
      return fallback;
    }

    final latestBuild = parseInt(json['latestBuild'], 1);
    final minBuild = parseInt(json['minSupportedBuild'], 1);
    return RemoteReleaseInfo(
      latestVersion: (json['latestVersion'] ?? '1.0.0').toString().trim(),
      latestBuild: latestBuild < 1 ? 1 : latestBuild,
      minSupportedBuild: minBuild < 1 ? 1 : minBuild,
      apkUrl: (json['apkUrl'] ?? '').toString().trim(),
      changelog: (json['changelog'] ?? '').toString().trim(),
      updatedAt: (json['updatedAt'] ?? '').toString().trim(),
    );
  }

  final String latestVersion;
  final int latestBuild;
  final int minSupportedBuild;
  final String apkUrl;
  final String changelog;
  final String updatedAt;

  bool isNewerThan(int currentBuild) => latestBuild > currentBuild;
  bool requiresForceUpdate(int currentBuild) => minSupportedBuild > currentBuild;
}

class AppInfoClient {
  const AppInfoClient();

  Future<AppVersionInfo> getInstalledVersion() async {
    if (kIsWeb) {
      return const AppVersionInfo(
        versionName: String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0'),
        buildNumber: int.fromEnvironment('APP_BUILD', defaultValue: 1),
      );
    }
    try {
      final raw = await _appInfoChannel.invokeMethod<dynamic>('getVersion');
      if (raw is Map) {
        final name = (raw['versionName'] ?? '1.0.0').toString().trim();
        final buildRaw = raw['buildNumber'];
        final build = buildRaw is int
            ? buildRaw
            : (buildRaw is num
                ? buildRaw.toInt()
                : int.tryParse('$buildRaw') ?? 1);
        return AppVersionInfo(
          versionName: name.isEmpty ? '1.0.0' : name,
          buildNumber: build < 1 ? 1 : build,
        );
      }
    } catch (_) {
      // Fallback below when channel is unavailable (e.g., tests or desktop).
    }
    return const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);
  }

  Future<String?> getInitialAuthLink() async {
    if (kIsWeb) return null;
    try {
      return await _appInfoChannel.invokeMethod<String>('getInitialAuthLink');
    } catch (_) {
      return null;
    }
  }

  Future<bool> openUrl(String url) async {
    final clean = url.trim();
    if (clean.isEmpty) return false;
    if (kIsWeb) {
      return openExternalBrowserUrl(clean);
    }
    try {
      final ok = await _appInfoChannel.invokeMethod<bool>('openUrl', {
        'url': clean,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}

class AppUpdateState {
  const AppUpdateState({
    this.installed = const AppVersionInfo(versionName: '1.0.0', buildNumber: 1),
    this.remote,
    this.checking = false,
    this.error,
    this.dismissedBuild,
    this.checkTick = 0,
  });

  final AppVersionInfo installed;
  final RemoteReleaseInfo? remote;
  final bool checking;
  final String? error;
  final int? dismissedBuild;
  final int checkTick;

  bool get hasUpdate =>
      remote != null && remote!.isNewerThan(installed.buildNumber);

  bool get requiresForceUpdate =>
      remote != null && remote!.requiresForceUpdate(installed.buildNumber);

  bool get shouldShowDialog =>
      hasUpdate &&
      (requiresForceUpdate || dismissedBuild != remote!.latestBuild);

  AppUpdateState copyWith({
    AppVersionInfo? installed,
    RemoteReleaseInfo? remote,
    bool clearRemote = false,
    bool? checking,
    String? error,
    bool clearError = false,
    int? dismissedBuild,
    bool clearDismissed = false,
    int? checkTick,
  }) {
    return AppUpdateState(
      installed: installed ?? this.installed,
      remote: clearRemote ? null : (remote ?? this.remote),
      checking: checking ?? this.checking,
      error: clearError ? null : (error ?? this.error),
      dismissedBuild:
          clearDismissed ? null : (dismissedBuild ?? this.dismissedBuild),
      checkTick: checkTick ?? this.checkTick,
    );
  }
}

typedef AppUpdateFetcher = Future<RemoteReleaseInfo> Function(String url);

final appInfoClientProvider = Provider<AppInfoClient>(
  (ref) => const AppInfoClient(),
);

final appUpdateFetcherProvider = Provider<AppUpdateFetcher>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    ),
  );
  return (String url) async {
    final res = await dio.get<dynamic>(
      url,
      options: Options(headers: {'Cache-Control': 'no-cache'}),
    );
    final data = res.data;
    if (data is Map<String, dynamic>) {
      return RemoteReleaseInfo.fromJson(data);
    }
    if (data is Map) {
      return RemoteReleaseInfo.fromJson(Map<String, dynamic>.from(data));
    }
    if (data is String && data.trim().isNotEmpty) {
      final decoded = jsonDecode(data);
      if (decoded is Map) {
        return RemoteReleaseInfo.fromJson(Map<String, dynamic>.from(decoded));
      }
    }
    throw const FormatException('Invalid app-config.json payload');
  };
});

class AppUpdateController extends Notifier<AppUpdateState> {
  @override
  AppUpdateState build() => const AppUpdateState();

  Future<AppUpdateState> loadInstalledVersion() async {
    final client = ref.read(appInfoClientProvider);
    final installed = await client.getInstalledVersion();
    state = state.copyWith(installed: installed);
    return state;
  }

  Future<AppUpdateState> check({bool forcePrompt = false}) async {
    if (state.checking) return state;
    final client = ref.read(appInfoClientProvider);
    final cfg = ref.read(appConfigProvider);
    final fetcher = ref.read(appUpdateFetcherProvider);

    state = state.copyWith(
      checking: true,
      clearError: true,
      clearDismissed: forcePrompt,
    );

    final installed = await client.getInstalledVersion();
    final base = cfg.apiBaseUrl.replaceAll(RegExp(r'/$'), '');
    final url =
        '$base/isp-app/app-config.json?t=${DateTime.now().millisecondsSinceEpoch}';

    try {
      final remote = await fetcher(url);
      state = state.copyWith(
        installed: installed,
        remote: remote,
        checking: false,
        clearError: true,
        checkTick: state.checkTick + 1,
      );
    } catch (_) {
      state = state.copyWith(
        installed: installed,
        checking: false,
        error: 'Could not check for updates',
        checkTick: state.checkTick + 1,
      );
    }
    return state;
  }

  void dismiss() {
    if (state.requiresForceUpdate) return;
    final latest = state.remote?.latestBuild;
    if (latest != null) {
      state = state.copyWith(dismissedBuild: latest);
    }
  }

  Future<bool> openDownload() async {
    final client = ref.read(appInfoClientProvider);
    final cfg = ref.read(appConfigProvider);
    final base = cfg.apiBaseUrl.replaceAll(RegExp(r'/$'), '');
    final target = (state.remote?.apkUrl.isNotEmpty ?? false)
        ? state.remote!.apkUrl
        : '$base/isp-app/download.html';
    return client.openUrl(target);
  }
}

final appUpdateProvider =
    NotifierProvider<AppUpdateController, AppUpdateState>(
  AppUpdateController.new,
);
