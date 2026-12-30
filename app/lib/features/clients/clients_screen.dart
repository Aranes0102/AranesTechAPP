import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/isp_api.dart';
import '../customers/customers_screen.dart';
import '../routers/routers_controller.dart';
import 'clients_controller.dart';

class ClientsScreen extends ConsumerStatefulWidget {
  const ClientsScreen({super.key});

  @override
  ConsumerState<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends ConsumerState<ClientsScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(_ensureInitialLoad);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _ensureInitialLoad() async {
    var rState = ref.read(routersControllerProvider);
    if (rState.routers.isEmpty && !rState.loadingRouters) {
      await ref.read(routersControllerProvider.notifier).loadRouters();
      rState = ref.read(routersControllerProvider);
    }
    final rid = rState.selectedRouterId;
    if (rid != null && rid.isNotEmpty) {
      final cState = ref.read(clientsControllerProvider);
      if (cState.routerId != rid && !cState.loading) {
        await ref.read(clientsControllerProvider.notifier).loadForRouter(rid);
      }
    }
  }

  Future<void> _runConfirmed({
    required String title,
    required String message,
    required String confirmLabel,
    required Future<void> Function() action,
    required String successText,
    bool destructive = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(dlgCtx).colorScheme.error,
                    foregroundColor: Theme.of(dlgCtx).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(dlgCtx, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(successText)));
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Hindi nagtagumpay ang aksyon.')),
      );
    }
  }

  Future<void> _openAddTimeDialog(String username) async {
    int seconds = 3600;
    final customCtrl = TextEditingController();
    final chosen = await showDialog<int>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Add Time · $username'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final preset in const [
                    (1800, '30m'),
                    (3600, '1h'),
                    (10800, '3h'),
                    (86400, '1d'),
                  ])
                    ChoiceChip(
                      label: Text(preset.$2),
                      selected: customCtrl.text.isEmpty && seconds == preset.$1,
                      onSelected: (_) => setDlg(() {
                        customCtrl.clear();
                        seconds = preset.$1;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: customCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setDlg(() {}),
                decoration: const InputDecoration(
                  labelText: 'Custom minutes (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final customMin = int.tryParse(customCtrl.text.trim());
                if (customMin != null && customMin > 0) {
                  Navigator.pop(dlgCtx, customMin * 60);
                } else {
                  Navigator.pop(dlgCtx, seconds);
                }
              },
              child: const Text('Add Time'),
            ),
          ],
        ),
      ),
    );
    customCtrl.dispose();
    if (chosen == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(clientsControllerProvider.notifier)
          .addHotspotTime(name: username, seconds: chosen);
      messenger.showSnackBar(
        SnackBar(content: Text('Added ${(chosen / 60).round()}m to $username!')),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Hindi madagdagan ang oras.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final rState = ref.watch(routersControllerProvider);
    final st = ref.watch(clientsControllerProvider);
    final ctrl = ref.read(clientsControllerProvider.notifier);
    final cs = Theme.of(context).colorScheme;
    final q = _searchCtrl.text.trim().toLowerCase();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clients'),
        actions: [
          IconButton(
            tooltip: 'Customer Accounts (Add / Edit)',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CustomersScreen(),
              ),
            ),
            icon: const Icon(Icons.manage_accounts_outlined),
          ),
          IconButton(
            tooltip: 'Refresh clients',
            onPressed: (st.loading || st.routerId == null)
                ? null
                : () => ctrl.loadForRouter(st.routerId!),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (rState.routers.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: rState.routers.any((r) => r.id == (st.routerId ?? rState.selectedRouterId))
                        ? (st.routerId ?? rState.selectedRouterId)
                        : rState.routers.first.id,
                    decoration: const InputDecoration(
                      labelText: 'Active Router',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: rState.routers
                        .map((r) => DropdownMenuItem(
                              value: r.id,
                              child: Text(r.displayName),
                            ))
                        .toList(),
                    onChanged: (rid) {
                      if (rid == null) return;
                      ref.read(routersControllerProvider.notifier).selectRouter(rid);
                      ctrl.loadForRouter(rid);
                    },
                  ),
                const SizedBox(height: 8),
                SegmentedButton<ClientSection>(
                  segments: const [
                    ButtonSegment(
                      value: ClientSection.pppoe,
                      icon: Icon(Icons.cable, size: 18),
                      label: Text('PPPoE'),
                    ),
                    ButtonSegment(
                      value: ClientSection.hotspot,
                      icon: Icon(Icons.wifi, size: 18),
                      label: Text('Hotspot'),
                    ),
                  ],
                  selected: {st.section},
                  onSelectionChanged: (s) => ctrl.setSection(s.first),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Hanapin ang username, IP, o MAC...',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: st.section == ClientSection.pppoe
                        ? [
                            _chip('active', 'Active (${st.pppActive.length})', st.subFilter, ctrl.setSubFilter),
                            _chip('secrets', 'Secrets (${st.pppSecrets.length})', st.subFilter, ctrl.setSubFilter),
                            _chip('disabled', 'Disabled (${st.pppSecrets.where((s) => s.disabled).length})', st.subFilter, ctrl.setSubFilter),
                            _chip('reconnect', 'Reconnect (${st.pppReconnect.length})', st.subFilter, ctrl.setSubFilter),
                          ]
                        : [
                            _chip('active', 'Active (${st.hsActive.length})', st.subFilter, ctrl.setSubFilter),
                            _chip('users', 'Users (${st.hsUsers.length})', st.subFilter, ctrl.setSubFilter),
                            _chip('bindings', 'Bindings (${st.hsBindings.length})', st.subFilter, ctrl.setSubFilter),
                          ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: st.loading
                ? const Center(child: CircularProgressIndicator())
                : (st.error != null && st.error!.isNotEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            st.error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: cs.error),
                          ),
                        ),
                      )
                    : _buildList(st, ctrl, q)),
          ),
        ],
      ),
    );
  }

  Widget _chip(
    String value,
    String label,
    String current,
    ValueChanged<String> onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: current == value,
        onSelected: (_) => onTap(value),
      ),
    );
  }

  Widget _buildList(ClientsState st, ClientsController ctrl, String q) {
    if (st.section == ClientSection.pppoe) {
      if (st.subFilter == 'active') {
        final items = st.pppActive
            .where((a) =>
                q.isEmpty ||
                a.name.toLowerCase().contains(q) ||
                a.address.toLowerCase().contains(q) ||
                a.callerId.toLowerCase().contains(q))
            .toList();
        if (items.isEmpty) return const Center(child: Text('Walang active PPPoE session.'));
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final a = items[i];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.cable, size: 18)),
                title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${a.address} · ${a.uptime}\n${a.callerId}'),
                isThreeLine: a.callerId.isNotEmpty,
                trailing: TextButton(
                  onPressed: () => _runConfirmed(
                    title: 'Suspend PPPoE?',
                    message: 'Putulin ang koneksyon ni "${a.name}"?',
                    confirmLabel: 'Suspend',
                    destructive: true,
                    action: () => ctrl.suspendPpp(a.name),
                    successText: 'Suspended: ${a.name}',
                  ),
                  child: const Text('Suspend'),
                ),
              ),
            );
          },
        );
      }
      if (st.subFilter == 'reconnect') {
        if (st.pppReconnect.isEmpty) {
          return const Center(child: Text('Walang reconnect request.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          itemCount: st.pppReconnect.length,
          itemBuilder: (_, i) {
            final req = st.pppReconnect[i];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.restart_alt, size: 18)),
                title: Text(req.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text([req.requestedAt, req.note].where((s) => s.isNotEmpty).join(' · ')),
              ),
            );
          },
        );
      }
      final items = st.pppSecrets
          .where((s) => st.subFilter != 'disabled' || s.disabled)
          .where((s) =>
              q.isEmpty ||
              s.name.toLowerCase().contains(q) ||
              s.profile.toLowerCase().contains(q) ||
              s.comment.toLowerCase().contains(q))
          .toList();
      if (items.isEmpty) return const Center(child: Text('Walang PPPoE secret.'));
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final s = items[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: s.disabled ? Colors.red.shade100 : Colors.green.shade100,
                child: Icon(
                  s.disabled ? Icons.block : Icons.check_circle_outline,
                  color: s.disabled ? Colors.red.shade800 : Colors.green.shade800,
                  size: 18,
                ),
              ),
              title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text([
                if (s.profile.isNotEmpty) s.profile,
                s.disabled ? 'Disabled' : 'Enabled',
                if (s.lastLoggedOut.isNotEmpty) 'Last out: ${s.lastLoggedOut}',
              ].join(' · ')),
              trailing: TextButton(
                onPressed: () => s.disabled
                    ? _runConfirmed(
                        title: 'Reactivate PPPoE?',
                        message: 'Ibalik ang koneksyon ni "${s.name}"?',
                        confirmLabel: 'Reactivate',
                        action: () => ctrl.reactivatePpp(s.name),
                        successText: 'Reactivated: ${s.name}',
                      )
                    : _runConfirmed(
                        title: 'Suspend PPPoE?',
                        message: 'Putulin ang koneksyon ni "${s.name}"?',
                        confirmLabel: 'Suspend',
                        destructive: true,
                        action: () => ctrl.suspendPpp(s.name),
                        successText: 'Suspended: ${s.name}',
                      ),
                child: Text(s.disabled ? 'Reactivate' : 'Suspend'),
              ),
            ),
          );
        },
      );
    }

    // Hotspot section
    if (st.subFilter == 'active') {
      final items = st.hsActive
          .where((a) =>
              q.isEmpty ||
              a.user.toLowerCase().contains(q) ||
              a.address.toLowerCase().contains(q) ||
              a.macAddress.toLowerCase().contains(q))
          .toList();
      if (items.isEmpty) return const Center(child: Text('Walang active Hotspot session.'));
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final a = items[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.wifi, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          a.user,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (a.sessionTimeLeft.isNotEmpty)
                        Chip(
                          label: Text(a.sessionTimeLeft, style: const TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  Text(
                    '${a.address} · ${a.macAddress} · ${a.uptime}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _openAddTimeDialog(a.user),
                        icon: const Icon(Icons.more_time, size: 16),
                        label: const Text('+Time'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _runConfirmed(
                          title: 'Kick Hotspot User?',
                          message: 'I-disconnect ang active session ni "${a.user}"?',
                          confirmLabel: 'Kick',
                          action: () => ctrl.kickHotspot(a.user),
                          successText: 'Kicked: ${a.user}',
                        ),
                        icon: const Icon(Icons.logout, size: 16),
                        label: const Text('Kick'),
                      ),
                      if (a.macAddress.isNotEmpty)
                        TextButton.icon(
                          onPressed: () => _runConfirmed(
                            title: 'Ban MAC Address?',
                            message:
                                'I-ban ang device ${a.macAddress} (${a.user})? Buburahin din ang active user kung meron.',
                            confirmLabel: 'Ban MAC',
                            destructive: true,
                            action: () => ctrl.banHotspot(mac: a.macAddress, name: a.user),
                            successText: 'Banned: ${a.macAddress}',
                          ),
                          icon: const Icon(Icons.block, size: 16),
                          label: const Text('Ban'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    if (st.subFilter == 'bindings') {
      final items = st.hsBindings
          .where((b) =>
              q.isEmpty ||
              b.name.toLowerCase().contains(q) ||
              b.mac.toLowerCase().contains(q))
          .toList();
      if (items.isEmpty) return const Center(child: Text('Walang IPoE binding.'));
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final b = items[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: b.bound ? Colors.green.shade100 : Colors.grey.shade200,
                child: Icon(
                  b.bound ? Icons.link : Icons.link_off,
                  color: b.bound ? Colors.green.shade800 : Colors.grey.shade700,
                  size: 18,
                ),
              ),
              title: Text(
                b.name.isNotEmpty ? b.name : b.mac,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text([
                b.mac,
                if (b.maxLimit.isNotEmpty) b.maxLimit,
                if (b.permanent) 'Permanent' else if (b.unbindAt.isNotEmpty) 'Unbind: ${b.unbindAt}',
              ].join(' · ')),
            ),
          );
        },
      );
    }

    final users = st.hsUsers
        .where((u) =>
            q.isEmpty ||
            u.name.toLowerCase().contains(q) ||
            u.comment.toLowerCase().contains(q))
        .toList();
    if (users.isEmpty) return const Center(child: Text('Walang Hotspot user.'));
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      itemCount: users.length,
      itemBuilder: (_, i) {
        final u = users[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text([
              if (u.profile.isNotEmpty) u.profile,
              if (u.limitUptime.isNotEmpty) 'Limit: ${u.limitUptime}',
              if (u.uptime.isNotEmpty) 'Used: ${u.uptime}',
            ].join(' · ')),
            trailing: IconButton(
              tooltip: 'Add time',
              icon: const Icon(Icons.more_time),
              onPressed: () => _openAddTimeDialog(u.name),
            ),
          ),
        );
      },
    );
  }
}
