import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/ops_models.dart';
import '../auth/auth_controller.dart';
import 'assign_job_sheet.dart';
import 'staff_pay_controller.dart';

class StaffPayScreen extends ConsumerStatefulWidget {
  const StaffPayScreen({super.key});

  @override
  ConsumerState<StaffPayScreen> createState() => _StaffPayScreenState();
}

enum _StaffPayTab { currentWeek, history }

class _StaffPayScreenState extends ConsumerState<StaffPayScreen> {
  _StaffPayTab _tab = _StaffPayTab.currentWeek;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(staffPayControllerProvider.notifier).load();
    });
  }

  Future<void> _showValeDialog(StaffPayRow row) async {
    final ctrl = TextEditingController(
      text: row.vale > 0 ? row.vale.toStringAsFixed(0) : '',
    );
    final res = await showDialog<double>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text('Set Vale · ${row.fullName}'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Vale / Cash Advance (₱)',
            border: OutlineInputBorder(),
            hintText: '0',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final raw = ctrl.text.trim();
              final val = raw.isEmpty ? 0.0 : double.tryParse(raw);
              if (val == null || val < 0) return;
              Navigator.pop(dlgCtx, val);
            },
            child: const Text('Save Vale'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (res == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(staffPayControllerProvider.notifier)
          .setVale(staff: row.username, vale: res);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Saved vale ₱${res.toStringAsFixed(0)} for ${row.fullName}.',
          ),
        ),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Hindi ma-update ang vale.')),
      );
    }
  }

  Future<void> _showMarkPaidDialog(StaffPayRow row) async {
    var method = 'gcash';
    final refCtrl = TextEditingController();
    final res = await showDialog<({String method, String ref})>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('Mark Paid · ${row.fullName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Take-home: ₱${row.takeHome.toStringAsFixed(0)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: method,
                decoration: const InputDecoration(
                  labelText: 'Method',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(value: 'gcash', child: Text('GCash')),
                  DropdownMenuItem(value: 'cash', child: Text('Cash')),
                  DropdownMenuItem(value: 'bank', child: Text('Bank')),
                ],
                onChanged: (v) {
                  if (v != null) setDlgState(() => method = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: refCtrl,
                decoration: const InputDecoration(
                  labelText: 'Reference # (optional)',
                  border: OutlineInputBorder(),
                  isDense: true,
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
              onPressed: () => Navigator.pop(
                dlgCtx,
                (method: method, ref: refCtrl.text.trim()),
              ),
              child: const Text('Confirm Paid'),
            ),
          ],
        ),
      ),
    );
    refCtrl.dispose();
    if (res == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(staffPayControllerProvider.notifier).setPayout(
            staff: row.username,
            status: 'paid',
            method: res.method,
            ref: res.ref,
          );
      messenger.showSnackBar(
        SnackBar(content: Text('${row.fullName} marked as PAID!')),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Hindi ma-update ang payout status.')),
      );
    }
  }

  Future<void> _confirmAction({
    required String title,
    required String content,
    required String confirmLabel,
    required Future<void> Function() action,
    required String successText,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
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
      messenger.showSnackBar(const SnackBar(content: Text('Hindi nagtagumpay ang aksyon.')));
    }
  }

  Future<void> _openAddJobDialog(StaffPaySnapshot? snap) async {
    final fallbackStaff = (snap?.rows ?? const <StaffPayRow>[])
        .map((r) => r.username)
        .toList();
    final saved = await showAssignJobSheet(
      context,
      ref,
      fallbackStaff: fallbackStaff,
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Job added to Schedule!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final st = ref.watch(staffPayControllerProvider);
    final ctrl = ref.read(staffPayControllerProvider.notifier);
    final snap = st.snapshot;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff Pay (Sahod Ko)'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: (st.loading || st.loadingHistory)
                ? null
                : () {
                    if (_tab == _StaffPayTab.history) {
                      ctrl.loadHistory();
                    } else {
                      ctrl.load(week: snap?.week);
                    }
                  },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: _tab == _StaffPayTab.currentWeek
          ? FloatingActionButton.extended(
              onPressed: () => _openAddJobDialog(snap),
              icon: const Icon(Icons.add),
              label: const Text('Add Job'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: SegmentedButton<_StaffPayTab>(
              segments: const [
                ButtonSegment(
                  value: _StaffPayTab.currentWeek,
                  label: Text('Current Week'),
                ),
                ButtonSegment(
                  value: _StaffPayTab.history,
                  label: Text('History'),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (s) {
                final next = s.first;
                setState(() => _tab = next);
                if (next == _StaffPayTab.history && st.history.isEmpty) {
                  ctrl.loadHistory();
                }
              },
            ),
          ),
          if (_tab == _StaffPayTab.currentWeek && snap != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Previous week',
                    onPressed: st.loading ? null : () => ctrl.changeWeek(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      snap.weekEnd.isNotEmpty
                          ? '${snap.week} – ${snap.weekEnd}'
                          : snap.week,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next week',
                    onPressed: st.loading ? null : () => ctrl.changeWeek(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _tab == _StaffPayTab.history
                ? _HistoryList(
                    history: st.history,
                    loading: st.loadingHistory,
                    error: st.error,
                    onRefresh: ctrl.loadHistory,
                    onSelectWeek: (weekYmd) {
                      setState(() => _tab = _StaffPayTab.currentWeek);
                      ctrl.load(week: weekYmd);
                    },
                  )
                : (st.loading && snap == null
                    ? const Center(child: CircularProgressIndicator())
                    : (snap == null || snap.rows.isEmpty
                        ? Center(
                            child: Text(
                              st.error ?? 'Walang Staff Pay record sa linggong ito.',
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: () => ctrl.load(week: snap.week),
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                              itemCount: snap.rows.length,
                              itemBuilder: (_, idx) {
                                final row = snap.rows[idx];
                                return _StaffPayCard(
                                  row: row,
                                  isAdmin: user?.isAdmin ?? false,
                                  onSetVale: () => _showValeDialog(row),
                                  onMarkPaid: () => _showMarkPaidDialog(row),
                                  onUndoPaid: () => _confirmAction(
                                    title: 'Undo Paid?',
                                    content:
                                        'Ibalik sa PENDING ang payout ni ${row.fullName}?',
                                    confirmLabel: 'Undo Paid',
                                    action: () => ctrl.setPayout(
                                      staff: row.username,
                                      status: 'pending',
                                    ),
                                    successText: 'Payout set back to PENDING.',
                                  ),
                                  onMarkDone: (j) => _confirmAction(
                                    title: 'Mark as Tapos?',
                                    content:
                                        'Markahan bang Tapos ang "${j.kindLabel} · ${j.unit}"?',
                                    confirmLabel: 'Mark Tapos',
                                    action: () => ctrl.markJobDone(j.id, true),
                                    successText: 'Marked as Tapos!',
                                  ),
                                  onApprove: (j) => _confirmAction(
                                    title: 'Approve Job?',
                                    content:
                                        'Aprubahan ang "${j.kindLabel} · ${j.unit}" para maisama sa sahod?',
                                    confirmLabel: 'Approve',
                                    action: () => ctrl.approveJob(j.id, true),
                                    successText: 'Job approved!',
                                  ),
                                );
                              },
                            ),
                          ))),
          ),
        ],
      ),
    );
  }
}

class _HistoryList extends StatelessWidget {
  const _HistoryList({
    required this.history,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onSelectWeek,
  });

  final List<StaffPayHistoryWeek> history;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;
  final ValueChanged<String> onSelectWeek;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (loading && history.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (history.isEmpty) {
      return Center(
        child: Text(
          error ?? 'Walang payroll history.',
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        itemCount: history.length,
        itemBuilder: (_, idx) {
          final w = history[idx];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onSelectWeek(w.week),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            w.weekEnd.isNotEmpty
                                ? '${w.week} – ${w.weekEnd}'
                                : w.week,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const Icon(Icons.chevron_right, size: 18),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Gross: ₱${w.gross.toStringAsFixed(0)} · Net Base: ₱${w.netBase.toStringAsFixed(0)}',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                    if (w.staff.isNotEmpty) ...[
                      const Divider(height: 16),
                      for (final s in w.staff)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Expanded(child: Text(s.fullName)),
                              Text(
                                '₱${s.takeHome.toStringAsFixed(0)}',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: s.isPaid
                                      ? Colors.green.shade100
                                      : Colors.amber.shade100,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  s.isPaid ? 'PAID' : 'PENDING',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: s.isPaid
                                        ? Colors.green.shade900
                                        : Colors.amber.shade900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StaffPayCard extends StatelessWidget {
  const _StaffPayCard({
    required this.row,
    required this.isAdmin,
    required this.onSetVale,
    required this.onMarkPaid,
    required this.onUndoPaid,
    required this.onMarkDone,
    required this.onApprove,
  });

  final StaffPayRow row;
  final bool isAdmin;
  final VoidCallback onSetVale;
  final VoidCallback onMarkPaid;
  final VoidCallback onUndoPaid;
  final ValueChanged<StaffPayJob> onMarkDone;
  final ValueChanged<StaffPayJob> onApprove;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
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
                        row.fullName,
                        style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        row.staffRole,
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: row.isPaid ? Colors.green.shade100 : Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    row.isPaid ? 'PAID' : 'PENDING',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: row.isPaid ? Colors.green.shade900 : Colors.amber.shade900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('TAKE-HOME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      Text(
                        '₱${row.takeHome.toStringAsFixed(0)}',
                        style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Subtotal: ₱${row.subtotal.toStringAsFixed(0)}'),
                      Text('Vale: -₱${row.vale.toStringAsFixed(0)}'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (row.isPaid) ...[
              Text(
                'Paid via ${row.payoutMethod.toUpperCase()}${row.payoutAt.isNotEmpty ? ' · ${row.payoutAt}' : ''}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.green.shade700,
                ),
              ),
              const SizedBox(height: 6),
            ],
            if (isAdmin) ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: onSetVale,
                    icon: const Icon(Icons.remove_circle_outline, size: 17),
                    label: const Text('Set Vale'),
                  ),
                  if (!row.isPaid)
                    FilledButton.tonalIcon(
                      onPressed: onMarkPaid,
                      icon: const Icon(Icons.payments_outlined, size: 17),
                      label: const Text('Mark Paid'),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: onUndoPaid,
                      icon: const Icon(Icons.undo, size: 17),
                      label: const Text('Undo Paid'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Chip(label: Text('Install: ${row.installCount} (₱${row.installAmount.toStringAsFixed(0)})')),
                Chip(label: Text('Harvest: ${row.harvestCount} (₱${row.harvestAmount.toStringAsFixed(0)})')),
                Chip(label: Text('Repair: ${row.repairCount} (₱${row.repairAmount.toStringAsFixed(0)})')),
                Chip(label: Text('Comm: ₱${row.commissionAmount.toStringAsFixed(0)}')),
              ],
            ),
            if (row.log.isNotEmpty) ...[
              const Divider(height: 20),
              Text(
                'Jobs & Visits (${row.log.length})',
                style: tt.labelLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              for (final j in row.log)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${j.kindLabel}${j.unit.isNotEmpty ? " · ${j.unit}" : ""}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    [j.at, j.status.toUpperCase(), if (j.note.isNotEmpty) j.note].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: j.manual && !j.done
                      ? TextButton(
                          onPressed: () => onMarkDone(j),
                          child: const Text('Mark Tapos'),
                        )
                      : (isAdmin && j.manual && j.done && !j.approved
                          ? FilledButton.tonal(
                              onPressed: () => onApprove(j),
                              child: const Text('Approve'),
                            )
                          : Text(
                              '₱${j.fee.toStringAsFixed(0)}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            )),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
