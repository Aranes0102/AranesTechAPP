import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/isp_dashboard_models.dart';
import '../auth/auth_controller.dart';
import '../vouchers/voucher_generator_screen.dart';
import 'routers_controller.dart';

class RoutersScreen extends ConsumerStatefulWidget {
  const RoutersScreen({super.key});

  @override
  ConsumerState<RoutersScreen> createState() => _RoutersScreenState();
}

class _RoutersScreenState extends ConsumerState<RoutersScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      final st = ref.read(routersControllerProvider);
      if (st.routers.isEmpty && !st.loadingRouters) {
        ref.read(routersControllerProvider.notifier).loadRouters();
      }
    });
  }

  Future<void> _showRouterFormSheet({SavedRouter? existing}) async {
    final labelCtrl = TextEditingController(text: existing?.label ?? '');
    final hostCtrl = TextEditingController(text: existing?.host ?? '');
    final portCtrl = TextEditingController(text: '${existing?.port ?? 8728}');
    final userCtrl = TextEditingController(text: existing?.user ?? '');
    final passCtrl = TextEditingController(text: existing?.password ?? '');
    var obscure = true;
    var saving = false;
    String? formError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? 'Add MikroTik Router' : 'Edit MikroTik Router',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: labelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Label / Site Name',
                    hintText: 'Main Branch',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: hostCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Host / IP',
                          hintText: '192.168.88.1',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: portCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Port',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: userCtrl,
                  decoration: const InputDecoration(
                    labelText: 'API Username',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: 'API Password',
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscure ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () =>
                          setSheetState(() => obscure = !obscure),
                    ),
                  ),
                ),
                if (formError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    formError!,
                    style: TextStyle(
                      color: Theme.of(ctx).colorScheme.error,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          final host = hostCtrl.text.trim();
                          final user = userCtrl.text.trim();
                          final pass = passCtrl.text;
                          final port = int.tryParse(portCtrl.text.trim()) ?? 0;
                          if (host.isEmpty) {
                            setSheetState(
                              () => formError = 'Kailangan ng Host / IP.',
                            );
                            return;
                          }
                          if (port < 1 || port > 65535) {
                            setSheetState(
                              () => formError = 'Invalid na port (1–65535).',
                            );
                            return;
                          }
                          if (user.isEmpty) {
                            setSheetState(
                              () => formError = 'Kailangan ng username.',
                            );
                            return;
                          }
                          if (pass.isEmpty) {
                            setSheetState(
                              () => formError = 'Kailangan ng password.',
                            );
                            return;
                          }
                          setSheetState(() {
                            saving = true;
                            formError = null;
                          });
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            await ref
                                .read(routersControllerProvider.notifier)
                                .saveRouter(
                                  label: labelCtrl.text.trim(),
                                  host: host,
                                  port: port,
                                  user: user,
                                  password: pass,
                                  editingRouterId: existing?.id,
                                );
                            if (!sheetCtx.mounted) return;
                            Navigator.pop(sheetCtx);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  existing == null
                                      ? 'Router added!'
                                      : 'Router updated!',
                                ),
                              ),
                            );
                          } on IspApiException catch (e) {
                            setSheetState(() {
                              saving = false;
                              formError = e.message;
                            });
                          } catch (_) {
                            setSheetState(() {
                              saving = false;
                              formError = 'Hindi ma-save ang router.';
                            });
                          }
                        },
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(existing == null ? 'Save Router' : 'Update Router'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    labelCtrl.dispose();
    hostCtrl.dispose();
    portCtrl.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
  }

  Future<void> _confirmDeleteRouter(SavedRouter router) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Delete Router?'),
        content: Text(
          'Sigurado ka bang alisin ang router "${router.displayName}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dlgCtx).colorScheme.error,
              foregroundColor: Theme.of(dlgCtx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dlgCtx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(routersControllerProvider.notifier).deleteRouter(router.id);
      messenger.showSnackBar(
        SnackBar(content: Text('Removed ${router.displayName}.')),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Hindi ma-delete ang router.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final isAdmin = user?.isAdmin ?? false;
    final st = ref.watch(routersControllerProvider);
    final ctrl = ref.read(routersControllerProvider.notifier);
    final selectedRouter = st.selectedRouter;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Routers'),
        actions: [
          IconButton(
            tooltip: 'WiFi Vouchers',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const VoucherGeneratorScreen(),
              ),
            ),
            icon: const Icon(Icons.confirmation_number_outlined),
          ),
          IconButton(
            tooltip: 'Refresh routers',
            onPressed: st.loadingRouters ? null : ctrl.loadRouters,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _showRouterFormSheet(),
              icon: const Icon(Icons.add),
              label: const Text('Add Router'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: ctrl.loadRouters,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            if (st.loadingRouters && st.routers.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (st.routers.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Icon(Icons.router_outlined, size: 42, color: cs.onSurfaceVariant),
                      const SizedBox(height: 8),
                      Text(
                        st.error ?? 'Walang naka-save na router.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonal(
                        onPressed: ctrl.loadRouters,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              Text(
                'Saved Routers (${st.routers.length})',
                style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: st.routers.map((r) {
                    final selected = r.id == st.selectedRouterId;
                    final reach = st.reachability[r.id];
                    final dotColor = reach == null
                        ? Colors.grey
                        : (reach ? Colors.green.shade600 : Colors.red.shade600);
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        label: Text(r.displayName),
                        selected: selected,
                        onSelected: (_) => ctrl.selectRouter(r.id),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              if (isAdmin && selectedRouter != null) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          _showRouterFormSheet(existing: selectedRouter),
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('Edit'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _confirmDeleteRouter(selectedRouter),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: cs.error,
                        side: BorderSide(color: cs.error.withValues(alpha: 0.5)),
                      ),
                      icon: const Icon(Icons.delete_outline, size: 17),
                      label: const Text('Delete'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (st.error != null && st.error!.isNotEmpty)
                Card(
                  color: cs.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(Icons.cloud_off, color: cs.onErrorContainer),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            st.error!,
                            style: TextStyle(color: cs.onErrorContainer),
                          ),
                        ),
                        TextButton(
                          onPressed: ctrl.loadSelectedRouterDetails,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (st.loadingStatus)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (st.status != null) ...[
                _StatusCard(
                  routerLabel: st.selectedRouter?.displayName ?? '',
                  host: st.selectedRouter?.host ?? '',
                  status: st.status!,
                ),
                const SizedBox(height: 12),
              ],
              if (st.summary != null) _SummaryGrid(summary: st.summary!),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.routerLabel,
    required this.host,
    required this.status,
  });

  final String routerLabel;
  final String host;
  final RouterStatus status;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final cpuFrac = (status.cpuLoad / 100).clamp(0.0, 1.0);
    final memFrac = status.memoryUsedFraction;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.router, color: cs.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status.identity.isNotEmpty ? status.identity : routerLabel,
                        style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        [
                          if (status.boardName.isNotEmpty) status.boardName,
                          if (status.version.isNotEmpty) 'ROS ${status.version}',
                          if (host.isNotEmpty) host,
                        ].join(' · '),
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              children: [
                const Icon(Icons.schedule, size: 16),
                const SizedBox(width: 6),
                Text('Uptime: ${status.uptime.isEmpty ? "-" : status.uptime}'),
              ],
            ),
            const SizedBox(height: 12),
            _UsageBar(
              label: 'CPU Load',
              valueText: '${status.cpuLoad}%',
              fraction: cpuFrac,
              color: cpuFrac > 0.8 ? Colors.red.shade600 : cs.primary,
            ),
            const SizedBox(height: 10),
            _UsageBar(
              label: 'Memory',
              valueText:
                  '${formatBytes(status.usedMemory)} / ${formatBytes(status.totalMemory)}',
              fraction: memFrac,
              color: memFrac > 0.85 ? Colors.orange.shade700 : Colors.teal.shade600,
            ),
          ],
        ),
      ),
    );
  }
}

class _UsageBar extends StatelessWidget {
  const _UsageBar({
    required this.label,
    required this.valueText,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String valueText;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 13)),
            Text(
              valueText,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 8,
            color: color,
            backgroundColor: color.withValues(alpha: 0.15),
          ),
        ),
      ],
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.summary});

  final RouterSummary summary;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.55,
      children: [
        _MetricCard(
          label: 'Hotspot Active',
          value: '${summary.hotspotActive}',
          sub: 'of ${summary.hotspotTotalUsers} users',
          icon: Icons.wifi,
          color: Colors.blue.shade700,
        ),
        _MetricCard(
          label: 'PPPoE Active',
          value: '${summary.pppActive}',
          sub: 'of ${summary.pppTotalSecrets} secrets',
          icon: Icons.cable,
          color: Colors.teal.shade700,
        ),
        _MetricCard(
          label: 'PPPoE Offline',
          value: '${summary.pppOfflineCount}',
          sub: 'enabled accounts',
          icon: Icons.link_off,
          color: summary.pppOfflineCount > 0
              ? Colors.red.shade700
              : Colors.grey.shade600,
        ),
        _MetricCard(
          label: 'Hotspot 24h+',
          value: '${summary.activeOneDayPlusCount}',
          sub: 'long sessions',
          icon: Icons.timer_outlined,
          color: Colors.orange.shade800,
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              sub,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
