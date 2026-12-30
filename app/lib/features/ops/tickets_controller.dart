import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/ops_models.dart';

class TicketsState {
  const TicketsState({
    this.tickets = const [],
    this.loading = false,
    this.error,
    this.statusFilter = 'all',
  });

  final List<SupportTicket> tickets;
  final bool loading;
  final String? error;
  final String statusFilter;

  int get openCount => tickets.where((t) => t.status == 'open').length;

  List<SupportTicket> filtered({String query = ''}) {
    final q = query.trim().toLowerCase();
    return tickets.where((t) {
      if (statusFilter != 'all' && t.status != statusFilter) return false;
      if (q.isEmpty) return true;
      return t.subject.toLowerCase().contains(q) ||
          t.customerName.toLowerCase().contains(q) ||
          t.customerUsername.toLowerCase().contains(q);
    }).toList();
  }

  TicketsState copyWith({
    List<SupportTicket>? tickets,
    bool? loading,
    String? error,
    bool clearError = false,
    String? statusFilter,
  }) =>
      TicketsState(
        tickets: tickets ?? this.tickets,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        statusFilter: statusFilter ?? this.statusFilter,
      );
}

class TicketsController extends Notifier<TicketsState> {
  @override
  TicketsState build() => const TicketsState();

  IspApi get _api => ref.read(ispApiProvider);

  Future<void> loadTickets() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final list = await _api.getTickets();
      state = state.copyWith(tickets: list, loading: false, clearError: true);
    } on IspApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: 'Hindi ma-load ang support tickets.',
      );
    }
  }

  void setFilter(String filter) {
    state = state.copyWith(statusFilter: filter);
  }

  Future<void> reply(String ticketId, String message) async {
    await _api.replyTicket(id: ticketId, message: message);
    await loadTickets();
  }

  Future<void> setStatus(String ticketId, String status) async {
    await _api.updateTicketStatus(id: ticketId, status: status);
    await loadTickets();
  }

  Future<void> deleteTicket(String ticketId) async {
    await _api.deleteTicket(ticketId);
    await loadTickets();
  }
}

final ticketsControllerProvider =
    NotifierProvider<TicketsController, TicketsState>(TicketsController.new);
