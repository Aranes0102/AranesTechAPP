import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/ops_models.dart';
import 'tickets_controller.dart';

class TicketsScreen extends ConsumerStatefulWidget {
  const TicketsScreen({super.key});

  @override
  ConsumerState<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends ConsumerState<TicketsScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(ticketsControllerProvider.notifier).loadTickets();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(ticketsControllerProvider);
    final ctrl = ref.read(ticketsControllerProvider.notifier);
    final items = st.filtered(query: _searchCtrl.text);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Support Tickets'),
        actions: [
          IconButton(
            tooltip: 'Refresh tickets',
            onPressed: st.loading ? null : ctrl.loadTickets,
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
                    hintText: 'Hanapin ang subject o customer...',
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
                      for (final entry in <(String, String)>[
                        ('all', 'All (${st.tickets.length})'),
                        ('open', 'Open (${st.openCount})'),
                        ('answered', 'Answered'),
                        ('closed', 'Closed'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(entry.$2),
                            selected: st.statusFilter == entry.$1,
                            onSelected: (_) => ctrl.setFilter(entry.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: st.loading && st.tickets.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : (items.isEmpty
                    ? Center(
                        child: Text(
                          st.error ?? 'Walang support ticket sa filter na ito.',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: ctrl.loadTickets,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          itemCount: items.length,
                          itemBuilder: (_, idx) {
                            final t = items[idx];
                            final badgeColor = switch (t.status) {
                              'open' => Colors.red.shade700,
                              'answered' => Colors.blue.shade700,
                              _ => Colors.grey.shade600,
                            };
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text(
                                  t.subject,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  '${t.customerName.isNotEmpty ? t.customerName : t.customerUsername} · ${t.messages.length} msg',
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    t.status.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: badgeColor,
                                    ),
                                  ),
                                ),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => TicketThreadScreen(ticketId: t.id),
                                  ),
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

class TicketThreadScreen extends ConsumerStatefulWidget {
  const TicketThreadScreen({required this.ticketId, super.key});

  final String ticketId;

  @override
  ConsumerState<TicketThreadScreen> createState() => _TicketThreadScreenState();
}

class _TicketThreadScreenState extends ConsumerState<TicketThreadScreen> {
  final _msgCtrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendReply(SupportTicket ticket) async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(ticketsControllerProvider.notifier).reply(ticket.id, text);
      _msgCtrl.clear();
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Hindi maipadala ang reply.')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirmToggleStatus(SupportTicket ticket) async {
    final nextStatus = ticket.isClosed ? 'open' : 'closed';
    final label = ticket.isClosed ? 'Reopen Ticket' : 'Close Ticket';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text('$label?'),
        content: Text(
          ticket.isClosed
              ? 'Buksan ulit ang ticket "${ticket.subject}"?'
              : 'Isara ang ticket "${ticket.subject}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(ticketsControllerProvider.notifier)
          .setStatus(ticket.id, nextStatus);
      messenger.showSnackBar(
        SnackBar(content: Text('Ticket status: $nextStatus')),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _confirmDeleteTicket(SupportTicket ticket) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Delete Ticket?'),
        content: Text(
          'Sigurado ka bang burahin ang ticket "${ticket.subject}"? Hindi na ito maibabalik.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dlgCtx).colorScheme.error,
              foregroundColor: Theme.of(dlgCtx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dlgCtx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(ticketsControllerProvider.notifier).deleteTicket(ticket.id);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Ticket deleted.')),
      );
      Navigator.of(context).pop();
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Hindi ma-delete ang ticket.')),
      );
    }
  }

  String _formatTimestamp(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    final dt = DateTime.tryParse(s);
    if (dt == null) return s;
    final local = dt.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final m = local.minute.toString().padLeft(2, '0');
    final ampm = local.hour >= 12 ? 'PM' : 'AM';
    return '${months[local.month - 1]} ${local.day}, $h:$m $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(ticketsControllerProvider);
    final ticket = st.tickets.where((t) => t.id == widget.ticketId).firstOrNull;
    final cs = Theme.of(context).colorScheme;

    if (ticket == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ticket')),
        body: const Center(child: Text('Hindi mahanap ang ticket.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(ticket.subject, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(
            onPressed: () => _confirmToggleStatus(ticket),
            child: Text(ticket.isClosed ? 'Reopen' : 'Close'),
          ),
          IconButton(
            tooltip: 'Delete ticket',
            onPressed: () => _confirmDeleteTicket(ticket),
            icon: Icon(Icons.delete_outline, color: cs.error),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: ticket.messages.length,
              itemBuilder: (_, idx) {
                final m = ticket.messages[idx];
                final right = m.isStaffSide;
                return Align(
                  alignment: right ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(maxWidth: 300),
                    decoration: BoxDecoration(
                      color: right
                          ? cs.primaryContainer
                          : cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.by.isNotEmpty ? m.by : m.from,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: right
                                ? cs.onPrimaryContainer
                                : cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          m.text,
                          style: TextStyle(
                            color: right
                                ? cs.onPrimaryContainer
                                : cs.onSurface,
                          ),
                        ),
                        if (m.at.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            _formatTimestamp(m.at),
                            style: TextStyle(
                              fontSize: 10,
                              color: (right
                                      ? cs.onPrimaryContainer
                                      : cs.onSurfaceVariant)
                                  .withValues(alpha: 0.72),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText: 'Mag-reply sa customer...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _sending ? null : () => _sendReply(ticket),
                    child: _sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
