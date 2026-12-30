import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/isp_api.dart';
import '../../core/models/isp_dashboard_models.dart';
import '../../core/models/ops_models.dart';
import '../../core/models/soa_models.dart';
import '../../core/printer/thermal_printer_service.dart';
import '../routers/routers_controller.dart';

const _voucherAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

const _defaultPresets = <HotspotRatePreset>[
  HotspotRatePreset(amount: 5, minutes: 60, label: '1 Hour'),
  HotspotRatePreset(amount: 10, minutes: 180, label: '3 Hours'),
  HotspotRatePreset(amount: 20, minutes: 1440, label: '1 Day'),
  HotspotRatePreset(amount: 50, minutes: 4320, label: '3 Days'),
];

String generateVoucherCode({
  String prefix = 'AT',
  int randomLen = 6,
  math.Random? rng,
}) {
  final r = rng ?? math.Random.secure();
  final cleanPrefix =
      prefix.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  final buf = StringBuffer(cleanPrefix);
  final len = randomLen.clamp(4, 12);
  for (var i = 0; i < len; i++) {
    buf.write(_voucherAlphabet[r.nextInt(_voucherAlphabet.length)]);
  }
  return buf.toString();
}

class VoucherGeneratorScreen extends ConsumerStatefulWidget {
  const VoucherGeneratorScreen({super.key});

  @override
  ConsumerState<VoucherGeneratorScreen> createState() =>
      _VoucherGeneratorScreenState();
}

class _VoucherGeneratorScreenState
    extends ConsumerState<VoucherGeneratorScreen> {
  final _minutesCtrl = TextEditingController(text: '60');
  final _priceCtrl = TextEditingController(text: '5');
  final _prefixCtrl = TextEditingController(text: 'AT');
  final _customCodeCtrl = TextEditingController();

  String? _routerId;
  List<HotspotRatePreset> _presets = _defaultPresets;
  bool _loadingRates = false;
  bool _generating = false;
  bool _printing = false;
  int _qty = 1;
  String? _error;
  List<GeneratedHotspotVoucher> _generated = const [];

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final rst = ref.read(routersControllerProvider);
      if (rst.routers.isEmpty && !rst.loadingRouters) {
        await ref.read(routersControllerProvider.notifier).loadRouters();
      }
      if (!mounted) return;
      final after = ref.read(routersControllerProvider);
      final initial = after.selectedRouterId ??
          (after.routers.isNotEmpty ? after.routers.first.id : null);
      if (initial != null && initial.isNotEmpty) {
        setState(() => _routerId = initial);
        await _loadRates(initial);
      }
    });
  }

  @override
  void dispose() {
    _minutesCtrl.dispose();
    _priceCtrl.dispose();
    _prefixCtrl.dispose();
    _customCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRates(String routerId) async {
    setState(() => _loadingRates = true);
    try {
      final rates = await ref.read(ispApiProvider).getHotspotRatesConfig(routerId);
      if (!mounted || _routerId != routerId) return;
      setState(() {
        _presets = rates.isNotEmpty ? rates : _defaultPresets;
        _loadingRates = false;
      });
    } catch (_) {
      if (!mounted || _routerId != routerId) return;
      setState(() {
        _presets = _defaultPresets;
        _loadingRates = false;
      });
    }
  }

  void _applyPreset(HotspotRatePreset p) {
    setState(() {
      _minutesCtrl.text = '${p.minutes}';
      _priceCtrl.text = p.amount > 0 ? p.amount.toStringAsFixed(0) : '';
    });
  }

  SavedRouter? _currentRouter(List<SavedRouter> routers) {
    final id = _routerId;
    if (id == null || id.isEmpty) {
      return routers.isNotEmpty ? routers.first : null;
    }
    for (final r in routers) {
      if (r.id == id) return r;
    }
    return routers.isNotEmpty ? routers.first : null;
  }

  Future<void> _generate() async {
    final routers = ref.read(routersControllerProvider).routers;
    final router = _currentRouter(routers);
    if (router == null) {
      setState(() => _error = 'Walang naka-save na router.');
      return;
    }
    final minutes = int.tryParse(_minutesCtrl.text.trim()) ?? 0;
    if (minutes < 1 || minutes > 44640) {
      setState(() => _error = 'Invalid duration (1–44,640 minutes).');
      return;
    }
    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0;
    final customCode = _customCodeCtrl.text.trim().toUpperCase();
    final useCustom = customCode.isNotEmpty;
    final targetQty = useCustom ? 1 : _qty.clamp(1, 20);

    setState(() {
      _generating = true;
      _error = null;
    });

    final api = ref.read(ispApiProvider);
    final created = <GeneratedHotspotVoucher>[];
    final failures = <String>[];
    final seen = <String>{};
    final now = DateTime.now();

    for (var i = 0; i < targetQty; i++) {
      var code = useCustom
          ? customCode
          : generateVoucherCode(prefix: _prefixCtrl.text);
      var guard = 0;
      while (!useCustom && seen.contains(code) && guard < 10) {
        code = generateVoucherCode(prefix: _prefixCtrl.text);
        guard++;
      }
      seen.add(code);
      try {
        await api.createHotspotVoucher(
          routerId: router.id,
          code: code,
          seconds: minutes * 60,
        );
        created.add(
          GeneratedHotspotVoucher(
            code: code,
            minutes: minutes,
            amount: price > 0 ? price : 0,
            routerLabel: router.displayName,
            createdAt: now,
          ),
        );
      } on IspApiException catch (e) {
        failures.add('$code: ${e.message}');
      } catch (_) {
        failures.add('$code: failed');
      }
    }

    if (!mounted) return;
    setState(() {
      _generating = false;
      _generated = created;
      if (failures.isNotEmpty) {
        _error = 'May ${failures.length} na hindi nagawa: ${failures.first}';
      }
    });
    if (created.isNotEmpty) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Nagawa ang ${created.length} voucher sa ${router.displayName}!',
          ),
        ),
      );
    }
  }

  Future<void> _copyText(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(label)),
    );
  }

  Future<void> _copyAll() async {
    if (_generated.isEmpty) return;
    final text = _generated
        .map((v) =>
            '${v.code} (${v.durationLabel}${v.amount > 0 ? ' · ₱${v.amount.toStringAsFixed(0)}' : ''})')
        .join('\n');
    await _copyText(text, 'Copied ${_generated.length} voucher(s)!');
  }

  Future<PairedBluetoothPrinter?> _pickPrinter(
    ThermalPrinterService svc,
  ) async {
    final printers = await svc.getPairedPrinters();
    if (!mounted) return null;
    if (printers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Walang paired Bluetooth printer. I-pair muna ang P210 sa Settings.',
          ),
        ),
      );
      return null;
    }
    return showModalBottomSheet<PairedBluetoothPrinter>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Pumili ng Bluetooth Printer',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            for (final p in printers)
              ListTile(
                leading: const Icon(Icons.print_outlined),
                title: Text(p.name),
                subtitle: Text(p.address),
                onTap: () => Navigator.pop(ctx, p),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _print58mm() async {
    if (_generated.isEmpty || _printing) return;
    final messenger = ScaffoldMessenger.of(context);
    if (kIsWeb) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text(
            'Direct Bluetooth printing ay sa Android APK. Gamitin ang Copy All sa browser.',
          ),
          action: SnackBarAction(label: 'Copy All', onPressed: _copyAll),
        ),
      );
      return;
    }

    setState(() => _printing = true);
    try {
      final svc = ref.read(thermalPrinterServiceProvider);
      var cfg = await svc.loadConfig();
      if (!cfg.hasPrinter) {
        final picked = await _pickPrinter(svc);
        if (picked == null) {
          if (mounted) setState(() => _printing = false);
          return;
        }
        cfg = PrinterConfig(
          address: picked.address,
          name: picked.name,
          mode: cfg.mode,
        );
        await svc.saveConfig(cfg);
      }
      final lines = buildVoucherThermalLines(
        shopName: 'AranesTech WiFi',
        routerLabel: _generated.first.routerLabel,
        vouchers: _generated,
      );
      await svc.printLines(address: cfg.address, lines: lines);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Printed ${_generated.length} voucher(s)!')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Print error: $e')),
      );
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rst = ref.watch(routersControllerProvider);
    final routers = rst.routers;
    final activeRouter = _currentRouter(routers);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hotspot Vouchers'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Router',
                    style: tt.labelLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  if (rst.loadingRouters && routers.isEmpty)
                    const LinearProgressIndicator()
                  else if (routers.isEmpty)
                    Text(
                      'Walang naka-save na MikroTik router.',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    )
                  else
                    DropdownButtonFormField<String>(
                      initialValue: activeRouter?.id,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final r in routers)
                          DropdownMenuItem(
                            value: r.id,
                            child: Text(r.displayName),
                          ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _routerId = v);
                        _loadRates(v);
                      },
                    ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        'Rate Presets',
                        style: tt.labelLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (_loadingRates) ...[
                        const SizedBox(width: 8),
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final p in _presets)
                        ActionChip(
                          label: Text(p.chipLabel),
                          onPressed: () => _applyPreset(p),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _minutesCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Duration (min)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Price (₱, optional)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _prefixCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Prefix',
                            hintText: 'AT',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _customCodeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Custom code (opt.)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Quantity',
                    style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final q in const [1, 3, 5, 10])
                        ChoiceChip(
                          label: Text('$q'),
                          selected: _qty == q && _customCodeCtrl.text.trim().isEmpty,
                          onSelected: _customCodeCtrl.text.trim().isNotEmpty
                              ? null
                              : (_) => setState(() => _qty = q),
                        ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: cs.error,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _generating || activeRouter == null ? null : _generate,
                      icon: _generating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.confirmation_number_outlined),
                      label: Text(
                        _generating
                            ? 'Generating...'
                            : 'Generate ${_customCodeCtrl.text.trim().isNotEmpty ? 1 : _qty} Voucher(s)',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_generated.isNotEmpty) ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Generated Vouchers (${_generated.length})',
                            style: tt.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _copyAll,
                          icon: const Icon(Icons.copy_all, size: 18),
                          label: const Text('Copy All'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: _printing ? null : _print58mm,
                          icon: _printing
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.print_outlined, size: 18),
                          label: const Text('Print 58mm'),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    for (final v in _generated)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          v.code,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                        subtitle: Text(
                          '${v.durationLabel}${v.amount > 0 ? ' · ₱${v.amount.toStringAsFixed(0)}' : ''} · ${v.routerLabel}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Copy ${v.code}',
                          icon: const Icon(Icons.copy, size: 18),
                          onPressed: () =>
                              _copyText(v.code, 'Copied ${v.code}!'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
