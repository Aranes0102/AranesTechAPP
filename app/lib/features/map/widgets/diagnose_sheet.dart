import 'package:material_ui/material_ui.dart';
import '../../../core/api/isp_api.dart';
import '../../../core/models/map_models.dart';

class DiagnoseSheet extends StatefulWidget {
  const DiagnoseSheet({
    required this.title,
    required this.onRunDiagnose,
    this.onNavigate,
    super.key,
  });

  final String title;
  final Future<DiagnoseResult> Function() onRunDiagnose;
  final VoidCallback? onNavigate;

  @override
  State<DiagnoseSheet> createState() => _DiagnoseSheetState();
}

class _DiagnoseSheetState extends State<DiagnoseSheet> {
  bool _loading = true;
  String? _error;
  DiagnoseResult? _result;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.onRunDiagnose();
      if (!mounted) return;
      setState(() {
        _result = res;
        _loading = false;
      });
    } on IspApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Hindi ma-run ang diagnose. I-check ang internet connection.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final res = _result;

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
                Icon(Icons.troubleshoot, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Diagnose · ${widget.title}',
                    style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text(
                      'Sinusuri ang router, internet, vendo ping, at hosts...',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else if (_error != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: cs.onErrorContainer),
                ),
              )
            else if (res != null) ...[
              _VerdictBanner(result: res),
              const SizedBox(height: 12),
              _CheckRow(
                icon: res.router.online ? Icons.check_circle : Icons.cancel,
                color: !res.router.online
                    ? Colors.red.shade700
                    : ((res.router.cpuLoad ?? 0) >= 85 ||
                            (res.router.latencyMs ?? 0) >= 1500
                        ? Colors.orange.shade800
                        : Colors.green.shade700),
                title: 'Router Status',
                detail: res.router.online
                    ? [
                        if (res.router.cpuLoad != null) 'CPU ${res.router.cpuLoad}%',
                        if (res.router.freeMemPct != null)
                          'RAM ${res.router.freeMemPct}% free',
                        if (res.router.latencyMs != null)
                          '${res.router.latencyMs}ms',
                        if (res.router.uptime.isNotEmpty)
                          'up ${res.router.uptime}',
                      ].join(' · ')
                    : (res.router.error.isNotEmpty
                        ? res.router.error
                        : 'Offline / Unreachable'),
              ),
              _CheckRow(
                icon: !res.wan.checked
                    ? Icons.remove_circle_outline
                    : (res.wan.ok ? Icons.check_circle : Icons.cancel),
                color: !res.wan.checked
                    ? cs.outline
                    : (res.wan.ok
                        ? (res.wan.lossPct >= 34
                            ? Colors.orange.shade800
                            : Colors.green.shade700)
                        : Colors.red.shade700),
                title: 'Router Internet (8.8.8.8)',
                detail: !res.wan.checked
                    ? 'Hindi nasuri (offline ang router)'
                    : (res.wan.ok
                        ? '${res.wan.lossPct}% loss'
                            '${res.wan.avgMs != null ? ' · ${res.wan.avgMs}ms' : ''}'
                        : '100% loss — WALANG INTERNET'),
              ),
              if (res.vendoPing.checked)
                _CheckRow(
                  icon: res.vendoPing.ok ? Icons.check_circle : Icons.cancel,
                  color: res.vendoPing.ok
                      ? Colors.green.shade700
                      : Colors.red.shade700,
                  title: 'Vendo ICMP Ping',
                  detail: [
                    if (res.vendoIp.isNotEmpty) res.vendoIp,
                    '${res.vendoPing.lossPct}% loss',
                    if (res.vendoPing.avgMs != null)
                      '${res.vendoPing.avgMs}ms',
                  ].join(' · '),
                ),
              if (res.nodemcu.checked)
                _CheckRow(
                  icon: res.nodemcu.alive ? Icons.check_circle : Icons.cancel,
                  color: res.nodemcu.alive
                      ? Colors.green.shade700
                      : Colors.red.shade700,
                  title: 'NodeMCU Probe',
                  detail: res.nodemcu.alive
                      ? 'Alive${res.nodemcu.latencyMs != null ? ' · ${res.nodemcu.latencyMs}ms' : ''}'
                      : (res.nodemcu.error.isNotEmpty
                          ? res.nodemcu.error
                          : 'No response'),
                ),
              if (res.hosts.checked)
                _CheckRow(
                  icon: (res.hosts.hostCount > 0 || res.hosts.activeCount > 0)
                      ? Icons.check_circle
                      : Icons.cancel,
                  color: (res.hosts.hostCount > 0 || res.hosts.activeCount > 0)
                      ? Colors.green.shade700
                      : Colors.red.shade700,
                  title: 'Subnet Hosts / Antenna',
                  detail:
                      '${res.hosts.hostCount} hosts · ${res.hosts.activeCount} active'
                      '${res.hosts.subnetBlock.isNotEmpty ? ' (${res.hosts.subnetBlock})' : ''}',
                ),
              if (res.statusChanged) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.sync, size: 16, color: cs.primary),
                    const SizedBox(width: 6),
                    Text(
                      'Status updated sa mapa → ${res.newStatus.replaceAll('_', ' ').toUpperCase()}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
                    ),
                  ],
                ),
              ],
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _run,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Re-run Diagnose'),
                  ),
                ),
                if (widget.onNavigate != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onNavigate!();
                    },
                    icon: const Icon(Icons.navigation_rounded),
                    label: const Text('Navigate'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VerdictBanner extends StatelessWidget {
  const _VerdictBanner({required this.result});

  final DiagnoseResult result;

  @override
  Widget build(BuildContext context) {
    final Color color;
    final IconData icon;
    switch (result.severity) {
      case 'critical':
        color = Colors.red.shade700;
        icon = Icons.error_outline;
      case 'warn':
        color = Colors.orange.shade800;
        icon = Icons.warning_amber_rounded;
      default:
        color = Colors.green.shade700;
        icon = Icons.check_circle_outline;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'HATOL',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: color,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  result.verdict,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  detail,
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
