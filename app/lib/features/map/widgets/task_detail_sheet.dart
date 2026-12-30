import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/models/isp_user.dart';
import '../../../core/models/map_models.dart';
import '../../../core/platform/external_nav.dart';
import '../map_state.dart';

class TaskDetailSheet extends StatelessWidget {
  const TaskDetailSheet({
    required this.target,
    required this.user,
    required this.isOffline,
    required this.onNavigate,
    required this.onPinCurrentGps,
    required this.onPickOnMap,
    this.netmapPin,
    this.netmapParent,
    this.netmapChildren = const [],
    this.faultOrigin,
    this.isFaultOrigin = false,
    this.todaySales,
    this.onDiagnose,
    this.highlightDiagnose = false,
    this.onLogHarvest,
    this.onMarkJobDone,
    this.onRecordPayment,
    this.allowOfflineQueue = false,
    super.key,
  });

  final MapTarget target;
  final IspUser user;
  final bool isOffline;
  final NetMapPin? netmapPin;
  final NetMapPin? netmapParent;
  final List<NetMapPin> netmapChildren;
  final NetMapPin? faultOrigin;
  final bool isFaultOrigin;
  final double? todaySales;
  final VoidCallback? onDiagnose;
  final bool highlightDiagnose;
  final VoidCallback onNavigate;
  final VoidCallback onPinCurrentGps;
  final VoidCallback onPickOnMap;
  final VoidCallback? onLogHarvest;
  final VoidCallback? onMarkJobDone;
  final VoidCallback? onRecordPayment;
  final bool allowOfflineQueue;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final vendo = target.vendo;
    final task = target.task;
    final canHarvest = user.canLogHarvest && vendo != null && vendo.isPercentage;
    final canPayCash = user.canRecordPayment &&
        onRecordPayment != null &&
        (target.kind == MapTargetKind.billing ||
            (vendo != null && !vendo.isPercentage));

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _KindBadge(
                  label: target.kindLabel,
                  overdue: target.overdue,
                  doneToday: vendo?.pinStatus() == VendoPinStatus.doneToday,
                ),
                const SizedBox(width: 8),
                if (!target.hasCoord)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'NO GPS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              target.title,
              style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            if (target.subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                target.subtitle,
                style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
            if (highlightDiagnose && onDiagnose != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: (netmapPin?.warning == true && !isFaultOrigin)
                      ? Colors.orange.shade800
                      : Colors.red.shade700,
                  foregroundColor: Colors.white,
                ),
                onPressed: isOffline
                    ? null
                    : () {
                        Navigator.pop(context);
                        onDiagnose!.call();
                      },
                icon: const Icon(Icons.troubleshoot),
                label: Text(isOffline ? 'Diagnose (Offline)' : 'Diagnose Now'),
              ),
            ],
            const Divider(height: 20),
            if (vendo != null) ...[
              if (todaySales != null)
                _InfoRow(
                  label: 'Today Sales',
                  value: '₱${todaySales!.toStringAsFixed(0)}',
                ),
              if (vendo.lockCode.isNotEmpty)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Lock Code'),
                  subtitle: Text(
                    vendo.lockCode,
                    style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  trailing: IconButton(
                    tooltip: 'Copy lock code',
                    icon: const Icon(Icons.copy),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: vendo.lockCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Lock code copied!'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                ),
              _InfoRow(
                label: 'Mode',
                value: vendo.isPercentage
                    ? 'Percentage (${vendo.percentage.isEmpty ? "-" : "${vendo.percentage}%"})'
                    : 'Fixed Monthly',
              ),
              if (vendo.hasInternet)
                _InfoRow(
                  label: 'Internet Fee',
                  value: vendo.internetAmount.isNotEmpty
                      ? '₱${vendo.internetAmount}'
                      : 'Yes',
                ),
              if (vendo.nextHarvest.isNotEmpty)
                _InfoRow(label: 'Next Harvest', value: vendo.nextHarvest),
              if (vendo.lastHarvestAt.isNotEmpty)
                _InfoRow(
                  label: 'Last Harvest',
                  value: vendo.lastHarvestAt.split('T').first,
                ),
              if (vendo.harvests.isNotEmpty) ...[
                const SizedBox(height: 8),
                _HarvestVarianceCard(harvests: vendo.harvests),
              ],
              if (!vendo.isPercentage)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.secondaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Fixed monthly ang vendo na ito — sa billing payment ito itinatala, hindi sa harvest.',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
            ] else if (task != null) ...[
              _InfoRow(label: 'Date', value: task.date),
              _InfoRow(label: 'Assigned / Customer', value: task.fullName),
              if (task.amount.isNotEmpty)
                _InfoRow(label: 'Amount', value: '₱${task.amount}'),
              if (task.detail.isNotEmpty)
                _InfoRow(label: 'Details', value: task.detail),
            ],
            if (target.hasCoord)
              _InfoRow(
                label: 'GPS',
                value: target.coord!.toMapCoordString(),
              ),
            if (netmapPin != null ||
                netmapParent != null ||
                netmapChildren.isNotEmpty) ...[
              const Divider(height: 18),
              Text(
                'NetMap Connection',
                style: tt.labelLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              if (isFaultOrigin)
                _ConnectionAlert(
                  color: Colors.red.shade700,
                  icon: Icons.error_outline,
                  text: netmapPin != null && netmapPin!.offlineMinutes > 0
                      ? 'Pinagmulan ng putol — offline ${netmapPin!.offlineMinutes}m'
                      : 'Pinagmulan ng putol (Offline)',
                )
              else if (faultOrigin != null)
                _ConnectionAlert(
                  color: Colors.red.shade700,
                  icon: Icons.link_off,
                  text:
                      'Offline — apektado sa ilalim ng ${faultOrigin!.name}',
                )
              else if (netmapPin?.warning == true)
                _ConnectionAlert(
                  color: Colors.orange.shade800,
                  icon: Icons.warning_amber_rounded,
                  text:
                      'Hindi ma-ping (${netmapPin!.offlineMinutes}m)',
                ),
              if (netmapParent != null)
                _InfoRow(
                  label: 'Nakakabit sa',
                  value:
                      '${netmapParent!.name}${netmapParent!.offline ? ' (OFFLINE)' : ''}',
                ),
              if (netmapChildren.isNotEmpty)
                _InfoRow(
                  label: 'Mga nakakabit',
                  value:
                      '${netmapChildren.length} (${netmapChildren.map((c) => c.name).take(3).join(', ')}'
                      '${netmapChildren.length > 3 ? '...' : ''})',
                ),
            ],
            const SizedBox(height: 16),
            if (target.hasCoord)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onNavigate();
                      },
                      icon: const Icon(Icons.navigation_rounded),
                      label: const Text('Navigate'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => openGoogleMapsNavigation(
                      lat: target.coord!.lat,
                      lng: target.coord!.lng,
                      label: target.title,
                    ),
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Google Maps'),
                  ),
                ],
              ),
            if (canHarvest) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: (isOffline && !allowOfflineQueue)
                    ? null
                    : () {
                        Navigator.pop(context);
                        onLogHarvest?.call();
                      },
                icon: const Icon(Icons.monetization_on_outlined),
                label: Text(
                  isOffline
                      ? (allowOfflineQueue
                          ? 'Log Harvest (Queue Offline)'
                          : 'Log Harvest (Offline)')
                      : 'Log Harvest',
                ),
              ),
            ],
            if (canPayCash) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: (isOffline && !allowOfflineQueue)
                    ? null
                    : () {
                        Navigator.pop(context);
                        onRecordPayment?.call();
                      },
                icon: const Icon(Icons.payments_outlined),
                label: Text(
                  isOffline
                      ? (allowOfflineQueue
                          ? 'Record Payment (Queue Offline)'
                          : 'Record Payment (Offline)')
                      : 'Record Payment (Cash)',
                ),
              ),
            ],
            if (target.isJob && onMarkJobDone != null) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: isOffline
                    ? null
                    : () {
                        Navigator.pop(context);
                        onMarkJobDone?.call();
                      },
                icon: const Icon(Icons.task_alt),
                label: Text(
                  isOffline ? 'Mark as Tapos (Offline)' : 'Mark as Tapos',
                ),
              ),
            ],
            if (!highlightDiagnose && onDiagnose != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: isOffline
                    ? null
                    : () {
                        Navigator.pop(context);
                        onDiagnose!.call();
                      },
                icon: const Icon(Icons.troubleshoot, size: 18),
                label: Text(isOffline ? 'Diagnose (Offline)' : 'Diagnose'),
              ),
            ],
            if (user.canPinGps) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: (isOffline && !allowOfflineQueue)
                          ? null
                          : () {
                              Navigator.pop(context);
                              onPinCurrentGps();
                            },
                      icon: const Icon(Icons.my_location, size: 18),
                      label: const Text('Use My GPS'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: (isOffline && !allowOfflineQueue)
                          ? null
                          : () {
                              Navigator.pop(context);
                              onPickOnMap();
                            },
                      icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                      label: const Text('Pick on Map'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KindBadge extends StatelessWidget {
  const _KindBadge({
    required this.label,
    required this.overdue,
    required this.doneToday,
  });

  final String label;
  final bool overdue;
  final bool doneToday;

  @override
  Widget build(BuildContext context) {
    final bg = doneToday
        ? Colors.green.shade700
        : (overdue ? Colors.red.shade700 : Colors.blue.shade700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        doneToday ? 'HARVESTED TODAY' : (overdue ? '$label · DUE' : label.toUpperCase()),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _HarvestVarianceCard extends StatelessWidget {
  const _HarvestVarianceCard({required this.harvests});

  final List<HarvestRecord> harvests;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final recent = harvests.reversed.take(5).toList();
    final latest = recent.first;
    final diff = latest.effectiveDiff;
    final diffColor = latest.isShort
        ? Colors.red.shade700
        : (latest.isOver ? Colors.green.shade700 : cs.onSurfaceVariant);
    final diffLabel = !latest.hasSystemCoins
        ? 'No system reading'
        : (latest.isShort
            ? '-₱${diff.abs().toStringAsFixed(0)} (Short)'
            : (latest.isOver
                ? '+₱${diff.toStringAsFixed(0)} (Over)'
                : '₱0 (Exact)'));

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: latest.isShort
              ? Colors.red.shade300
              : cs.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sales Variance (${latest.at}${latest.by.isNotEmpty ? ' · ${latest.by}' : ''})',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  latest.hasSystemCoins
                      ? 'System: ₱${latest.systemCoins!.toStringAsFixed(0)}'
                      : 'System: —',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: Text(
                  'Actual: ₱${latest.gross.toStringAsFixed(0)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Variance: $diffLabel',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: diffColor,
            ),
          ),
          if (recent.length > 1) ...[
            const Divider(height: 14),
            for (final h in recent.skip(1))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${h.at}${h.by.isNotEmpty ? ' · ${h.by}' : ''}',
                        style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                      ),
                    ),
                    Text(
                      h.hasSystemCoins
                          ? '₱${h.systemCoins!.toStringAsFixed(0)} → ₱${h.gross.toStringAsFixed(0)}'
                          : '₱${h.gross.toStringAsFixed(0)}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      !h.hasSystemCoins
                          ? '—'
                          : (h.effectiveDiff < 0
                              ? '-₱${h.effectiveDiff.abs().toStringAsFixed(0)}'
                              : (h.effectiveDiff > 0
                                  ? '+₱${h.effectiveDiff.toStringAsFixed(0)}'
                                  : '0')),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: h.isShort
                            ? Colors.red.shade700
                            : (h.isOver
                                ? Colors.green.shade700
                                : cs.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ConnectionAlert extends StatelessWidget {
  const _ConnectionAlert({
    required this.color,
    required this.icon,
    required this.text,
  });

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
