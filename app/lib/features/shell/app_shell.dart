import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../auth/auth_controller.dart';
import '../profile/profile_screen.dart';

class _ShellTab {
  const _ShellTab({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({this.mapBuilder, super.key});

  final WidgetBuilder? mapBuilder;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final tabs = <_ShellTab>[
      if (user?.canViewMap ?? false)
        _ShellTab(
          id: 'map',
          label: 'Map',
          icon: Icons.map_outlined,
          selectedIcon: Icons.map,
          builder: widget.mapBuilder ??
              (_) => const _PhasePreviewScreen(
                    title: 'Harvest & Schedule Map',
                    subtitle: 'Loading live map module...',
                    icon: Icons.map,
                    features: ['Live Staff GPS', 'Harvest & Schedule Pins'],
                  ),
        ),
      if (user?.canViewRouters ?? false)
        _ShellTab(
          id: 'routers',
          label: 'Routers',
          icon: Icons.router_outlined,
          selectedIcon: Icons.router,
          builder: (_) => const _PhasePreviewScreen(
            title: 'Routers & Status',
            subtitle: 'Phase 2 module — ready to connect to aranestech.com',
            icon: Icons.router,
            features: [
              'Saved MikroTik routers & reachability',
              'Live CPU, uptime, and interface status',
              'Dashboard summary metrics',
            ],
          ),
        ),
      if (user?.canViewJuanfi ?? false)
        _ShellTab(
          id: 'juanfi',
          label: 'JuanFi',
          icon: Icons.point_of_sale_outlined,
          selectedIcon: Icons.point_of_sale,
          builder: (_) => const _PhasePreviewScreen(
            title: 'JuanFi Devices',
            subtitle: 'Phase 2 module — ready to connect to aranestech.com',
            icon: Icons.point_of_sale,
            features: [
              'Device overview & live coin counters',
              'Remote reboot & test voucher actions',
              'Rates and offline device alerts',
            ],
          ),
        ),
      if (user?.canViewClients ?? false)
        _ShellTab(
          id: 'clients',
          label: 'Clients',
          icon: Icons.people_outline,
          selectedIcon: Icons.people,
          builder: (_) => const _PhasePreviewScreen(
            title: 'PPPoE & Hotspot Clients',
            subtitle: 'Phase 2 module — ready to connect to aranestech.com',
            icon: Icons.people,
            features: [
              'PPPoE active sessions, suspend & reactivate',
              'Hotspot active users, kick, ban & add-time',
              'IPoE MAC/IP bindings & reconnect requests',
            ],
          ),
        ),
      _ShellTab(
        id: 'profile',
        label: 'Profile',
        icon: Icons.person_outline,
        selectedIcon: Icons.person,
        builder: (_) => const ProfileScreen(),
      ),
    ];

    final safeIndex = _selectedIndex.clamp(0, tabs.length - 1);

    return Scaffold(
      body: IndexedStack(
        index: safeIndex,
        children: tabs.map((t) => t.builder(context)).toList(),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: tabs
            .map(
              (t) => NavigationDestination(
                icon: Icon(t.icon),
                selectedIcon: Icon(t.selectedIcon),
                label: t.label,
              ),
            )
            .toList(),
      ),
    );
  }
}

class _PhasePreviewScreen extends StatelessWidget {
  const _PhasePreviewScreen({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.features,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<String> features;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 48, color: cs.primary),
                    const SizedBox(height: 12),
                    Text(
                      title,
                      style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    for (final f in features)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Icon(Icons.upcoming_outlined,
                                size: 18, color: cs.primary),
                            const SizedBox(width: 8),
                            Expanded(child: Text(f)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
