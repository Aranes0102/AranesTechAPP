import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/offline/offline_queue.dart';
import '../../core/update/app_update_service.dart';
import '../auth/auth_controller.dart';
import '../customers/customers_screen.dart';
import '../map/map_controller.dart';
import '../ops/assign_job_sheet.dart';
import '../ops/offline_queue_screen.dart';
import '../ops/payments_controller.dart';
import '../ops/payments_screen.dart';
import '../ops/qr_payments_screen.dart';
import '../ops/sales_screen.dart';
import '../ops/staff_pay_screen.dart';
import '../ops/tickets_controller.dart';
import '../ops/tickets_screen.dart';
import '../routers/routers_controller.dart';
import '../shell/theme_controller.dart';
import '../soa/soa_history_screen.dart';
import '../soa/soa_settings_screen.dart';
import '../vouchers/voucher_generator_screen.dart';
import 'widgets/push_notifications_card.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(appUpdateProvider.notifier).loadInstalledVersion();
      }
    });
  }

  Future<void> _checkForUpdates() async {
    final result =
        await ref.read(appUpdateProvider.notifier).check(forcePrompt: true);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (result.error != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(result.error!)),
      );
    } else if (result.hasUpdate && result.remote != null) {
      final r = result.remote!;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Update available: v${r.latestVersion} (build ${r.latestBuild})',
          ),
        ),
      );
    } else {
      messenger.showSnackBar(
        const SnackBar(content: Text('You are on the latest version')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final themeMode = ref.watch(themeModeProvider);
    final updateState = ref.watch(appUpdateProvider);
    final isDark = themeMode == ThemeMode.dark;
    final cs = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final overdueTasks = ref
        .watch(mapControllerProvider)
        .allTargets
        .where((t) => t.overdue)
        .length;
    final openTickets = ref.watch(ticketsControllerProvider).openCount;
    final pendingPayments = ref.watch(paymentsControllerProvider).pendingCount;
    final pendingOffline = ref.watch(offlineQueueControllerProvider).pendingCount;
    final offlineRouters = ref
        .watch(routersControllerProvider)
        .reachability
        .values
        .where((ok) => !ok)
        .length;

    if (user == null) {
      return const Scaffold(body: Center(child: Text('Not signed in')));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: cs.primaryContainer,
                    child: Text(
                      user.displayName[0].toUpperCase(),
                      style: textTheme.titleLarge?.copyWith(
                        color: cs.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.displayName,
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '@${user.username}',
                          style: textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _RoleChip(
                              label: user.role.toUpperCase(),
                              color: cs.primary,
                            ),
                            if (user.staffRole.isNotEmpty)
                              _RoleChip(
                                label: user.staffRole,
                                color: cs.tertiary,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Permissions & Access',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _AccessRow(
                    icon: Icons.map_outlined,
                    label: 'Map & Schedule Navigation',
                    allowed: user.canViewMap,
                  ),
                  _AccessRow(
                    icon: Icons.add_location_alt_outlined,
                    label: 'Pin / Update GPS',
                    allowed: user.canPinGps,
                  ),
                  _AccessRow(
                    icon: Icons.monetization_on_outlined,
                    label: 'Log Vendo Harvest',
                    allowed: user.canLogHarvest,
                  ),
                  _AccessRow(
                    icon: Icons.visibility_outlined,
                    label: 'View All Live Staff GPS',
                    allowed: user.isAdmin,
                  ),
                  if (user.isStaff && user.privileges.isNotEmpty) ...[
                    const Divider(height: 20),
                    Text(
                      'Assigned Tabs',
                      style: textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: user.privileges
                          .map((p) => Chip(
                                label: Text(p),
                                visualDensity: VisualDensity.compact,
                              ))
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Operations & Live Alerts',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _AlertPill(
                        label: 'Overdue: $overdueTasks',
                        color: overdueTasks > 0
                            ? Colors.red.shade700
                            : Colors.grey.shade600,
                      ),
                      if (user.canViewTickets)
                        _AlertPill(
                          label: 'Open Tickets: $openTickets',
                          color: openTickets > 0
                              ? Colors.orange.shade800
                              : Colors.grey.shade600,
                        ),
                      if (user.canViewPayments)
                        _AlertPill(
                          label: 'Pending Pay: $pendingPayments',
                          color: pendingPayments > 0
                              ? Colors.deepOrange.shade700
                              : Colors.grey.shade600,
                        ),
                      if (user.canViewRouters)
                        _AlertPill(
                          label: 'Offline Routers: $offlineRouters',
                          color: offlineRouters > 0
                              ? Colors.red.shade700
                              : Colors.green.shade700,
                        ),
                      if (pendingOffline > 0)
                        _AlertPill(
                          label: 'Pending Sync: $pendingOffline',
                          color: Colors.orange.shade800,
                        ),
                    ],
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.cloud_upload_outlined),
                    title: const Text('Offline Sync Queue'),
                    subtitle: Text(
                      pendingOffline > 0
                          ? '$pendingOffline pending record(s) waiting for signal'
                          : 'All field records synced',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const OfflineQueueScreen(),
                      ),
                    ),
                  ),
                  if (user.canViewTickets) ...[
                    const Divider(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.support_agent),
                      title: const Text('Support Tickets'),
                      subtitle: const Text('View, reply & close customer tickets'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const TicketsScreen(),
                        ),
                      ),
                    ),
                  ],
                  if (user.canViewPayments || user.isAdmin)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.manage_accounts_outlined),
                      title: const Text('Customers (Add / Edit & Email)'),
                      subtitle: const Text('Add/edit PPPoE, IPoE, Vendo & SOA email'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CustomersScreen(),
                        ),
                      ),
                    ),
                  if (user.canViewPayments) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.fact_check_outlined),
                      title: const Text('Customer Payments'),
                      subtitle: const Text('Review & approve GCash/Maya proofs'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const PaymentsScreen(),
                        ),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.receipt_long_outlined),
                      title: const Text('SOA History & Receipts'),
                      subtitle: const Text('Print 58mm, Fun Print, PDF & Resend SOA'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SoaHistoryScreen(),
                        ),
                      ),
                    ),
                  ],
                  if (user.isSuperAdmin)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.qr_code_scanner),
                      title: const Text('VPN / QR Approvals (Super-Admin)'),
                      subtitle: const Text('Approve/reject VPN top-ups & QR receipts'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const QrPaymentsScreen(),
                        ),
                      ),
                    ),
                  if (user.isAdmin)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.assignment_ind_outlined),
                      title: const Text('Assign Job / Dispatch Staff'),
                      subtitle: const Text('Create install/repair job & notify staff'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final ok = await showAssignJobSheet(context, ref);
                        if (ok == true && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Job dispatched to staff schedule!'),
                            ),
                          );
                        }
                      },
                    ),
                  if (user.isAdmin)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.print_outlined),
                      title: const Text('SOA Format & Printer Settings'),
                      subtitle: const Text('Customize IPoE/PPPoE/VPN & Bluetooth P210'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SoaSettingsScreen(),
                        ),
                      ),
                    ),
                  if (user.canViewSales)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.bar_chart_rounded),
                      title: const Text('Sales & Collection Reports'),
                      subtitle: const Text('Coin board, variance, cash on hand & reports'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SalesScreen(),
                        ),
                      ),
                    ),
                  if (user.canViewRouters || user.isAdmin)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.confirmation_number_outlined),
                      title: const Text('Hotspot Vouchers & 58mm Print'),
                      subtitle: const Text('Generate WiFi vouchers & print on P210'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const VoucherGeneratorScreen(),
                        ),
                      ),
                    ),
                  if (user.canViewStaffPay)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.payments_outlined),
                      title: const Text('Staff Pay (Sahod Ko)'),
                      subtitle: const Text('Weekly earnings, jobs & Mark Tapos'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const StaffPayScreen(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const PushNotificationsCard(),
          const SizedBox(height: 12),
          Card(
            child: SwitchListTile(
              title: const Text('Dark Mode'),
              subtitle: Text(isDark ? 'Dark theme enabled' : 'Light theme enabled'),
              secondary: Icon(isDark ? Icons.dark_mode : Icons.light_mode),
              value: isDark,
              onChanged: (v) => ref.read(themeModeProvider.notifier).toggle(v),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        updateState.hasUpdate
                            ? Icons.system_update_alt_outlined
                            : Icons.cloud_done_outlined,
                        color: updateState.hasUpdate
                            ? cs.primary
                            : cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'App Version & Updates',
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Version ${updateState.installed.displayLabel}',
                              style: textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              'https://aranestech.com',
                              style: textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (updateState.hasUpdate && updateState.remote != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Update available: v${updateState.remote!.latestVersion} (build ${updateState.remote!.latestBuild})',
                      style: textTheme.bodySmall?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed:
                            updateState.checking ? null : _checkForUpdates,
                        icon: updateState.checking
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.refresh, size: 18),
                        label: const Text('Check for updates'),
                      ),
                      if (updateState.hasUpdate)
                        FilledButton.icon(
                          onPressed: () => ref
                              .read(appUpdateProvider.notifier)
                              .openDownload(),
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('Download APK'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Permanent sign-in active — mananatiling naka-login hanggang mag-Sign out dito.',
                  style: textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            icon: Icon(Icons.logout, color: cs.error),
            label: Text('Sign out', style: TextStyle(color: cs.error)),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: cs.error),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertPill extends StatelessWidget {
  const _AlertPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _AccessRow extends StatelessWidget {
  const _AccessRow({
    required this.icon,
    required this.label,
    required this.allowed,
  });

  final IconData icon;
  final String label;
  final bool allowed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
          Icon(
            allowed ? Icons.check_circle : Icons.block,
            size: 18,
            color: allowed ? Colors.green.shade700 : cs.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
