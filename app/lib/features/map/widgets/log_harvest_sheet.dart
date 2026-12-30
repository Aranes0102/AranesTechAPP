import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import '../../../core/api/isp_api.dart';
import '../../../core/models/map_models.dart';

typedef HarvestSubmitFn = Future<HarvestSubmitResult> Function({
  required String username,
  required double coins,
  required double charged,
  required double internet,
  required String at,
  required String reqId,
  String notes,
});

typedef HarvestQueueOfflineFn = Future<void> Function({
  required String username,
  required double coins,
  required double charged,
  required double internet,
  required String at,
  required String reqId,
  String notes,
});

class LogHarvestSheet extends StatefulWidget {
  const LogHarvestSheet({
    required this.vendo,
    required this.isOffline,
    required this.onSubmit,
    this.onQueueOffline,
    super.key,
  });

  final HarvestVendo vendo;
  final bool isOffline;
  final HarvestSubmitFn onSubmit;
  final HarvestQueueOfflineFn? onQueueOffline;

  @override
  State<LogHarvestSheet> createState() => _LogHarvestSheetState();
}

class _LogHarvestSheetState extends State<LogHarvestSheet> {
  final _formKey = GlobalKey<FormState>();
  final _coinsCtrl = TextEditingController();
  final _chargedCtrl = TextEditingController(text: '0');
  late final TextEditingController _internetCtrl;
  final _noteCtrl = TextEditingController();

  /// Generated ONCE per sheet open so network retries reuse the exact same
  /// idempotency key on /api/customers/:username/harvest.
  late final String _reqId;
  late String _dateYmd;
  bool _submitting = false;
  String? _error;
  bool _canQueueFromError = false;

  @override
  void initState() {
    super.initState();
    _reqId = const Uuid().v4();
    _dateYmd = todayManilaYmd();
    _internetCtrl = TextEditingController(
      text: widget.vendo.hasInternet
          ? (widget.vendo.internetAmount.isNotEmpty
              ? widget.vendo.internetAmount
              : '0')
          : '0',
    );
  }

  @override
  void dispose() {
    _coinsCtrl.dispose();
    _chargedCtrl.dispose();
    _internetCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final initial = DateTime.tryParse(_dateYmd) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dateYmd = '${picked.year.toString().padLeft(4, '0')}-'
          '${picked.month.toString().padLeft(2, '0')}-'
          '${picked.day.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _queueOffline() async {
    final fn = widget.onQueueOffline;
    if (fn == null || !widget.vendo.isPercentage) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await fn(
        username: widget.vendo.username,
        coins: double.parse(_coinsCtrl.text.trim()),
        charged: double.tryParse(_chargedCtrl.text.trim()) ?? 0,
        internet: widget.vendo.hasInternet
            ? (double.tryParse(_internetCtrl.text.trim()) ?? 0)
            : 0,
        at: _dateYmd,
        reqId: _reqId,
        notes: _noteCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, const HarvestSubmitResult(duplicate: false, resetError: 'QUEUED_OFFLINE'));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Hindi ma-save sa Offline Queue.';
      });
    }
  }

  Future<void> _submit() async {
    if (widget.isOffline) {
      if (widget.onQueueOffline != null) await _queueOffline();
      return;
    }
    if (!widget.vendo.isPercentage) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
      _canQueueFromError = false;
    });
    try {
      final res = await widget.onSubmit(
        username: widget.vendo.username,
        coins: double.parse(_coinsCtrl.text.trim()),
        charged: double.tryParse(_chargedCtrl.text.trim()) ?? 0,
        internet: widget.vendo.hasInternet
            ? (double.tryParse(_internetCtrl.text.trim()) ?? 0)
            : 0,
        at: _dateYmd,
        reqId: _reqId,
        notes: _noteCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, res);
    } on IspApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
        _canQueueFromError = e.isNetworkError && widget.onQueueOffline != null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Hindi na-save ang harvest. Subukan ulit.';
        _canQueueFromError = widget.onQueueOffline != null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final offlineQueueMode = widget.isOffline && widget.onQueueOffline != null;
    final canSubmit =
        (!widget.isOffline || offlineQueueMode) && widget.vendo.isPercentage && !_submitting;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Log Harvest · ${widget.vendo.displayName}',
                  style: tt.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                if (widget.vendo.percentage.isNotEmpty)
                  Text(
                    'Share: ${widget.vendo.percentage}% · Request ID ready',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                const SizedBox(height: 12),
                if (widget.isOffline)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      offlineQueueMode
                          ? 'Offline mode: Ise-save muna sa Offline Queue at kusang magsi-sync pag bumalik ang internet.'
                          : 'Offline mode: Hindi pwedeng mag-record ng harvest nang walang internet dahil nagre-reset ng live JuanFi coin counter ang server.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.amber.shade900,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (_error != null && _error!.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: cs.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _error!,
                          style: TextStyle(color: cs.onErrorContainer, fontSize: 13),
                        ),
                        if (_canQueueFromError) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _submitting ? null : _queueOffline,
                            icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                            label: const Text('Save to Offline Queue'),
                          ),
                        ],
                      ],
                    ),
                  ),
                TextFormField(
                  controller: _coinsCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Coins (₱)',
                    prefixIcon: Icon(Icons.monetization_on_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    if (n == null || n < 0) return 'Ilagay ang tamang halaga ng coins';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _chargedCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Charged / Abuno (₱)',
                    prefixIcon: Icon(Icons.remove_circle_outline),
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    if (n == null || n < 0) return 'Invalid na halaga';
                    return null;
                  },
                ),
                if (widget.vendo.hasInternet) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _internetCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Internet Deduction (₱)',
                      prefixIcon: Icon(Icons.wifi),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final n = double.tryParse((v ?? '').trim());
                      if (n == null || n < 0) return 'Invalid na halaga';
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text('Petsa: $_dateYmd'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: canSubmit ? _submit : null,
                  icon: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(
                    _submitting
                        ? 'Saving...'
                        : (offlineQueueMode
                            ? 'Save to Offline Queue'
                            : 'Submit Harvest'),
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
