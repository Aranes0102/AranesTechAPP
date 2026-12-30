import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/soa_models.dart';
import 'soa_controller.dart';
import 'soa_settings_screen.dart';

class SoaHistoryScreen extends ConsumerStatefulWidget {
  const SoaHistoryScreen({super.key});

  @override
  ConsumerState<SoaHistoryScreen> createState() => _SoaHistoryScreenState();
}

class _SoaHistoryScreenState extends ConsumerState<SoaHistoryScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(soaHistoryControllerProvider.notifier).load(),
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _resend(SoaRecord rec) async {
    final messenger = ScaffoldMessenger.of(context);
    String email = rec.customerEmail.trim();
    if (email.isEmpty) {
      final ctrl = TextEditingController();
      final entered = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Send SOA Email'),
          content: TextField(
            controller: ctrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Customer Email',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Send'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (entered == null || entered.isEmpty) return;
      email = entered;
    }
    try {
      final updated = await ref
          .read(soaHistoryControllerProvider.notifier)
          .resendEmail(rec.id, email: email);
      messenger.showSnackBar(
        SnackBar(
          content: Text(updated.emailStatus == 'sent'
              ? 'Naipadala ang ${rec.soaNo} sa ${updated.customerEmail}!'
              : (updated.emailError.isNotEmpty
                  ? updated.emailError
                  : 'Hindi naipadala ang email.')),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _runAction(Future<void> Function() fn, {String? okMsg}) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await fn();
      if (okMsg != null) {
        messenger.showSnackBar(SnackBar(content: Text(okMsg)));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(soaHistoryControllerProvider);
    final ctrl = ref.read(soaHistoryControllerProvider.notifier);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('SOA History & Receipts'),
        actions: [
          IconButton(
            tooltip: 'Format & Printer Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SoaSettingsScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: st.loading
                ? null
                : () => ctrl.load(query: _searchCtrl.text),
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
                  onSubmitted: (q) => ctrl.load(query: q),
                  decoration: InputDecoration(
                    hintText: 'Hanapin SOA #, customer, email...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_forward),
                      onPressed: () => ctrl.load(query: _searchCtrl.text),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final e in const <(String, String)>[
                        ('all', 'All'),
                        ('ipoe', 'IPoE'),
                        ('pppoe', 'PPPoE'),
                        ('vpn', 'VPN'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(e.$2),
                            selected: st.serviceFilter == e.$1,
                            onSelected: (_) => ctrl.setFilter(
                              e.$1,
                              query: _searchCtrl.text,
                            ),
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
                : st.items.isEmpty
                    ? Center(
                        child: Text(
                          st.error ?? 'Wala pang SOA record.',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => ctrl.load(query: _searchCtrl.text),
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          itemCount: st.items.length,
                          itemBuilder: (_, idx) {
                            final r = st.items[idx];
                            final (statusLabel, statusColor) =
                                switch (r.emailStatus) {
                              'sent' => ('EMAIL SENT', Colors.green.shade700),
                              'skipped_no_email' => (
                                'NO EMAIL',
                                Colors.orange.shade800
                              ),
                              'failed' => ('FAILED', Colors.red.shade700),
                              _ => ('NOT SENT', cs.onSurfaceVariant),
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
                                            r.soaNo,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: statusColor.withValues(
                                                alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            statusLabel,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: statusColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${r.customerName} · ${r.serviceType.toUpperCase()}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      'PHP ${r.amount.toStringAsFixed(2)} · ${r.method.toUpperCase()}'
                                      '${r.refNo.isNotEmpty ? " (${r.refNo})" : ""}'
                                      '${r.creditsAdded > 0 ? " · +${r.creditsAdded} cr" : ""}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    if (r.customerEmail.isNotEmpty)
                                      Text(
                                        r.customerEmail,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        FilledButton.tonalIcon(
                                          onPressed: () => _runAction(
                                            () => ctrl.printBluetooth(r),
                                            okMsg:
                                                'Na-print ang ${r.soaNo}!',
                                          ),
                                          icon:
                                              const Icon(Icons.print, size: 16),
                                          label: const Text('Print 58mm'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _runAction(
                                            () => ctrl.shareThermalPng(r),
                                          ),
                                          icon:
                                              const Icon(Icons.share, size: 16),
                                          label: const Text('Fun Print'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _runAction(
                                            () => ctrl.sharePdf(r),
                                          ),
                                          icon: const Icon(Icons.picture_as_pdf,
                                              size: 16),
                                          label: const Text('A4 PDF'),
                                        ),
                                        TextButton.icon(
                                          onPressed: () => _resend(r),
                                          icon: const Icon(Icons.email_outlined,
                                              size: 16),
                                          label: const Text('Resend'),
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
