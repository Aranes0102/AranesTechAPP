import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

class ThemeModeController extends Notifier<ThemeMode> {
  static const _key = 'aranestech_theme_mode';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  ThemeMode build() {
    Future.microtask(_load);
    return ThemeMode.light;
  }

  Future<void> _load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == 'dark') {
        state = ThemeMode.dark;
      } else if (raw == 'light') {
        state = ThemeMode.light;
      }
    } catch (_) {}
  }

  Future<void> toggle(bool dark) async {
    state = dark ? ThemeMode.dark : ThemeMode.light;
    try {
      await _storage.write(key: _key, value: dark ? 'dark' : 'light');
    } catch (_) {}
  }
}

final themeModeProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

ThemeData buildAranesTechTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF1565C0),
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      elevation: brightness == Brightness.dark ? 1 : 0.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
