import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/isp_api.dart';
import '../../core/models/ops_models.dart';

class QrPaymentsState {
  const QrPaymentsState({
    this.items = const [],
    this.counts = const {},
    this.filter = 'needs_action',
    this.vpnOnly = false,
    this.loading = false,
    this.error,
  });

  final List<AdminQrPayment> items;
  final Map<String, int> counts;
  final String filter;
  final bool vpnOnly;
  final bool loading;
  final String? error;

  List<AdminQrPayment> filtered({String query = ''}) {
    final q = query.trim().toLowerCase();
    return items.where((p) {
      if (vpnOnly && !p.isVpnTopup) return false;
      if (q.isEmpty) return true;
      return p.displayName.toLowerCase().contains(q) ||
          p.username.toLowerCase().contains(q) ||
          p.userEmail.toLowerCase().contains(q) ||
          p.extractedRefNo.toLowerCase().contains(q) ||
          p.refNo.toLowerCase().contains(q) ||
          p.label.toLowerCase().contains(q);
    }).toList();
  }

  QrPaymentsState copyWith({
    List<AdminQrPayment>? items,
    Map<String, int>? counts,
    String? filter,
    bool? vpnOnly,
    bool? loading,
    String? error,
    bool clearError = false,
  }) =>
      QrPaymentsState(
        items: items ?? this.items,
        counts: counts ?? this.counts,
        filter: filter ?? this.filter,
        vpnOnly: vpnOnly ?? this.vpnOnly,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
      );
}

class QrPaymentsController extends Notifier<QrPaymentsState> {
  @override
  QrPaymentsState build() => const QrPaymentsState();

  IspApi get _api => ref.read(ispApiProvider);

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final res = await _api.getAdminQrPayments(filter: state.filter);
      state = state.copyWith(
        items: res.items,
        counts: res.counts,
        loading: false,
        clearError: true,
      );
    } on IspApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: 'Hindi ma-load ang VPN/QR payments.',
      );
    }
  }

  void setFilter(String filter) {
    state = state.copyWith(filter: filter);
    load();
  }

  void toggleVpnOnly() {
    state = state.copyWith(vpnOnly: !state.vpnOnly);
  }

  Future<void> approve({
    required String orderId,
    required String refNo,
  }) async {
    await _api.approveQrPayment(orderId: orderId, refNo: refNo);
    await load();
  }

  Future<void> reject({
    required String orderId,
    required String reason,
  }) async {
    await _api.rejectQrPayment(orderId: orderId, reason: reason);
    await load();
  }

  Future<void> markAudited(String orderId) async {
    await _api.auditQrPayment(orderId);
    await load();
  }

  Future<Uint8List> fetchReceipt(String orderId) =>
      _api.fetchQrPaymentReceiptBytes(orderId);
}

final qrPaymentsControllerProvider =
    NotifierProvider<QrPaymentsController, QrPaymentsState>(
        QrPaymentsController.new);
