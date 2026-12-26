import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/models/isp_dashboard_models.dart';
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

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(routersControllerProvider);
    final ctrl = ref.read(routersControllerProvider.notifier);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Routers'),
        actions: [
          IconButton(
            tooltip: 'Refresh routers',
            onPressed: st.loadingRouters ? null : ctrl.loadRouters,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: ctrl.loadRouters,
        child: ListView(
          padding: const EdgeInsets.all(16),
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
              const SizedBox(height: 16),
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
