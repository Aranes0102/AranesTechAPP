import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/ops_models.dart';

class PaymentsState {
  const PaymentsState({
    this.items = const [],
    this.loading = false,
    this.error,
    this.statusFilter = 'pending',
  });

  final List<CustomerPaymentRequest> items;
  final bool loading;
  final String? error;
  final String statusFilter;

  int get pendingCount => items.where((p) => p.isPending).length;

  List<CustomerPaymentRequest> filtered({String query = ''}) {
    final q = query.trim().toLowerCase();
    return items.where((p) {
      if (statusFilter != 'all' && p.status != statusFilter) return false;
      if (q.isEmpty) return true;
      return p.customerName.toLowerCase().contains(q) ||
          p.customerUsername.toLowerCase().contains(q) ||
          p.last4.toLowerCase().contains(q) ||
          p.method.toLowerCase().contains(q);
    }).toList();
  }

  PaymentsState copyWith({
    List<CustomerPaymentRequest>? items,
    bool? loading,
    String? error,
    bool clearError = false,
    String? statusFilter,
  }) =>
      PaymentsState(
        items: items ?? this.items,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        statusFilter: statusFilter ?? this.statusFilter,
      );
}

class PaymentsController extends Notifier<PaymentsState> {
  @override
  PaymentsState build() => const PaymentsState();

  IspApi get _api => ref.read(ispApiProvider);

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final list = await _api.getCustomerPayments();
      state = state.copyWith(items: list, loading: false, clearError: true);
    } on IspApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: 'Hindi ma-load ang customer payments.',
      );
    }
  }

  void setFilter(String filter) {
    state = state.copyWith(statusFilter: filter);
  }

  Future<void> approve(String paymentId) async {
    await _api.approveCustomerPayment(paymentId);
    await load();
  }

  Future<void> reject(String paymentId, {String note = ''}) async {
    await _api.rejectCustomerPayment(paymentId: paymentId, note: note);
    await load();
  }

  Future<Uint8List> fetchScreenshot(String paymentId) =>
      _api.fetchPaymentScreenshotBytes(paymentId);
}

final paymentsControllerProvider =
    NotifierProvider<PaymentsController, PaymentsState>(PaymentsController.new);
