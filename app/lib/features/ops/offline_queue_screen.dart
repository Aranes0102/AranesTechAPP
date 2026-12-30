import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/offline/offline_queue.dart';

class OfflineQueueScreen extends ConsumerWidget {
  const OfflineQueueScreen({super.key});

  Future<void> _confirmRemove(
    BuildContext context,
    WidgetRef ref,
    OfflineQueueItem item,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Remove Pending Item?'),
        content: Text(
          'Burahin ang "${item.title}" (${item.subtitle})? Hindi na ito ma-si-sync sa server.',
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
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(offlineQueueControllerProvider.notifier).removeItem(item.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(offlineQueueControllerProvider);
    final ctrl = ref.read(offlineQueueControllerProvider.notifier);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('Offline Sync Queue (${st.pendingCount})'),
        actions: [
          TextButton.icon(
            onPressed: (st.syncing || !st.hasPending)
                ? null
                : () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final res = await ctrl.syncNow();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          res.synced > 0
                              ? 'Synced ${res.synced} item(s)${res.failed > 0 ? ", ${res.failed} pending" : ""}!'
                              : (res.failed > 0
                                  ? 'Wala pang signal — ${res.failed} item(s) still queued.'
                                  : 'Walang naka-queue.'),
                        ),
                      ),
                    );
                  },
            icon: st.syncing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync, size: 18),
            label: Text(st.syncing ? 'Syncing...' : 'Sync All Now'),
          ),
        ],
      ),
      body: st.items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_done_outlined,
                      size: 56,
                      color: Colors.green.shade700,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Lahat ng field records ay naka-sync na!',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    if (st.lastSyncSummary.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        st.lastSyncSummary,
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: st.items.length,
              itemBuilder: (_, idx) {
                final item = st.items[idx];
                final badgeColor = switch (item.kind) {
                  OfflineActionKind.harvest => Colors.teal.shade700,
                  OfflineActionKind.cashPayment => Colors.indigo.shade700,
                  OfflineActionKind.pinCoord => Colors.orange.shade800,
                };
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: badgeColor.withValues(alpha: 0.14),
                      child: Icon(
                        switch (item.kind) {
                          OfflineActionKind.harvest => Icons.monetization_on_outlined,
                          OfflineActionKind.cashPayment => Icons.payments_outlined,
                          OfflineActionKind.pinCoord => Icons.add_location_alt_outlined,
                        },
                        color: badgeColor,
                      ),
                    ),
                    title: Text(
                      item.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${item.kindLabel} · ${item.subtitle}'),
                        if (item.attempts > 0 || item.lastError.isNotEmpty)
                          Text(
                            'Retries: ${item.attempts}${item.lastError.isNotEmpty ? " · ${item.lastError}" : ""}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: cs.error,
                            ),
                          ),
                      ],
                    ),
                    trailing: IconButton(
                      tooltip: 'Remove',
                      icon: Icon(Icons.delete_outline, color: cs.error),
                      onPressed: () => _confirmRemove(context, ref, item),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
