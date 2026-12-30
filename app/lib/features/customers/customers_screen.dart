import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/isp_api.dart';
import '../../core/models/customer_models.dart';
import '../routers/routers_controller.dart';
import '../soa/cash_receipt_sheet.dart';
import 'customers_controller.dart';

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(customersControllerProvider.notifier).load();
      final r = ref.read(routersControllerProvider);
      if (r.routers.isEmpty && !r.loadingRouters) {
        await ref.read(routersControllerProvider.notifier).loadRouters();
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openForm({CustomerAccount? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CustomerFormSheet(existing: existing),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            existing == null
                ? 'Naidagdag na ang bagong customer!'
                : 'Na-update na si ${existing.fullName}!',
          ),
        ),
      );
    }
  }

  Future<void> _payCash(CustomerAccount c) async {
    final amtCtrl = TextEditingController(
      text: c.numericAmount > 0 ? c.numericAmount.toStringAsFixed(0) : '',
    );
    final chosen = await showDialog<double>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text('Cash Payment · ${c.fullName}'),
        content: TextField(
          controller: amtCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Amount (PHP)',
            prefixText: '₱ ',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final amt = double.tryParse(amtCtrl.text.trim());
              if (amt != null && amt > 0) Navigator.pop(dlgCtx, amt);
            },
            child: const Text('Record Cash'),
          ),
        ],
      ),
    );
    amtCtrl.dispose();
    if (chosen == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final soa = await ref
          .read(customersControllerProvider.notifier)
          .recordCashPayment(username: c.username, amount: chosen);
      if (!mounted) return;
      if (soa != null) {
        await showCashReceiptSheet(context, ref, soa);
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Recorded ₱${chosen.toStringAsFixed(0)} for ${c.fullName}!',
            ),
          ),
        );
      }
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Hindi ma-record ang bayad.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(customersControllerProvider);
    final ctrl = ref.read(customersControllerProvider.notifier);
    final items = st.filtered(query: _searchCtrl.text);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customers (Add / Edit)'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: st.loading ? null : ctrl.load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add Customer'),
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
                    hintText: 'Hanapin pangalan, username, email...',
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
                      for (final e in <(String, String)>[
                        ('all', 'All (${st.items.length})'),
                        ('pppoe', 'PPPoE'),
                        ('ipoe', 'IPoE'),
                        ('vendo', 'Vendo'),
                        ('no_email', 'No Email (${st.noEmailCount})'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(e.$2),
                            selected: st.typeFilter == e.$1,
                            onSelected: (_) => ctrl.setFilter(e.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: st.loading && st.items.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? Center(
                        child: Text(
                          st.error ?? 'Walang customer sa filter na ito.',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: ctrl.load,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                          itemCount: items.length,
                          itemBuilder: (_, idx) {
                            final c = items[idx];
                            final svcColor = switch (c.customerType) {
                              'ipoe' => Colors.indigo.shade600,
                              'vendo' => Colors.teal.shade700,
                              _ => Colors.blue.shade700,
                            };
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            c.fullName,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                svcColor.withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            c.customerType.toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: svcColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '@${c.username}${c.routerLabel.isNotEmpty ? " · ${c.routerLabel}" : ""}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    if (c.linkLabel.isNotEmpty ||
                                        c.linkRef.isNotEmpty)
                                      Text(
                                        c.linkLabel.isNotEmpty
                                            ? c.linkLabel
                                            : c.linkRef,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Icon(
                                          c.hasEmail
                                              ? Icons.email_outlined
                                              : Icons.warning_amber_rounded,
                                          size: 15,
                                          color: c.hasEmail
                                              ? Colors.green.shade700
                                              : Colors.orange.shade800,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            c.hasEmail
                                                ? c.email
                                                : 'Walang email (i-edit para sa SOA PDF)',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: c.hasEmail
                                                  ? cs.onSurface
                                                  : Colors.orange.shade800,
                                              fontWeight: c.hasEmail
                                                  ? FontWeight.normal
                                                  : FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (c.isMonthly && c.amount.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          '₱${c.amount}/mo'
                                          '${c.schedule.isNotEmpty ? " · Day ${c.schedule}" : ""}'
                                          '${c.nextDue.isNotEmpty ? " · Due ${c.nextDue}" : ""}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: () =>
                                              _openForm(existing: c),
                                          icon: const Icon(Icons.edit_outlined,
                                              size: 16),
                                          label: const Text('Edit'),
                                        ),
                                        if (c.isMonthly)
                                          FilledButton.tonalIcon(
                                            onPressed: () => _payCash(c),
                                            icon: const Icon(Icons.payments,
                                                size: 16),
                                            label: const Text('Pay Cash'),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _CustomerFormSheet extends ConsumerStatefulWidget {
  const _CustomerFormSheet({this.existing});

  final CustomerAccount? existing;

  @override
  ConsumerState<_CustomerFormSheet> createState() => _CustomerFormSheetState();
}

class _CustomerFormSheetState extends ConsumerState<_CustomerFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _passwordCtrl;
  late final TextEditingController _fullNameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _linkRefCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _scheduleCtrl;
  late final TextEditingController _pctCtrl;
  late final TextEditingController _lockCodeCtrl;
  late final TextEditingController _coordCtrl;

  late String _type;
  late String _vendoMode;
  String? _routerId;
  List<CustomerLinkChoice> _choices = const [];
  bool _loadingChoices = false;
  bool _saving = false;
  String? _err;

  bool get _isEdit => widget.existing != null;

  bool get _usesMonthly =>
      _type == 'pppoe' || _type == 'ipoe' || (_type == 'vendo' && _vendoMode == 'fixed');

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.customerType ?? 'pppoe';
    _vendoMode = (e?.vendoMode.isNotEmpty ?? false) ? e!.vendoMode : 'percentage';
    _routerId = (e?.routerId.isNotEmpty ?? false) ? e!.routerId : null;
    _usernameCtrl = TextEditingController(text: e?.username ?? '');
    _passwordCtrl = TextEditingController();
    _fullNameCtrl = TextEditingController(text: e?.fullName ?? '');
    _emailCtrl = TextEditingController(text: e?.email ?? '');
    _mobileCtrl = TextEditingController(text: e?.mobile ?? '');
    _linkRefCtrl = TextEditingController(text: e?.linkRef ?? '');
    _amountCtrl = TextEditingController(text: e?.amount ?? '');
    _scheduleCtrl = TextEditingController(text: e?.schedule ?? '');
    _pctCtrl = TextEditingController(text: e?.percentage ?? '');
    _lockCodeCtrl = TextEditingController(text: e?.lockCode ?? '');
    _coordCtrl = TextEditingController(text: e?.mapCoord ?? '');

    Future.microtask(() {
      final routers = ref.read(routersControllerProvider).routers;
      if (_routerId == null && routers.isNotEmpty) {
        setState(() => _routerId = routers.first.id);
      }
      _loadChoices();
    });
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _fullNameCtrl.dispose();
    _emailCtrl.dispose();
    _mobileCtrl.dispose();
    _linkRefCtrl.dispose();
    _amountCtrl.dispose();
    _scheduleCtrl.dispose();
    _pctCtrl.dispose();
    _lockCodeCtrl.dispose();
    _coordCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadChoices() async {
    final rid = _routerId;
    if (rid == null || rid.isEmpty) return;
    setState(() => _loadingChoices = true);
    final list = await ref
        .read(customersControllerProvider.notifier)
        .getChoices(routerId: rid, type: _type);
    if (!mounted) return;
    setState(() {
      _choices = list;
      _loadingChoices = false;
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final rid = _routerId;
    if (rid == null || rid.isEmpty) {
      setState(() => _err = 'Pumili muna ng router.');
      return;
    }
    setState(() {
      _saving = true;
      _err = null;
    });

    final payload = <String, dynamic>{
      'fullName': _fullNameCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'mobile': _mobileCtrl.text.trim(),
      'customerType': _type,
      'routerId': rid,
      'linkRef': _linkRefCtrl.text.trim(),
      'mapCoord': _coordCtrl.text.trim(),
    };
    if (_passwordCtrl.text.isNotEmpty) {
      payload['password'] = _passwordCtrl.text;
    }
    if (_usesMonthly) {
      payload['amount'] = _amountCtrl.text.trim();
      payload['schedule'] = _scheduleCtrl.text.trim();
    }
    if (_type == 'vendo') {
      payload['vendoMode'] = _vendoMode;
      payload['lockCode'] = _lockCodeCtrl.text.trim();
      if (_vendoMode == 'percentage') {
        payload['percentage'] = _pctCtrl.text.trim();
      }
    }

    try {
      final ctrl = ref.read(customersControllerProvider.notifier);
      if (_isEdit) {
        await ctrl.updateCustomer(widget.existing!.username, payload);
      } else {
        payload['username'] = _usernameCtrl.text.trim();
        await ctrl.createCustomer(payload);
      }
      if (mounted) Navigator.pop(context, true);
    } on IspApiException catch (e) {
      if (mounted) setState(() => _err = e.message);
    } catch (_) {
      if (mounted) setState(() => _err = 'Hindi ma-save ang customer.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final routers = ref.watch(routersControllerProvider).routers;
    final cs = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEdit ? 'Edit Customer' : 'Add Customer',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (_err != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(_err!, style: TextStyle(color: cs.onErrorContainer)),
                ),
                const SizedBox(height: 10),
              ],
              if (!_isEdit) ...[
                TextFormField(
                  controller: _usernameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Username *',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
              ],
              TextFormField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: _isEdit
                      ? 'New Password (optional)'
                      : 'Password *',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                validator: (v) {
                  if (!_isEdit && (v == null || v.isEmpty)) return 'Required';
                  return null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _fullNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email (for SOA PDF)',
                  prefixIcon: Icon(Icons.email_outlined),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile Number',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'pppoe', label: Text('PPPoE')),
                  ButtonSegment(value: 'ipoe', label: Text('IPoE')),
                  ButtonSegment(value: 'vendo', label: Text('Vendo')),
                ],
                selected: {_type},
                onSelectionChanged: (s) {
                  setState(() => _type = s.first);
                  _loadChoices();
                },
              ),
              const SizedBox(height: 10),
              if (routers.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: routers.any((r) => r.id == _routerId)
                      ? _routerId
                      : routers.first.id,
                  decoration: const InputDecoration(
                    labelText: 'Router',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: routers
                      .map((r) => DropdownMenuItem(
                            value: r.id,
                            child: Text(r.displayName),
                          ))
                      .toList(),
                  onChanged: (rid) {
                    setState(() => _routerId = rid);
                    _loadChoices();
                  },
                ),
              const SizedBox(height: 10),
              if (_loadingChoices)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(),
                ),
              if (_choices.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DropdownButtonFormField<String>(
                    initialValue: _choices.any((c) => c.value == _linkRefCtrl.text)
                        ? _linkRefCtrl.text
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: _type == 'vendo'
                          ? 'Select JuanFi Device'
                          : (_type == 'ipoe'
                              ? 'Select IPoE Binding / MAC'
                              : 'Select PPPoE Secret'),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: _choices
                        .map((c) => DropdownMenuItem(
                              value: c.value,
                              child: Text(
                                c.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _linkRefCtrl.text = val);
                    },
                  ),
                ),
              TextFormField(
                controller: _linkRefCtrl,
                decoration: InputDecoration(
                  labelText: _type == 'vendo'
                      ? 'JuanFi Device ID *'
                      : (_type == 'ipoe' ? 'MAC Address *' : 'PPPoE Username *'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              if (_type == 'vendo') ...[
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'percentage', label: Text('Percentage')),
                    ButtonSegment(value: 'fixed', label: Text('Fixed Monthly')),
                  ],
                  selected: {_vendoMode},
                  onSelectionChanged: (s) =>
                      setState(() => _vendoMode = s.first),
                ),
                const SizedBox(height: 10),
                if (_vendoMode == 'percentage')
                  TextFormField(
                    controller: _pctCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Percentage (%)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _lockCodeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Lock Code (optional)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
              if (_usesMonthly) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Amount (₱)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _scheduleCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Due Day (1–31)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              TextFormField(
                controller: _coordCtrl,
                decoration: const InputDecoration(
                  labelText: 'Map GPS (lat,lng optional)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _saving ? null : _submit,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save),
                label: Text(_isEdit ? 'Save Changes' : 'Create Customer'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
