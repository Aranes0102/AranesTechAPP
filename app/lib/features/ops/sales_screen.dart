import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'sales_controller.dart';

class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(salesControllerProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(salesControllerProvider);
    final ctrl = ref.read(salesControllerProvider.notifier);
    final total = st.activeTotal;
    final rows = st.rankedRows(query: _searchCtrl.text);
    final varRows = st.varianceRows(query: _searchCtrl.text);
    final varTotals = st.varianceTotals();
    final repRows = st.filteredAnalyticsRows(query: _searchCtrl.text);
    final repTotals = st.analyticsTotals(query: _searchCtrl.text);
    final people = st.analytics?.people ?? const [];
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sales & Reports'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: st.loading ? null : ctrl.load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<SalesTab>(
                  segments: const [
                    ButtonSegment(value: SalesTab.coinBoard, label: Text('Coin Board')),
                    ButtonSegment(value: SalesTab.variance, label: Text('Variance')),
                    ButtonSegment(value: SalesTab.reports, label: Text('Reports')),
                  ],
                  selected: {st.tab},
                  onSelectionChanged: (s) => ctrl.setTab(s.first),
                ),
                const SizedBox(height: 10),
                if (st.tab == SalesTab.coinBoard) ...[
                  SegmentedButton<SalesPeriod>(
                    segments: const [
                      ButtonSegment(value: SalesPeriod.today, label: Text('Today')),
                      ButtonSegment(value: SalesPeriod.week, label: Text('7 Days')),
                      ButtonSegment(value: SalesPeriod.month, label: Text('30 Days')),
                    ],
                    selected: {st.period},
                    onSelectionChanged: (s) => ctrl.setPeriod(s.first),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              switch (st.period) {
                                SalesPeriod.today => 'TODAY TOTAL',
                                SalesPeriod.week => '7 DAYS TOTAL',
                                SalesPeriod.month => '30 DAYS TOTAL',
                              },
                              style: tt.labelSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                            Text(
                              '₱${total.amount.toStringAsFixed(0)}',
                              style: tt.headlineMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${total.count} drops',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                            Text(
                              '${rows.length} vendos',
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onPrimaryContainer.withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ] else if (st.tab == SalesTab.variance) ...[
                  Row(
                    children: [
                      Expanded(
                        child: _VarianceStatCard(
                          label: 'TOTAL SHORT',
                          value: '-₱${varTotals.totalShort.abs().toStringAsFixed(0)}',
                          color: Colors.red.shade700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _VarianceStatCard(
                          label: 'TOTAL OVER',
                          value: '+₱${varTotals.totalOver.toStringAsFixed(0)}',
                          color: Colors.green.shade700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _VarianceStatCard(
                          label: 'NET',
                          value:
                              '${varTotals.net < 0 ? '-' : '+'}₱${varTotals.net.abs().toStringAsFixed(0)}',
                          color: varTotals.net < 0
                              ? Colors.red.shade700
                              : Colors.green.shade700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: st.varianceFilter == VarianceFilter.all,
                        onSelected: (_) => ctrl.setVarianceFilter(VarianceFilter.all),
                      ),
                      ChoiceChip(
                        label: const Text('Short Only'),
                        selected: st.varianceFilter == VarianceFilter.shortOnly,
                        onSelected: (_) =>
                            ctrl.setVarianceFilter(VarianceFilter.shortOnly),
                      ),
                      ChoiceChip(
                        label: const Text('Over Only'),
                        selected: st.varianceFilter == VarianceFilter.overOnly,
                        onSelected: (_) =>
                            ctrl.setVarianceFilter(VarianceFilter.overOnly),
                      ),
                    ],
                  ),
                ] else ...[
                  SegmentedButton<ReportPeriod>(
                    segments: const [
                      ButtonSegment(value: ReportPeriod.today, label: Text('Today')),
                      ButtonSegment(value: ReportPeriod.week, label: Text('7d')),
                      ButtonSegment(value: ReportPeriod.month, label: Text('30d')),
                      ButtonSegment(value: ReportPeriod.all, label: Text('All')),
                    ],
                    selected: {st.reportPeriod},
                    onSelectionChanged: (s) => ctrl.setReportPeriod(s.first),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _ReportKpiCard(
                        label: 'GROSS',
                        value: '₱${repTotals.gross.toStringAsFixed(0)}',
                        sub: '${repTotals.count} txns',
                        color: cs.primary,
                      ),
                      _ReportKpiCard(
                        label: 'NET',
                        value: '₱${repTotals.net.toStringAsFixed(0)}',
                        sub: 'after payout',
                        color: Colors.teal.shade700,
                      ),
                      _ReportKpiCard(
                        label: 'CASH PAY',
                        value: '₱${repTotals.cashPay.toStringAsFixed(0)}',
                        sub: 'in hand',
                        color: Colors.indigo.shade700,
                      ),
                      _ReportKpiCard(
                        label: 'GCASH/ONLINE',
                        value: '₱${repTotals.gcashPay.toStringAsFixed(0)}',
                        sub: 'digital',
                        color: Colors.blue.shade700,
                      ),
                      _ReportKpiCard(
                        label: 'HARVEST',
                        value: '₱${repTotals.harvest.toStringAsFixed(0)}',
                        sub: 'vendo coins',
                        color: Colors.orange.shade800,
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: switch (st.tab) {
                      SalesTab.coinBoard => 'Hanapin ang vendo o router...',
                      SalesTab.variance => 'Hanapin ang vendo, router, o collector...',
                      SalesTab.reports => 'Hanapin customer, collector, site, o method...',
                    },
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: st.loading && st.snapshot == null && st.vendos.isEmpty && st.analytics == null
                ? const Center(child: CircularProgressIndicator())
                : st.tab == SalesTab.coinBoard
                    ? (rows.isEmpty
                        ? Center(
                            child: Text(
                              st.error ?? 'Walang coin sales record.',
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: ctrl.load,
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                              itemCount: rows.length,
                              itemBuilder: (_, idx) {
                                final r = rows[idx];
                                final b = st.bucketFor(r);
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      child: Text(
                                        '${idx + 1}',
                                        style: const TextStyle(fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    title: Text(
                                      r.vendoName.isNotEmpty ? r.vendoName : r.routerLabel,
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Text(
                                      '${r.routerLabel} · Today ₱${r.today.amount.toStringAsFixed(0)} · 7d ₱${r.week.amount.toStringAsFixed(0)} · 30d ₱${r.month.amount.toStringAsFixed(0)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '₱${b.amount.toStringAsFixed(0)}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                        Text(
                                          '${b.count} drops',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ))
                    : st.tab == SalesTab.variance
                        ? (varRows.isEmpty
                            ? Center(
                                child: Text(
                                  'Walang harvest variance record.',
                                  style: TextStyle(color: cs.onSurfaceVariant),
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: ctrl.load,
                                child: ListView.builder(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                                  itemCount: varRows.length,
                                  itemBuilder: (_, idx) {
                                    final vr = varRows[idx];
                                    final rec = vr.record;
                                    final diff = rec.effectiveDiff;
                                    final color = rec.isShort
                                        ? Colors.red.shade700
                                        : (rec.isOver
                                            ? Colors.green.shade700
                                            : cs.onSurfaceVariant);
                                    return Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: ListTile(
                                        title: Text(
                                          vr.vendoName,
                                          style: const TextStyle(fontWeight: FontWeight.bold),
                                        ),
                                        subtitle: Text(
                                          '${vr.routerLabel} · ${rec.at}${rec.by.isNotEmpty ? ' · ${rec.by}' : ''}\n'
                                          'System: ₱${rec.systemCoins!.toStringAsFixed(0)} · Actual: ₱${rec.gross.toStringAsFixed(0)}',
                                        ),
                                        isThreeLine: true,
                                        trailing: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: color.withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            rec.isShort
                                                ? '-₱${diff.abs().toStringAsFixed(0)}'
                                                : (rec.isOver
                                                    ? '+₱${diff.toStringAsFixed(0)}'
                                                    : 'Exact'),
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              color: color,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ))
                        : RefreshIndicator(
                            onRefresh: ctrl.load,
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                              children: [
                                if (people.isNotEmpty) ...[
                                  Text(
                                    'Cash on Hand',
                                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  for (final p in people)
                                    Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: ListTile(
                                        leading: CircleAvatar(
                                          child: Text(
                                            p.who.isNotEmpty ? p.who[0].toUpperCase() : '?',
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        title: Text(
                                          p.who,
                                          style: const TextStyle(fontWeight: FontWeight.bold),
                                        ),
                                        subtitle: Text(
                                          'Harvest ₱${p.harvest.toStringAsFixed(0)} · Cash ₱${p.cashPay.toStringAsFixed(0)} · Remitted ₱${p.remitted.toStringAsFixed(0)}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        trailing: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              '₱${p.onHand.toStringAsFixed(0)}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                                color: p.onHand > 0
                                                    ? Colors.orange.shade800
                                                    : Colors.green.shade700,
                                              ),
                                            ),
                                            const Text('on hand', style: TextStyle(fontSize: 10)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 10),
                                ],
                                Text(
                                  'Transactions (${repRows.length})',
                                  style: tt.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                if (repRows.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 28),
                                    child: Center(
                                      child: Text(
                                        st.analytics == null
                                            ? 'Hindi ma-load ang collection reports.'
                                            : 'Walang transaction sa period na ito.',
                                        style: TextStyle(color: cs.onSurfaceVariant),
                                      ),
                                    ),
                                  )
                                else
                                  for (final r in repRows)
                                    Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: ListTile(
                                        title: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                r.customer,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: (r.isHarvest
                                                        ? Colors.orange.shade800
                                                        : cs.primary)
                                                    .withValues(alpha: 0.14),
                                                borderRadius: BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                r.isHarvest ? 'HARVEST' : r.method.toUpperCase(),
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.w800,
                                                  color: r.isHarvest
                                                      ? Colors.orange.shade800
                                                      : cs.primary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        subtitle: Text(
                                          [
                                            r.at,
                                            if (r.by.isNotEmpty) r.by,
                                            if (r.routerLabel.isNotEmpty) r.routerLabel,
                                            if (r.note.isNotEmpty) r.note,
                                          ].join(' · '),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        trailing: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              '₱${r.gross.toStringAsFixed(0)}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                              ),
                                            ),
                                            if (r.payout > 0)
                                              Text(
                                                'Net ₱${r.net.toStringAsFixed(0)}',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: cs.onSurfaceVariant,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                              ],
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _VarianceStatCard extends StatelessWidget {
  const _VarianceStatCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _ReportKpiCard extends StatelessWidget {
  const _ReportKpiCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  final String label;
  final String value;
  final String sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 108,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            sub,
            style: TextStyle(
              fontSize: 10,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
