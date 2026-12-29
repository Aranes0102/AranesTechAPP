import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/notifications/push_service.dart';

class PushNotificationsCard extends ConsumerWidget {
  const PushNotificationsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ps = ref.watch(pushControllerProvider);
    final ctrl = ref.read(pushControllerProvider.notifier);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isOn = ps.prefs.enabled && (ps.isDeviceActive || ps.deviceCount > 0);

    Future<void> showMsg(String msg) async {
      if (!context.mounted) return;
      final m = ScaffoldMessenger.of(context);
      m.hideCurrentSnackBar();
      m.showSnackBar(SnackBar(content: Text(msg)));
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isOn
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_off_outlined,
                  color: isOn ? cs.primary : cs.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Push Notifications',
                        style: tt.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        isOn
                            ? 'Active · 7 AM Schedule & real-time alerts'
                            : 'I-ON para sa schedule, trabaho, bayad, at ticket',
                        style: tt.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: isOn,
                  onChanged: ps.busy
                      ? null
                      : (v) async {
                          final msg = v
                              ? await ctrl.enablePush()
                              : await ctrl.disablePush();
                          await showMsg(msg);
                        },
                ),
              ],
            ),
            if (ps.isIosNeedsHomeScreen) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Sa iPhone Safari, i-tap ang Share → Add to Home Screen muna bago i-ON ang Push Notifications.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.amber.shade900,
                  ),
                ),
              ),
            ],
            if (isOn) ...[
              const Divider(height: 18),
              _PrefTile(
                label: '7:00 AM Daily Schedule',
                value: ps.prefs.dailySchedule,
                enabled: !ps.busy,
                onChanged: (v) =>
                    ctrl.updatePrefs(ps.prefs.copyWith(dailySchedule: v)),
              ),
              _PrefTile(
                label: 'Bagong Trabaho',
                value: ps.prefs.jobs,
                enabled: !ps.busy,
                onChanged: (v) => ctrl.updatePrefs(ps.prefs.copyWith(jobs: v)),
              ),
              _PrefTile(
                label: 'Customer Payments (GCash/Maya)',
                value: ps.prefs.payments,
                enabled: !ps.busy,
                onChanged: (v) =>
                    ctrl.updatePrefs(ps.prefs.copyWith(payments: v)),
              ),
              _PrefTile(
                label: 'Support Tickets / Replies',
                value: ps.prefs.tickets,
                enabled: !ps.busy,
                onChanged: (v) =>
                    ctrl.updatePrefs(ps.prefs.copyWith(tickets: v)),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: ps.busy
                    ? null
                    : () async {
                        final msg = await ctrl.sendTest();
                        await showMsg(msg);
                      },
                icon: ps.busy
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.notifications_none, size: 18),
                label: const Text('Send Test Notification'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PrefTile extends StatelessWidget {
  const _PrefTile({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(label, style: const TextStyle(fontSize: 13)),
      value: value,
      onChanged: enabled ? (v) => onChanged(v ?? false) : null,
    );
  }
}
