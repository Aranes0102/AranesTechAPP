import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/isp_dashboard_models.dart';
import 'juanfi_controller.dart';

class JuanfiScreen extends ConsumerStatefulWidget {
  const JuanfiScreen({super.key});

  @override
  ConsumerState<JuanfiScreen> createState() => _JuanfiScreenState();
}

class _JuanfiScreenState extends ConsumerState<JuanfiScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      final st = ref.read(juanfiControllerProvider);
      if (st.devices.isEmpty && !st.loading) {
        ref.read(juanfiControllerProvider.notifier).loadDevices();
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmAndRunAction(
    JuanfiDevice dev,
    String action,
    String title,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(title),
        content: Text(
          'Sigurado ka bang gusto mong i-run ang "$title" sa ${dev.name} (${dev.ip})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final label = await ref
          .read(juanfiControllerProvider.notifier)
          .runAction(dev, action);
      messenger.showSnackBar(
        SnackBar(content: Text('$label done sa ${dev.name}!')),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Hindi nagtagumpay ang aksyon.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(juanfiControllerProvider);
    final ctrl = ref.read(juanfiControllerProvider.notifier);
    final devices = st.filteredDevices(query: _searchCtrl.text);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('JuanFi Devices'),
        actions: [
          TextButton.icon(
            onPressed: (st.checkingAll || devices.isEmpty) ? null : ctrl.checkAllCoins,
            icon: st.checkingAll
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync, size: 18),
            label: const Text('Check All'),
          ),
          IconButton(
            tooltip: 'Refresh list',
            onPressed: st.loading ? null : ctrl.loadDevices,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Hanapin ang vendo, IP, o router...',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Chip(
                          avatar: const Icon(Icons.monetization_on, size: 16),
                          label: Text(
                            '₱${st.visibleCoinsTotal.toStringAsFixed(0)} live',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('All (${st.devices.length})'),
                          selected: st.selectedRouterFilter == null,
                          onSelected: (_) => ctrl.setRouterFilter(null),
                        ),
                      ),
                      for (final label in st.routerLabels)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(label),
                            selected: st.selectedRouterFilter == label,
                            onSelected: (_) => ctrl.setRouterFilter(label),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: st.loading && st.devices.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : (devices.isEmpty
                    ? Center(
                        child: Text(
                          st.error ?? 'Walang JuanFi device na nakita.',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: ctrl.loadDevices,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          itemCount: devices.length,
                          itemBuilder: (_, idx) {
                            final dev = devices[idx];
                            final coins = st.coinsByKey[dev.key];
                            return _JuanfiDeviceCard(
                              device: dev,
                              coins: coins,
                              onCheckCoins: () => ctrl.checkDeviceCoins(dev),
                              onAction: (action, label) =>
                                  _confirmAndRunAction(dev, action, label),
                            );
                          },
                        ),
                      )),
          ),
        ],
      ),
    );
  }
}

class _JuanfiDeviceCard extends StatelessWidget {
  const _JuanfiDeviceCard({
    required this.device,
    required this.coins,
    required this.onCheckCoins,
    required this.onAction,
  });

  final JuanfiDevice device;
  final JuanfiCoins? coins;
  final VoidCallback onCheckCoins;
  final void Function(String action, String label) onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasCoins = coins != null && !coins!.loading && coins!.error == null;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        device.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${device.routerLabel} · ${device.ip}',
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                if (hasCoins)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: coins!.netOnline
                          ? Colors.green.shade100
                          : Colors.red.shade100,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      coins!.netOnline ? 'ONLINE' : 'OFFLINE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: coins!.netOnline
                            ? Colors.green.shade900
                            : Colors.red.shade900,
                      ),
                    ),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'Device actions',
                  onSelected: (value) {
                    final label = switch (value) {
                      'restart' => 'Restart NodeMCU',
                      'resetCoins' => 'Reset Coins',
                      'resetTotalCoins' => 'Reset Total Coins',
                      'resetCustomers' => 'Reset Customers',
                      _ => value,
                    };
                    onAction(value, label);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'restart', child: Text('Restart NodeMCU')),
                    PopupMenuItem(value: 'resetCoins', child: Text('Reset Coins')),
                    PopupMenuItem(
                      value: 'resetTotalCoins',
                      child: Text('Reset Total Coins'),
                    ),
                    PopupMenuItem(
                      value: 'resetCustomers',
                      child: Text('Reset Customers'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (coins?.loading == true)
                  const Row(
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 8),
                      Text('Checking live coins...'),
                    ],
                  )
                else if (coins?.error != null)
                  Expanded(
                    child: Text(
                      coins!.error!,
                      style: TextStyle(fontSize: 12, color: cs.error),
                    ),
                  )
                else if (hasCoins)
                  Expanded(
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Coins: ₱${coins!.coins.toStringAsFixed(0)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text('Total: ₱${coins!.totalCoins.toStringAsFixed(0)}'),
                        Text('Cust: ${coins!.customers}'),
                        if (coins!.version.isNotEmpty) Text('v${coins!.version}'),
                      ],
                    ),
                  )
                else
                  Expanded(
                    child: Text(
                      'Tap refresh para makita ang live coins.',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  ),
                IconButton(
                  tooltip: 'Refresh coins',
                  onPressed: coins?.loading == true ? null : onCheckCoins,
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
