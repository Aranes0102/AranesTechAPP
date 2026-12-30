import 'package:material_ui/material_ui.dart';
import '../../../core/models/map_models.dart';
import '../map_state.dart';

enum ScheduleDateBucket { pastDue, today, thisWeek, upcoming }

String effectiveScheduleDateYmd(MapTarget target) {
  if (target.vendo != null) {
    return target.vendo!.nextHarvest.trim().split('T').first;
  }
  return target.dateLabel.trim().split('T').first;
}

ScheduleDateBucket classifyScheduleBucket(
  MapTarget target, {
  String? todayYmd,
}) {
  final today = todayYmd ?? todayManilaYmd();
  final todayDt = DateTime.tryParse(today);
  if (target.vendo != null &&
      target.vendo!.pinStatus(todayYmd: today) == VendoPinStatus.doneToday) {
    return ScheduleDateBucket.upcoming;
  }
  final ymd = effectiveScheduleDateYmd(target);
  final itemDt = DateTime.tryParse(ymd);
  if (itemDt == null || todayDt == null) {
    return target.overdue
        ? ScheduleDateBucket.pastDue
        : ScheduleDateBucket.upcoming;
  }
  final diff = itemDt.difference(todayDt).inDays;
  if (diff < 0) return ScheduleDateBucket.pastDue;
  if (diff == 0) return ScheduleDateBucket.today;
  if (diff <= 7) return ScheduleDateBucket.thisWeek;
  return ScheduleDateBucket.upcoming;
}

Map<ScheduleDateBucket, List<MapTarget>> groupTargetsByScheduleDate(
  List<MapTarget> targets, {
  String? todayYmd,
}) {
  final today = todayYmd ?? todayManilaYmd();
  final grouped = <ScheduleDateBucket, List<MapTarget>>{
    ScheduleDateBucket.pastDue: [],
    ScheduleDateBucket.today: [],
    ScheduleDateBucket.thisWeek: [],
    ScheduleDateBucket.upcoming: [],
  };
  for (final t in targets) {
    grouped[classifyScheduleBucket(t, todayYmd: today)]!.add(t);
  }
  for (final list in grouped.values) {
    list.sort((a, b) {
      final da = effectiveScheduleDateYmd(a);
      final db = effectiveScheduleDateYmd(b);
      if (da.isEmpty && db.isNotEmpty) return 1;
      if (db.isEmpty && da.isNotEmpty) return -1;
      final byDate = da.compareTo(db);
      if (byDate != 0) return byDate;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
  }
  return grouped;
}

class TaskListSheet extends StatefulWidget {
  const TaskListSheet({
    required this.targets,
    required this.activeFilter,
    required this.onFilterChanged,
    required this.onSelectTarget,
    required this.onNavigateTarget,
    required this.onPinTargetGps,
    required this.canPinGps,
    this.onAssignJob,
    this.todayYmd,
    super.key,
  });

  final List<MapTarget> targets;
  final MapFilter activeFilter;
  final ValueChanged<MapFilter> onFilterChanged;
  final ValueChanged<MapTarget> onSelectTarget;
  final ValueChanged<MapTarget> onNavigateTarget;
  final ValueChanged<MapTarget> onPinTargetGps;
  final bool canPinGps;
  final VoidCallback? onAssignJob;
  final String? todayYmd;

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
    final today = widget.todayYmd ?? todayManilaYmd();
    final todayDt = DateTime.tryParse(today);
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

    final grouped = groupTargetsByScheduleDate(filtered, todayYmd: today);
    final sections = <(ScheduleDateBucket, String, Color, List<MapTarget>)>[
      (
        ScheduleDateBucket.pastDue,
        'Past Due',
        Colors.red.shade700,
        grouped[ScheduleDateBucket.pastDue]!,
      ),
      (
        ScheduleDateBucket.today,
        'Today',
        Colors.orange.shade800,
        grouped[ScheduleDateBucket.today]!,
      ),
      (
        ScheduleDateBucket.thisWeek,
        'This Week',
        Colors.blue.shade700,
        grouped[ScheduleDateBucket.thisWeek]!,
      ),
      (
        ScheduleDateBucket.upcoming,
        'Upcoming / Later',
        Colors.blueGrey.shade600,
        grouped[ScheduleDateBucket.upcoming]!,
      ),
    ].where((s) => s.$4.isNotEmpty).toList();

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
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'Hanapin ang vendo, trabaho, o customer...',
                          prefixIcon: Icon(Icons.search),
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    if (widget.onAssignJob != null) ...[
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: widget.onAssignJob,
                        icon: const Icon(Icons.add_task, size: 18),
                        label: const Text('Assign'),
                      ),
                    ],
                  ],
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
                : ListView(
                    controller: scrollCtrl,
                    children: [
                      for (final section in sections) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          color: section.$3.withValues(alpha: 0.12),
                          child: Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: section.$3,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${section.$2} (${section.$4.length})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: section.$3,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final t in section.$4) ...[
                          _buildTaskTile(
                            t,
                            bucket: section.$1,
                            todayDt: todayDt,
                          ),
                          const Divider(height: 1),
                        ],
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskTile(
    MapTarget t, {
    required ScheduleDateBucket bucket,
    required DateTime? todayDt,
  }) {
    final ymd = effectiveScheduleDateYmd(t);
    String? overdueLabel;
    if (bucket == ScheduleDateBucket.pastDue && ymd.isNotEmpty && todayDt != null) {
      final itemDt = DateTime.tryParse(ymd);
      if (itemDt != null) {
        final days = todayDt.difference(itemDt).inDays;
        if (days > 0) overdueLabel = '${days}d overdue';
      }
    }

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: _kindColor(t, bucket).withValues(alpha: 0.14),
        child: Icon(_kindIcon(t), color: _kindColor(t, bucket), size: 20),
      ),
      title: Text(
        t.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Row(
        children: [
          Flexible(
            child: Text(
              [
                t.kindLabel,
                if (ymd.isNotEmpty) ymd,
                if (!t.hasCoord) 'No GPS',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (overdueLabel != null) ...[
            const SizedBox(width: 6),
            Text(
              overdueLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.red.shade700,
              ),
            ),
          ],
        ],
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
  }

  Color _kindColor(MapTarget t, ScheduleDateBucket bucket) {
    if (bucket == ScheduleDateBucket.pastDue || t.overdue) {
      return Colors.red.shade700;
    }
    if (bucket == ScheduleDateBucket.today) {
      return Colors.orange.shade800;
    }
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
