import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/map_models.dart';
import '../../core/models/ops_models.dart';
import '../auth/auth_controller.dart';
import 'staff_pay_controller.dart';

class StaffPayScreen extends ConsumerStatefulWidget {
  const StaffPayScreen({super.key});

  @override
  ConsumerState<StaffPayScreen> createState() => _StaffPayScreenState();
}

class _StaffPayScreenState extends ConsumerState<StaffPayScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(staffPayControllerProvider.notifier).load();
    });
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
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    final staffOptions = (snap?.rows ?? const <StaffPayRow>[])
        .map((r) => r.username)
        .toList();
    String selectedStaff = user.isAdmin
        ? (staffOptions.isNotEmpty ? staffOptions.first : user.username)
        : user.username;
    String kind = 'install';
    final unitCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final dateYmd = todayManilaYmd();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Add Field Job'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (user.isAdmin && staffOptions.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    initialValue: selectedStaff,
                    decoration: const InputDecoration(
                      labelText: 'Staff',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: staffOptions
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlg(() => selectedStaff = v);
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: const InputDecoration(
                    labelText: 'Type',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'install', child: Text('Install')),
                    DropdownMenuItem(value: 'repair', child: Text('Repair')),
                    DropdownMenuItem(value: 'backjob', child: Text('Backjob')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlg(() => kind = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: unitCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Unit / Customer',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (unitCtrl.text.trim().isEmpty) return;
                Navigator.pop(dlgCtx, true);
              },
              child: const Text('Save Job'),
            ),
          ],
        ),
      ),
    );
    final unit = unitCtrl.text.trim();
    final note = noteCtrl.text.trim();
    unitCtrl.dispose();
    noteCtrl.dispose();

    if (saved != true || unit.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(staffPayControllerProvider.notifier).createJob(
            staff: selectedStaff,
            kind: kind,
            unit: unit,
            note: note,
            at: dateYmd,
          );
      messenger.showSnackBar(const SnackBar(content: Text('Job added to Schedule!')));
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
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
            onPressed: st.loading ? null : () => ctrl.load(week: snap?.week),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddJobDialog(snap),
        icon: const Icon(Icons.add),
        label: const Text('Add Job'),
      ),
      body: Column(
        children: [
          if (snap != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
            child: st.loading && snap == null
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
                      )),
          ),
        ],
      ),
    );
  }
}

class _StaffPayCard extends StatelessWidget {
  const _StaffPayCard({
    required this.row,
    required this.isAdmin,
    required this.onMarkDone,
    required this.onApprove,
  });

  final StaffPayRow row;
  final bool isAdmin;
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
