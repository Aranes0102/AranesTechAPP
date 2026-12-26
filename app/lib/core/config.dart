import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppConfig {
  const AppConfig({
    this.apiBaseUrl = const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'https://aranestech.com',
    ),
    this.tileUrlTemplate = const String.fromEnvironment(
      'TILE_URL_TEMPLATE',
      defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    ),
    this.tileAttribution = '© OpenStreetMap contributors',
    this.osrmBaseUrl = const String.fromEnvironment(
      'OSRM_BASE_URL',
      defaultValue: 'https://router.project-osrm.org',
    ),
  });

  final String apiBaseUrl;
  final String tileUrlTemplate;
  final String tileAttribution;
  final String osrmBaseUrl;
}

final appConfigProvider = Provider<AppConfig>((ref) => const AppConfig());
