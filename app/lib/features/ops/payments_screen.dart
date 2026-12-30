import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/ops_models.dart';
import '../soa/soa_controller.dart';
import 'payments_controller.dart';

class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen({super.key});

  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends ConsumerState<PaymentsScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(paymentsControllerProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmApprove(CustomerPaymentRequest p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Approve Payment?'),
        content: Text(
          'Aprubahan ang ₱${p.amount.toStringAsFixed(0)} (${p.method.toUpperCase()} ****${p.last4}) ni ${p.customerName}? Uusad agad ang next due date.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx, true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(paymentsControllerProvider.notifier).approve(p.id);
      messenger.showSnackBar(
        SnackBar(content: Text('Approved payment from ${p.customerName}!')),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _confirmReject(CustomerPaymentRequest p) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _RejectPaymentDialog(payment: p),
    );
    if (result == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(paymentsControllerProvider.notifier)
          .reject(p.id, note: result);
      messenger.showSnackBar(
        SnackBar(content: Text('Rejected payment from ${p.customerName}.')),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _printSoaForPayment(CustomerPaymentRequest p) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ctrl = ref.read(soaHistoryControllerProvider.notifier);
      final rec = await ctrl.ensureForPayment(p.id);
      await ctrl.printBluetooth(rec);
      messenger.showSnackBar(
        SnackBar(content: Text('Na-print ang ${rec.soaNo}!')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _shareSoaForPayment(CustomerPaymentRequest p) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ctrl = ref.read(soaHistoryControllerProvider.notifier);
      final rec = await ctrl.ensureForPayment(p.id);
      await ctrl.shareThermalPng(rec);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _openProofViewer(CustomerPaymentRequest p) async {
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
                      'Proof · ${p.customerName}',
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
                      .read(paymentsControllerProvider.notifier)
                      .fetchScreenshot(p.id),
                  builder: (_, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      );
                    }
                    if (snap.hasError || snap.data == null || snap.data!.isEmpty) {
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
    final st = ref.watch(paymentsControllerProvider);
    final ctrl = ref.read(paymentsControllerProvider.notifier);
    final items = st.filtered(query: _searchCtrl.text);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Payments'),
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
                    hintText: 'Hanapin ang customer o last 4 ref...',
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
                      for (final e in <(String, String)>[
                        ('pending', 'Pending (${st.pendingCount})'),
                        ('approved', 'Approved'),
                        ('rejected', 'Rejected'),
                        ('all', 'All (${st.items.length})'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(e.$2),
                            selected: st.statusFilter == e.$1,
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
                : (items.isEmpty
                    ? Center(
                        child: Text(
                          st.error ?? 'Walang payment request sa filter na ito.',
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
                              'approved' => Colors.green.shade700,
                              'rejected' => Colors.red.shade700,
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
                                            p.customerName,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: badgeColor.withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            p.status.toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: badgeColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '₱${p.amount.toStringAsFixed(0)} · ${p.method.toUpperCase()}'
                                      '${p.last4.isNotEmpty ? " · ****${p.last4}" : ""}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (p.at.isNotEmpty)
                                      Text(
                                        p.at.split('T').first,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    if (p.note.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          'Note: ${p.note}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        if (p.hasScreenshot)
                                          OutlinedButton.icon(
                                            onPressed: () => _openProofViewer(p),
                                            icon: const Icon(Icons.image_outlined, size: 16),
                                            label: const Text('View Proof'),
                                          ),
                                        if (p.isPending) ...[
                                          FilledButton.tonalIcon(
                                            onPressed: () => _confirmApprove(p),
                                            icon: const Icon(Icons.check, size: 16),
                                            label: const Text('Approve'),
                                          ),
                                          TextButton.icon(
                                            onPressed: () => _confirmReject(p),
                                            icon: Icon(Icons.close,
                                                size: 16, color: cs.error),
                                            label: Text('Reject',
                                                style: TextStyle(color: cs.error)),
                                          ),
                                        ],
                                        if (p.status == 'approved') ...[
                                          FilledButton.tonalIcon(
                                            onPressed: () =>
                                                _printSoaForPayment(p),
                                            icon: const Icon(Icons.print, size: 16),
                                            label: const Text('Print 58mm'),
                                          ),
                                          OutlinedButton.icon(
                                            onPressed: () =>
                                                _shareSoaForPayment(p),
                                            icon: const Icon(Icons.share, size: 16),
                                            label: const Text('Fun Print'),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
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

class _RejectPaymentDialog extends StatefulWidget {
  const _RejectPaymentDialog({required this.payment});

  final CustomerPaymentRequest payment;

  @override
  State<_RejectPaymentDialog> createState() => _RejectPaymentDialogState();
}

class _RejectPaymentDialogState extends State<_RejectPaymentDialog> {
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payment;
    return AlertDialog(
      title: const Text('Reject Payment?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Tanggihan ang bayad ni ${p.customerName} (₱${p.amount.toStringAsFixed(0)})?'),
          const SizedBox(height: 10),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Reason / Note (optional)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(context, _noteCtrl.text.trim()),
          child: const Text('Reject'),
        ),
      ],
    );
  }
}
