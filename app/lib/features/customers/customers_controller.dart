import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/isp_api.dart';
import '../../core/models/customer_models.dart';
import '../../core/models/soa_models.dart';

class CustomersState {
  const CustomersState({
    this.items = const [],
    this.loading = false,
    this.error,
    this.typeFilter = 'all',
  });

  final List<CustomerAccount> items;
  final bool loading;
  final String? error;
  final String typeFilter; // 'all' | 'pppoe' | 'ipoe' | 'vendo' | 'no_email'

  int get noEmailCount => items.where((c) => !c.hasEmail).length;

  List<CustomerAccount> filtered({String query = ''}) {
    final q = query.trim().toLowerCase();
    return items.where((c) {
      if (typeFilter == 'no_email') {
        if (c.hasEmail) return false;
      } else if (typeFilter != 'all' && c.customerType != typeFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return c.fullName.toLowerCase().contains(q) ||
          c.username.toLowerCase().contains(q) ||
          c.email.toLowerCase().contains(q) ||
          c.routerLabel.toLowerCase().contains(q) ||
          c.linkLabel.toLowerCase().contains(q) ||
          c.linkRef.toLowerCase().contains(q);
    }).toList();
  }

  CustomersState copyWith({
    List<CustomerAccount>? items,
    bool? loading,
    String? error,
    bool clearError = false,
    String? typeFilter,
  }) =>
      CustomersState(
        items: items ?? this.items,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        typeFilter: typeFilter ?? this.typeFilter,
      );
}

class CustomersController extends Notifier<CustomersState> {
  @override
  CustomersState build() => const CustomersState();

  IspApi get _api => ref.read(ispApiProvider);

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final list = await _api.getCustomers();
      state = state.copyWith(items: list, loading: false, clearError: true);
    } on IspApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: 'Hindi ma-load ang customer list.',
      );
    }
  }

  void setFilter(String filter) {
    state = state.copyWith(typeFilter: filter);
  }

  Future<List<CustomerLinkChoice>> getChoices({
    required String routerId,
    required String type,
  }) =>
      _api.getCustomerLinkChoices(routerId: routerId, type: type);

  Future<void> createCustomer(Map<String, dynamic> payload) async {
    await _api.createCustomer(payload);
    await load();
  }

  Future<void> updateCustomer(
    String username,
    Map<String, dynamic> payload,
  ) async {
    await _api.updateCustomer(username, payload);
    await load();
  }

  Future<SoaRecord?> recordCashPayment({
    required String username,
    required double amount,
  }) async {
    await _api.recordCustomerPayment(username: username, amount: amount);
    final soa = _api.takeLastPaymentSoa();
    await load();
    return soa;
  }
}

final customersControllerProvider =
    NotifierProvider<CustomersController, CustomersState>(
        CustomersController.new);
