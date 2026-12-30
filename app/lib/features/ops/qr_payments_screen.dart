import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/isp_api.dart';
import '../../core/models/ops_models.dart';
import 'qr_payments_controller.dart';

class QrPaymentsScreen extends ConsumerStatefulWidget {
  const QrPaymentsScreen({super.key});

  @override
  ConsumerState<QrPaymentsScreen> createState() => _QrPaymentsScreenState();
}

class _QrPaymentsScreenState extends ConsumerState<QrPaymentsScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(qrPaymentsControllerProvider.notifier).load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _approve(AdminQrPayment p) async {
    final refCtrl = TextEditingController(
      text: p.refNo.isNotEmpty ? p.refNo : p.extractedRefNo,
    );
    final refNo = await showDialog<String>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Approve QR / VPN Payment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${p.displayName} · ₱${p.expectedAmount.toStringAsFixed(0)} (${p.purposeLabel})',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: refCtrl,
              decoration: const InputDecoration(
                labelText: 'GCash Reference Number *',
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
              final r = refCtrl.text.trim();
              if (r.isEmpty) return;
              Navigator.pop(dlgCtx, r);
            },
            child: const Text('Approve & Credit'),
          ),
        ],
      ),
    );
    refCtrl.dispose();
    if (refNo == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(qrPaymentsControllerProvider.notifier)
          .approve(orderId: p.id, refNo: refNo);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Approved ${p.purposeLabel} for ${p.displayName}!'),
        ),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _reject(AdminQrPayment p) async {
    final reasonCtrl = TextEditingController(text: 'Hindi tumugma ang resibo');
    final reason = await showDialog<String>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Reject QR Payment?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tanggihan ang ₱${p.expectedAmount.toStringAsFixed(0)} ni ${p.displayName}?'),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Reason',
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
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dlgCtx).colorScheme.error,
              foregroundColor: Theme.of(dlgCtx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dlgCtx, reasonCtrl.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    reasonCtrl.dispose();
    if (reason == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(qrPaymentsControllerProvider.notifier)
          .reject(orderId: p.id, reason: reason);
      messenger.showSnackBar(
        SnackBar(content: Text('Rejected payment from ${p.displayName}.')),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _viewReceipt(AdminQrPayment p) async {
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Receipt · ${p.displayName}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(dlgCtx),
                  ),
                ],
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: FutureBuilder<Uint8List>(
                  future: ref
                      .read(qrPaymentsControllerProvider.notifier)
                      .fetchReceipt(p.id),
                  builder: (_, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      );
                    }
                    if (snap.hasError ||
                        snap.data == null ||
                        snap.data!.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Hindi ma-load ang screenshot.'),
                      );
                    }
                    return InteractiveViewer(
                      child: Image.memory(snap.data!, fit: BoxFit.contain),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(qrPaymentsControllerProvider);
    final ctrl = ref.read(qrPaymentsControllerProvider.notifier);
    final items = st.filtered(query: _searchCtrl.text);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('VPN / QR Approvals'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: st.loading ? null : ctrl.load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Hanapin user, email, o ref #...',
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
                        child: FilterChip(
                          label: const Text('VPN Only'),
                          selected: st.vpnOnly,
                          onSelected: (_) => ctrl.toggleVpnOnly(),
                        ),
                      ),
                      for (final e in const <(String, String)>[
                        ('needs_action', 'Needs Action'),
                        ('pending_verification', 'Pending'),
                        ('audited', 'Verified'),
                        ('rejected', 'Rejected'),
                        ('all', 'All'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(e.$2),
                            selected: st.filter == e.$1,
                            onSelected: (_) => ctrl.setFilter(e.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: st.loading && st.items.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? Center(
                        child: Text(
                          st.error ?? 'Walang QR/VPN payment sa filter na ito.',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: ctrl.load,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          itemCount: items.length,
                          itemBuilder: (_, idx) {
                            final p = items[idx];
                            final badgeColor = switch (p.status) {
                              'verified' => Colors.green.shade700,
                              'rejected' || 'revoked_fake' => Colors.red.shade700,
                              _ => Colors.orange.shade800,
                            };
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
                                          child: Text(
                                            p.displayName,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: badgeColor.withValues(
                                                alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            p.status
                                                .replaceAll('_', ' ')
                                                .toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: badgeColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '₱${p.expectedAmount.toStringAsFixed(0)} · ${p.purposeLabel}'
                                      '${p.label.isNotEmpty ? " · ${p.label}" : ""}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (p.userEmail.isNotEmpty)
                                      Text(
                                        p.userEmail,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    if (p.extractedRefNo.isNotEmpty ||
                                        p.refNo.isNotEmpty)
                                      Text(
                                        'Ref: ${p.refNo.isNotEmpty ? p.refNo : p.extractedRefNo}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    if (p.mismatchReason.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: cs.errorContainer,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            p.mismatchReason,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: cs.onErrorContainer,
                                            ),
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        if (p.hasReceipt)
                                          OutlinedButton.icon(
                                            onPressed: () => _viewReceipt(p),
                                            icon: const Icon(
                                              Icons.image_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('View Receipt'),
                                          ),
                                        if (p.isPending) ...[
                                          FilledButton.tonalIcon(
                                            onPressed: () => _approve(p),
                                            icon: const Icon(Icons.check,
                                                size: 16),
                                            label: const Text('Approve'),
                                          ),
                                          TextButton.icon(
                                            onPressed: () => _reject(p),
                                            icon: Icon(Icons.close,
                                                size: 16, color: cs.error),
                                            label: Text(
                                              'Reject',
                                              style: TextStyle(color: cs.error),
                                            ),
                                          ),
                                        ],
                                        if (p.status == 'verified' && !p.audited)
                                          OutlinedButton.icon(
                                            onPressed: () =>
                                                ctrl.markAudited(p.id),
                                            icon: const Icon(
                                              Icons.verified_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('Mark Audited'),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
