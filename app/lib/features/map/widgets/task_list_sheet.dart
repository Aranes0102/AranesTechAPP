import 'package:material_ui/material_ui.dart';
import '../map_state.dart';

class TaskListSheet extends StatefulWidget {
  const TaskListSheet({
    required this.targets,
    required this.activeFilter,
    required this.onFilterChanged,
    required this.onSelectTarget,
    required this.onNavigateTarget,
    required this.onPinTargetGps,
    required this.canPinGps,
    super.key,
  });

  final List<MapTarget> targets;
  final MapFilter activeFilter;
  final ValueChanged<MapFilter> onFilterChanged;
  final ValueChanged<MapTarget> onSelectTarget;
  final ValueChanged<MapTarget> onNavigateTarget;
  final ValueChanged<MapTarget> onPinTargetGps;
  final bool canPinGps;

  @override
  State<TaskListSheet> createState() => _TaskListSheetState();
}

class _TaskListSheetState extends State<TaskListSheet> {
  final _searchCtrl = TextEditingController();
  late MapFilter _filter;

  @override
  void initState() {
    super.initState();
    _filter = widget.activeFilter;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = widget.targets.where((t) {
      final matchFilter = switch (_filter) {
        MapFilter.all => true,
        MapFilter.harvest => t.kind == MapTargetKind.harvest,
        MapFilter.trabaho => t.kind == MapTargetKind.trabaho,
        MapFilter.billing => t.kind == MapTargetKind.billing,
        MapFilter.unbind => t.kind == MapTargetKind.unbind,
        MapFilter.noGps => !t.hasCoord,
      };
      if (!matchFilter) return false;
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.subtitle.toLowerCase().contains(q);
    }).toList();

    final cs = Theme.of(context).colorScheme;
    final noGpsCount = widget.targets.where((t) => !t.hasCoord).length;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.94,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.outlineVariant,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Hanapin ang vendo, trabaho, o customer...',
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
                      for (final entry in <(MapFilter, String)>[
                        (MapFilter.all, 'All (${widget.targets.length})'),
                        (MapFilter.harvest, 'Harvest'),
                        (MapFilter.trabaho, 'Trabaho'),
                        (MapFilter.billing, 'Billing'),
                        (MapFilter.unbind, 'Unbind'),
                        (MapFilter.noGps, 'No GPS ($noGpsCount)'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(entry.$2),
                            selected: _filter == entry.$1,
                            onSelected: (_) {
                              setState(() => _filter = entry.$1);
                              widget.onFilterChanged(entry.$1);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('Walang task sa filter na ito.'))
                : ListView.separated(
                    controller: scrollCtrl,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final t = filtered[idx];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: _kindColor(t).withValues(alpha: 0.14),
                          child: Icon(_kindIcon(t), color: _kindColor(t), size: 20),
                        ),
                        title: Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [
                            t.kindLabel,
                            if (t.dateLabel.isNotEmpty) t.dateLabel.split('T').first,
                            if (!t.hasCoord) 'No GPS',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          widget.onSelectTarget(t);
                        },
                        trailing: t.hasCoord
                            ? IconButton(
                                tooltip: 'Navigate',
                                icon: const Icon(Icons.navigation_rounded),
                                onPressed: () {
                                  Navigator.pop(context);
                                  widget.onNavigateTarget(t);
                                },
                              )
                            : (widget.canPinGps
                                ? TextButton.icon(
                                    onPressed: () {
                                      Navigator.pop(context);
                                      widget.onPinTargetGps(t);
                                    },
                                    icon: const Icon(Icons.my_location, size: 16),
                                    label: const Text('Pin GPS'),
                                  )
                                : null),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Color _kindColor(MapTarget t) {
    if (t.overdue) return Colors.red.shade700;
    switch (t.kind) {
      case MapTargetKind.harvest:
        return Colors.orange.shade800;
      case MapTargetKind.trabaho:
        return Colors.purple.shade700;
      case MapTargetKind.billing:
        return Colors.teal.shade700;
      case MapTargetKind.unbind:
        return Colors.blueGrey.shade700;
    }
  }

  IconData _kindIcon(MapTarget t) {
    switch (t.kind) {
      case MapTargetKind.harvest:
        return Icons.monetization_on_outlined;
      case MapTargetKind.trabaho:
        return Icons.build_outlined;
      case MapTargetKind.billing:
        return Icons.receipt_long_outlined;
      case MapTargetKind.unbind:
        return Icons.link_off;
    }
  }
}
