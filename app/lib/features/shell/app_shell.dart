import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/notifications/push_service.dart';
import '../../core/offline/offline_queue.dart';
import '../../core/update/app_update_service.dart';
import '../auth/auth_controller.dart';
import '../clients/clients_screen.dart';
import '../juanfi/juanfi_screen.dart';
import '../profile/profile_screen.dart';
import '../routers/routers_screen.dart';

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
  const AppShell({
    this.mapBuilder,
    this.routersBuilder,
    this.juanfiBuilder,
    this.clientsBuilder,
    super.key,
  });

  final WidgetBuilder? mapBuilder;
  final WidgetBuilder? routersBuilder;
  final WidgetBuilder? juanfiBuilder;
  final WidgetBuilder? clientsBuilder;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _updateDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      if (mounted) {
        ref.read(pushControllerProvider.notifier).initAndSync();
        ref.read(offlineQueueControllerProvider.notifier).syncNow();
      }
    });
    if (!kIsWeb) {
      Future.microtask(() {
        if (mounted) {
          ref.read(appUpdateProvider.notifier).check();
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ref.read(offlineQueueControllerProvider).hasPending) {
      ref.read(offlineQueueControllerProvider.notifier).syncNow();
    }
  }

  Future<void> _showUpdateDialog(AppUpdateState updateState) async {
    final remote = updateState.remote;
    if (remote == null || _updateDialogOpen || !mounted) return;
    _updateDialogOpen = true;
    final forced = updateState.requiresForceUpdate;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: !forced,
        builder: (ctx) => PopScope(
          canPop: !forced,
          child: AlertDialog(
            title: Text(forced ? 'Update Required' : 'Update Available'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'AranesTech ISP v${remote.latestVersion} (build ${remote.latestBuild}) is available.',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Installed: ${updateState.installed.displayLabel}',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  if (remote.changelog.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      "What's new",
                      style: Theme.of(ctx).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(remote.changelog),
                  ],
                  if (forced) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Please install the latest APK to continue using the app.',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: Theme.of(ctx).colorScheme.error,
                          ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              if (!forced)
                TextButton(
                  onPressed: () {
                    ref.read(appUpdateProvider.notifier).dismiss();
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Later'),
                ),
              FilledButton.icon(
                onPressed: () async {
                  await ref.read(appUpdateProvider.notifier).openDownload();
                  if (!forced && ctx.mounted) {
                    Navigator.of(ctx).pop();
                  }
                },
                icon: const Icon(Icons.download_rounded),
                label: const Text('Download APK'),
              ),
            ],
          ),
        ),
      );
    } finally {
      _updateDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AppUpdateState>(appUpdateProvider, (prev, next) {
      if (next.shouldShowDialog &&
          (prev == null ||
              !prev.shouldShowDialog ||
              prev.checkTick != next.checkTick)) {
        _showUpdateDialog(next);
      }
    });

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
          builder: widget.routersBuilder ?? (_) => const RoutersScreen(),
        ),
      if (user?.canViewJuanfi ?? false)
        _ShellTab(
          id: 'juanfi',
          label: 'JuanFi',
          icon: Icons.point_of_sale_outlined,
          selectedIcon: Icons.point_of_sale,
          builder: widget.juanfiBuilder ?? (_) => const JuanfiScreen(),
        ),
      if (user?.canViewClients ?? false)
        _ShellTab(
          id: 'clients',
          label: 'Clients',
          icon: Icons.people_outline,
          selectedIcon: Icons.people,
          builder: widget.clientsBuilder ?? (_) => const ClientsScreen(),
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
