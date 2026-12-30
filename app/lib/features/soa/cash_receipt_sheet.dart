import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/soa_models.dart';
import 'soa_controller.dart';

Future<void> showCashReceiptSheet(
  BuildContext context,
  WidgetRef ref,
  SoaRecord record,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _CashReceiptSheetBody(record: record),
  );
}

class _CashReceiptSheetBody extends ConsumerStatefulWidget {
  const _CashReceiptSheetBody({required this.record});

  final SoaRecord record;

  @override
  ConsumerState<_CashReceiptSheetBody> createState() =>
      _CashReceiptSheetBodyState();
}

class _CashReceiptSheetBodyState extends ConsumerState<_CashReceiptSheetBody> {
  bool _busy = false;
  late SoaRecord _record;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
  }

  Future<void> _run(Future<void> Function() fn, {String? okMsg}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await fn();
      if (okMsg != null) {
        messenger.showSnackBar(SnackBar(content: Text(okMsg)));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendEmail() async {
    String email = _record.customerEmail.trim();
    if (email.isEmpty) {
      final ctrl = TextEditingController();
      final entered = await showDialog<String>(
        context: context,
        builder: (dlgCtx) => AlertDialog(
          title: const Text('Email SOA Receipt'),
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
              onPressed: () => Navigator.pop(dlgCtx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dlgCtx, ctrl.text.trim()),
              child: const Text('Send'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (entered == null || entered.isEmpty) return;
      email = entered;
    }

    await _run(() async {
      final updated = await ref
          .read(soaHistoryControllerProvider.notifier)
          .resendEmail(_record.id, email: email);
      if (mounted) setState(() => _record = updated);
    }, okMsg: 'Naipadala ang ${_record.soaNo} sa $email!');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ctrl = ref.read(soaHistoryControllerProvider.notifier);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green.shade700, size: 32),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Payment Recorded!',
                        style: tt.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        _record.soaNo,
                        style: tt.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _record.customerName,
                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'PHP ${_record.amount.toStringAsFixed(2)} · ${_record.method.toUpperCase()}',
                    style: tt.titleMedium?.copyWith(
                      color: cs.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (_record.nextDue.isNotEmpty)
                    Text(
                      'Next Due: ${_record.nextDue}',
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  if (_record.emailStatus == 'sent')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Email sent to ${_record.customerEmail}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.green.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run(
                        () => ctrl.printBluetooth(_record),
                        okMsg: 'Na-print ang ${_record.soaNo}!',
                      ),
              icon: const Icon(Icons.print),
              label: const Text('Print 58mm (Bluetooth)'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      _busy ? null : () => _run(() => ctrl.shareThermalPng(_record)),
                  icon: const Icon(Icons.share, size: 18),
                  label: const Text('Fun Print / Share 58mm'),
                ),
                OutlinedButton.icon(
                  onPressed:
                      _busy ? null : () => _run(() => ctrl.sharePdf(_record)),
                  icon: const Icon(Icons.picture_as_pdf, size: 18),
                  label: const Text('A4 PDF'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _sendEmail,
                  icon: const Icon(Icons.email_outlined, size: 18),
                  label: const Text('Email SOA'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}
