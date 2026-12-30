import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/isp_api.dart';
import '../../core/models/map_models.dart';
import '../../core/models/ops_models.dart';
import '../auth/auth_controller.dart';
import 'staff_pay_controller.dart';

Future<bool?> showAssignJobSheet(
  BuildContext context,
  WidgetRef ref, {
  String? initialUnit,
  List<String> fallbackStaff = const [],
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AssignJobSheetBody(
      initialUnit: initialUnit,
      fallbackStaff: fallbackStaff,
    ),
  );
}

class _AssignJobSheetBody extends ConsumerStatefulWidget {
  const _AssignJobSheetBody({
    this.initialUnit,
    this.fallbackStaff = const [],
  });

  final String? initialUnit;
  final List<String> fallbackStaff;

  @override
  ConsumerState<_AssignJobSheetBody> createState() =>
      _AssignJobSheetBodyState();
}

class _AssignJobSheetBodyState extends ConsumerState<_AssignJobSheetBody> {
  final _unitCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  List<StaffMember> _staffList = const [];
  String? _selectedStaff;
  String _kind = 'install';
  String _dateYmd = todayManilaYmd();
  bool _markDoneNow = false;
  bool _loadingStaff = false;
  bool _saving = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    if (widget.initialUnit != null && widget.initialUnit!.trim().isNotEmpty) {
      _unitCtrl.text = widget.initialUnit!.trim();
    }
    Future.microtask(_loadStaff);
  }

  @override
  void dispose() {
    _unitCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadStaff() async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    if (!user.isAdmin) {
      setState(() {
        _staffList = [
          StaffMember(
            id: user.username,
            username: user.username,
            fullName: user.fullName,
          ),
        ];
        _selectedStaff = user.username;
      });
      return;
    }

    setState(() => _loadingStaff = true);
    List<StaffMember> list = const [];
    try {
      list = await ref.read(ispApiProvider).getStaffList();
    } catch (_) {
      // Fallback below when offline or unmocked.
    }
    final active = list.where((s) => s.status != 'disabled').toList();
    final merged = <StaffMember>[...active];
    for (final name in widget.fallbackStaff) {
      if (name.trim().isNotEmpty && !merged.any((s) => s.username == name)) {
        merged.add(StaffMember(id: name, username: name));
      }
    }
    if (!mounted) return;
    setState(() {
      _staffList = merged;
      _selectedStaff = merged.isNotEmpty ? merged.first.username : null;
      _loadingStaff = false;
    });
  }

  Future<void> _pickDate() async {
    final parsed = DateTime.tryParse(_dateYmd) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: parsed,
      firstDate: DateTime(2025),
      lastDate: DateTime(2032),
    );
    if (picked == null || !mounted) return;
    final y = picked.year.toString().padLeft(4, '0');
    final m = picked.month.toString().padLeft(2, '0');
    final d = picked.day.toString().padLeft(2, '0');
    setState(() => _dateYmd = '$y-$m-$d');
  }

  Future<void> _submit() async {
    final unit = _unitCtrl.text.trim();
    final user = ref.read(currentUserProvider);
    final staff = _selectedStaff ?? (user?.username ?? '');
    if (unit.isEmpty) {
      setState(() => _err = 'Ilagay ang unit o customer name.');
      return;
    }
    if (staff.isEmpty) {
      setState(() => _err = 'Pumili ng staff.');
      return;
    }
    setState(() {
      _saving = true;
      _err = null;
    });
    try {
      await ref.read(ispApiProvider).createStaffJob(
            staff: staff,
            kind: _kind,
            unit: unit,
            note: _noteCtrl.text.trim(),
            at: _dateYmd,
            done: user?.isAdmin == true && _markDoneNow,
          );
      // Best-effort refresh of StaffPay screen state if active.
      ref.read(staffPayControllerProvider.notifier).load().catchError((_) {});
      if (mounted) Navigator.pop(context, true);
    } on IspApiException catch (e) {
      if (mounted) setState(() => _err = e.message);
    } catch (_) {
      if (mounted) setState(() => _err = 'Hindi ma-save ang trabaho.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final cs = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              user?.isAdmin == true ? 'Assign Job / Dispatch Staff' : 'Add Field Job',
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
            if (user?.isAdmin == true) ...[
              if (_loadingStaff)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: LinearProgressIndicator(),
                ),
              if (_staffList.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: _staffList.any((s) => s.username == _selectedStaff)
                      ? _selectedStaff
                      : _staffList.first.username,
                  decoration: const InputDecoration(
                    labelText: 'Assign to Staff',
                    prefixIcon: Icon(Icons.engineering_outlined),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _staffList
                      .map((s) => DropdownMenuItem(
                            value: s.username,
                            child: Text(s.displayName),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedStaff = v);
                  },
                )
              else if (!_loadingStaff)
                Text(
                  'Walang active staff account na nahanap.',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                ),
              const SizedBox(height: 10),
            ],
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(
                labelText: 'Type',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: const [
                DropdownMenuItem(value: 'install', child: Text('Install')),
                DropdownMenuItem(value: 'repair', child: Text('Repair')),
                DropdownMenuItem(value: 'backjob', child: Text('Backjob')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _kind = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _unitCtrl,
              decoration: const InputDecoration(
                labelText: 'Unit / Customer *',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today, size: 18),
              label: Text('Schedule Date: $_dateYmd'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes / Instructions (optional)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (user?.isAdmin == true) ...[
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mark as Done immediately'),
                subtitle: const Text(
                  'Diretso sa sahod — hindi na lalabas sa pending schedule.',
                ),
                value: _markDoneNow,
                onChanged: (v) => setState(() => _markDoneNow = v),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              label: Text(_saving ? 'Saving...' : 'Save Job'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
