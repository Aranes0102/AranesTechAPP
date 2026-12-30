import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/isp_api.dart';
import '../../core/models/soa_models.dart';
import 'soa_controller.dart';

const _soaPlaceholders = [
  '{{ispName}}',
  '{{customerName}}',
  '{{soaNo}}',
  '{{amount}}',
  '{{serviceType}}',
  '{{nextDue}}',
  '{{balance}}',
  '{{refNo}}',
  '{{creditsAdded}}',
  '{{creditsBalance}}',
  '{{daysLeft}}',
];

class SoaSettingsScreen extends ConsumerStatefulWidget {
  const SoaSettingsScreen({super.key});

  @override
  ConsumerState<SoaSettingsScreen> createState() => _SoaSettingsScreenState();
}

class _SoaSettingsScreenState extends ConsumerState<SoaSettingsScreen> {
  final _ispNameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _docTitleCtrl = TextEditingController();
  final _prefixCtrl = TextEditingController();
  final _disclaimerCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController();
  final _thankYouCtrl = TextEditingController();
  final _extraNoteCtrl = TextEditingController();
  final _testEmailCtrl = TextEditingController();

  SoaSettings _draft = const SoaSettings();
  String _activeSvc = 'pppoe';
  bool _hydrated = false;
  Uint8List? _previewPng;
  bool _loadingPreview = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(soaSettingsControllerProvider.notifier).load();
      if (!mounted) return;
      _hydrateFromState(ref.read(soaSettingsControllerProvider).settings);
    });
  }

  @override
  void dispose() {
    _ispNameCtrl.dispose();
    _addressCtrl.dispose();
    _contactCtrl.dispose();
    _docTitleCtrl.dispose();
    _prefixCtrl.dispose();
    _disclaimerCtrl.dispose();
    _subjectCtrl.dispose();
    _thankYouCtrl.dispose();
    _extraNoteCtrl.dispose();
    _testEmailCtrl.dispose();
    super.dispose();
  }

  void _hydrateFromState(SoaSettings s) {
    _draft = s;
    _ispNameCtrl.text = s.ispName;
    _addressCtrl.text = s.address;
    _contactCtrl.text = s.contact;
    _docTitleCtrl.text = s.documentTitle;
    _prefixCtrl.text = s.soaPrefix;
    _disclaimerCtrl.text = s.disclaimer;
    _syncTemplateCtrls();
    setState(() => _hydrated = true);
  }

  void _syncTemplateCtrls() {
    final tpl = _draft.templateFor(_activeSvc);
    _subjectCtrl.text = tpl.subject;
    _thankYouCtrl.text = tpl.thankYou;
    _extraNoteCtrl.text = tpl.extraNote;
  }

  void _commitCurrentTemplate() {
    final tpl = SoaServiceTemplate(
      subject: _subjectCtrl.text.trim(),
      thankYou: _thankYouCtrl.text.trim(),
      extraNote: _extraNoteCtrl.text.trim(),
    );
    if (_activeSvc == 'ipoe') {
      _draft = _draft.copyWith(ipoeTemplate: tpl);
    } else if (_activeSvc == 'vpn') {
      _draft = _draft.copyWith(vpnTemplate: tpl);
    } else {
      _draft = _draft.copyWith(pppoeTemplate: tpl);
    }
  }

  SoaSettings _buildPayload() {
    _commitCurrentTemplate();
    return _draft.copyWith(
      ispName: _ispNameCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      contact: _contactCtrl.text.trim(),
      documentTitle: _docTitleCtrl.text.trim(),
      soaPrefix: _prefixCtrl.text.trim().toUpperCase(),
      disclaimer: _disclaimerCtrl.text.trim(),
    );
  }

  void _insertPlaceholder(String ph) {
    final sel = _thankYouCtrl.selection;
    final text = _thankYouCtrl.text;
    final start = sel.start >= 0 ? sel.start : text.length;
    final end = sel.end >= 0 ? sel.end : text.length;
    final next = text.replaceRange(start, end, ph);
    _thankYouCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + ph.length),
    );
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(soaSettingsControllerProvider.notifier)
          .saveSettings(_buildPayload());
      _hydrateFromState(ref.read(soaSettingsControllerProvider).settings);
      messenger.showSnackBar(
        const SnackBar(content: Text('Na-save na ang SOA Format Settings!')),
      );
    } on IspApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Hindi ma-save ang settings.')),
      );
    }
  }

  Future<void> _pickPrinter() async {
    final messenger = ScaffoldMessenger.of(context);
    final ctrl = ref.read(soaSettingsControllerProvider.notifier);
    try {
      final list = await ctrl.getPairedPrinters();
      if (!mounted) return;
      if (list.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Walang paired Bluetooth printer. I-pair muna ang P210 / 58mm printer sa Android Settings.',
            ),
          ),
        );
        return;
      }
      final picked = await showDialog<PairedBluetoothPrinter>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Select Bluetooth Printer'),
          children: [
            for (final p in list)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, p),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      p.address,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
      if (picked != null) {
        final cur = ref.read(soaSettingsControllerProvider).printer;
        await ctrl.savePrinter(
          PrinterConfig(
            address: picked.address,
            name: picked.name,
            mode: cur.mode,
          ),
        );
        messenger.showSnackBar(
          SnackBar(content: Text('Napiling printer: ${picked.name}')),
        );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _testPrint() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(soaSettingsControllerProvider.notifier)
          .testPrintBluetooth(_activeSvc);
      messenger.showSnackBar(
        const SnackBar(content: Text('Naipadala sa Bluetooth printer!')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _shareFunPrintPreview() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(soaSettingsControllerProvider.notifier)
          .sharePreviewThermal(_activeSvc);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _loadPreviewImage() async {
    setState(() => _loadingPreview = true);
    try {
      final png = await ref
          .read(soaSettingsControllerProvider.notifier)
          .fetchPreviewThermalPng(_activeSvc);
      if (mounted) setState(() => _previewPng = png);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingPreview = false);
    }
  }

  Future<void> _sendTestEmail() async {
    final email = _testEmailCtrl.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    if (email.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Maglagay muna ng test email.')),
      );
      return;
    }
    try {
      await ref
          .read(soaSettingsControllerProvider.notifier)
          .sendTestEmail(email: email, serviceType: _activeSvc);
      messenger.showSnackBar(
        SnackBar(content: Text('Naipadala ang test SOA PDF sa $email!')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _pickLogo() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dataUrl =
          await ref.read(soaSettingsControllerProvider.notifier).pickLogoDataUrl();
      if (!mounted || dataUrl == null || dataUrl.isEmpty) return;
      setState(() => _draft = _draft.copyWith(logoDataUrl: dataUrl));
      messenger.showSnackBar(
        const SnackBar(content: Text('Napili ang logo! Pindutin ang Save SOA Settings.')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Uint8List? _decodeLogoBytes(String dataUrl) {
    final idx = dataUrl.indexOf(',');
    if (idx < 0 || idx + 1 >= dataUrl.length) return null;
    try {
      return base64Decode(dataUrl.substring(idx + 1));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(soaSettingsControllerProvider);
    final cs = Theme.of(context).colorScheme;
    final canEdit = st.canEdit || !_hydrated;

    return Scaffold(
      appBar: AppBar(title: const Text('SOA Format & Printer')),
      body: st.loading && !_hydrated
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (st.error != null)
                  Card(
                    color: cs.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        st.error!,
                        style: TextStyle(color: cs.onErrorContainer),
                      ),
                    ),
                  ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Header & Branding (BIR-safe)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _ispNameCtrl,
                          enabled: canEdit,
                          decoration: const InputDecoration(
                            labelText: 'ISP / Business Name',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _contactCtrl,
                          enabled: canEdit,
                          decoration: const InputDecoration(
                            labelText: 'Contact Number / Info',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _addressCtrl,
                          enabled: canEdit,
                          decoration: const InputDecoration(
                            labelText: 'Address (optional)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            if (_draft.logoDataUrl.isNotEmpty) ...[
                              Builder(builder: (_) {
                                final bytes = _decodeLogoBytes(_draft.logoDataUrl);
                                if (bytes == null) return const SizedBox.shrink();
                                return Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.memory(
                                      bytes,
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                );
                              }),
                            ],
                            Expanded(
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: canEdit ? _pickLogo : null,
                                    icon: const Icon(Icons.image_outlined, size: 18),
                                    label: const Text('Upload Logo'),
                                  ),
                                  if (_draft.logoDataUrl.isNotEmpty)
                                    TextButton(
                                      onPressed: canEdit
                                          ? () => setState(
                                                () => _draft =
                                                    _draft.copyWith(logoDataUrl: ''),
                                              )
                                          : null,
                                      child: const Text('Remove'),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _docTitleCtrl,
                          enabled: canEdit,
                          decoration: const InputDecoration(
                            labelText: 'Document Label',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final preset in const [
                              'PAYMENT ACKNOWLEDGEMENT / SOA',
                              'STATEMENT OF ACCOUNT',
                              'PAYMENT ACKNOWLEDGEMENT RECEIPT',
                            ])
                              ActionChip(
                                label: Text(
                                  preset,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                onPressed: canEdit
                                    ? () => _docTitleCtrl.text = preset
                                    : null,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _prefixCtrl,
                          enabled: canEdit,
                          decoration: const InputDecoration(
                            labelText: 'Ref Prefix (bawal ang OR)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _disclaimerCtrl,
                          enabled: canEdit,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Footer Disclaimer',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Format per Service (IPoE / PPPoE / VPN)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'ipoe', label: Text('IPoE')),
                            ButtonSegment(value: 'pppoe', label: Text('PPPoE')),
                            ButtonSegment(value: 'vpn', label: Text('VPN')),
                          ],
                          selected: {_activeSvc},
                          onSelectionChanged: (s) {
                            _commitCurrentTemplate();
                            setState(() {
                              _activeSvc = s.first;
                              _syncTemplateCtrls();
                              _previewPng = null;
                            });
                          },
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _subjectCtrl,
                          enabled: canEdit,
                          decoration: const InputDecoration(
                            labelText: 'Email Subject',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _thankYouCtrl,
                          enabled: canEdit,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Mensahe / Pasasalamat',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final ph in _soaPlaceholders)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  ph,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                onPressed:
                                    canEdit ? () => _insertPlaceholder(ph) : null,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _extraNoteCtrl,
                          enabled: canEdit,
                          decoration: const InputDecoration(
                            labelText: 'Extra Note (optional)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Auto-Send Email',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('IPoE / PPPoE GCash Approval'),
                          value: _draft.autoSend.gcash,
                          onChanged: canEdit
                              ? (v) => setState(() => _draft = _draft.copyWith(
                                    autoSend: _draft.autoSend.copyWith(gcash: v),
                                  ))
                              : null,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('VPN Top-Up (GCash/QR)'),
                          value: _draft.autoSend.vpnTopup,
                          onChanged: canEdit
                              ? (v) => setState(() => _draft = _draft.copyWith(
                                    autoSend:
                                        _draft.autoSend.copyWith(vpnTopup: v),
                                  ))
                              : null,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('PayMongo Payments'),
                          value: _draft.autoSend.paymongo,
                          onChanged: canEdit
                              ? (v) => setState(() => _draft = _draft.copyWith(
                                    autoSend:
                                        _draft.autoSend.copyWith(paymongo: v),
                                  ))
                              : null,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Cash Payments'),
                          value: _draft.autoSend.cash,
                          onChanged: canEdit
                              ? (v) => setState(() => _draft = _draft.copyWith(
                                    autoSend: _draft.autoSend.copyWith(cash: v),
                                  ))
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '58mm Thermal Printer (Bluetooth P210 / Fun Print)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          st.printer.hasPrinter
                              ? 'Selected: ${st.printer.name} (${st.printer.address})'
                              : 'Walang napiling Bluetooth printer.',
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'text',
                              label: Text('Fast Text ESC/POS'),
                            ),
                            ButtonSegment(
                              value: 'image',
                              label: Text('Image w/ Logo'),
                            ),
                          ],
                          selected: {st.printer.mode},
                          onSelectionChanged: (s) => ref
                              .read(soaSettingsControllerProvider.notifier)
                              .savePrinter(
                                PrinterConfig(
                                  address: st.printer.address,
                                  name: st.printer.name,
                                  mode: s.first,
                                ),
                              ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (!kIsWeb)
                              OutlinedButton.icon(
                                onPressed: _pickPrinter,
                                icon: const Icon(Icons.bluetooth_searching,
                                    size: 18),
                                label: const Text('Select Printer'),
                              ),
                            if (!kIsWeb)
                              FilledButton.tonalIcon(
                                onPressed: _testPrint,
                                icon: const Icon(Icons.print, size: 18),
                                label: const Text('Test Print BT'),
                              ),
                            OutlinedButton.icon(
                              onPressed: _shareFunPrintPreview,
                              icon: const Icon(Icons.share, size: 18),
                              label: const Text('Fun Print / 58mm'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Preview & Test Email',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _testEmailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                decoration: const InputDecoration(
                                  labelText: 'Test email address',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: canEdit ? _sendTestEmail : null,
                              child: const Text('Send Test'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _loadingPreview ? null : _loadPreviewImage,
                          icon: const Icon(Icons.receipt_long, size: 18),
                          label: Text(_loadingPreview
                              ? 'Loading preview...'
                              : 'Show 58mm Preview (${_activeSvc.toUpperCase()})'),
                        ),
                        if (_previewPng != null) ...[
                          const SizedBox(height: 10),
                          Center(
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: cs.outlineVariant),
                              ),
                              child: Image.memory(
                                _previewPng!,
                                width: 240,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: (canEdit && !st.saving) ? _save : null,
                  icon: st.saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save),
                  label: Text(st.saving ? 'Saving...' : 'Save SOA Settings'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
    );
  }
}
