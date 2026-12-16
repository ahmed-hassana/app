import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'charts.dart';
import 'sheets.dart';
import 'widgets.dart';

class CollectionsScreen extends StatefulWidget {
  const CollectionsScreen({super.key});
  @override
  State<CollectionsScreen> createState() => _CollectionsScreenState();
}

class _CollectionsScreenState extends State<CollectionsScreen> {
  String _bucket = 'overdue';
  late Future<Page<Invoice>> _f;
  final _search = TextEditingController();

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _search.dispose(); super.dispose(); }

  void _load() {
    final q = InvoiceQuery()
      ..due = _bucket
      ..status = 'unpaid'
      ..sort = 'due'
      ..desc = false
      ..perPage = 100
      ..search = _search.text;
    _f = context.read<Session>().repo!.invoices(q);
  }

  @override
  Widget build(BuildContext context) {
    final today = dayOnly(DateTime.now());
    return Column(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        decoration: BoxDecoration(color: T.ink2.withOpacity(.75),
            border: Border(bottom: BorderSide(color: T.line.withOpacity(.8)))),
        child: Column(children: [
          SizedBox(height: 42, child: TextField(
            controller: _search,
            onChanged: (_) => setState(_load),
            decoration: InputDecoration(
              hintText: 'ابحث باسم العميل أو رقم الفاتورة',
              prefixIcon: const Icon(Icons.search_rounded, size: 19),
              suffixIcon: _search.text.isEmpty ? null : IconButton(
                icon: const Icon(Icons.close_rounded, size: 17),
                onPressed: () { _search.clear(); setState(_load); }),
              contentPadding: const EdgeInsets.symmetric(vertical: 8)))),
          const SizedBox(height: 9),
          ChipRow(value: _bucket, color: T.coral,
            onChanged: (v) => setState(() { _bucket = v; _load(); }),
            options: const [
              ('overdue', 'متأخرة'), ('today', 'اليوم'), ('tomorrow', 'غداً'),
              ('week', 'هذا الأسبوع'), ('month', 'هذا الشهر'), ('all', 'كل المستحقات'),
            ]),
        ]),
      ),
      Expanded(child: RefreshIndicator(
        onRefresh: () async {
          HapticFeedback.mediumImpact();
          setState(_load);
          await _f.catchError((_) => Page<Invoice>([], 0, 1, 100));
        },
        color: T.coral, backgroundColor: T.surface2,
        child: FutureBuilder<Page<Invoice>>(
          future: _f,
          builder: (ctx, snap) {
            if (snap.connectionState != ConnectionState.done) return const SkeletonList();
            if (snap.hasError) {
              return ErrorView(message: snap.error.toString(), onRetry: () => setState(_load));
            }
            final p = snap.data!;
            final total = p.sums['remaining'] ?? 0;
            if (p.items.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 70),
                EmptyView(title: 'مفيش مستحقات هنا', hint: 'كل الفواتير في هذه الفترة مسددة.',
                    icon: Icons.verified_rounded),
              ]);
            }

            // تجميع حسب العميل
            final byCustomer = <String, List<Invoice>>{};
            for (final i in p.items) {
              byCustomer.putIfAbsent(i.customerName, () => []).add(i);
            }
            final groups = byCustomer.entries.toList()
              ..sort((a, b) => b.value.fold(0.0, (x, y) => x + y.remaining)
                  .compareTo(a.value.fold(0.0, (x, y) => x + y.remaining)));

            // شرائح التقادم
            final buckets = <String, double>{
              '1-30 يوم': 0, '31-60 يوم': 0, '61-90 يوم': 0, 'أكثر من 90': 0,
            };
            for (final i in p.items) {
              final d = i.overdueDays(today);
              if (d <= 0) continue;
              if (d <= 30) buckets['1-30 يوم'] = buckets['1-30 يوم']! + i.remaining;
              else if (d <= 60) buckets['31-60 يوم'] = buckets['31-60 يوم']! + i.remaining;
              else if (d <= 90) buckets['61-90 يوم'] = buckets['61-90 يوم']! + i.remaining;
              else buckets['أكثر من 90'] = buckets['أكثر من 90']! + i.remaining;
            }
            final aging = buckets.entries
                .where((e) => e.value > 0)
                .map((e) => NamedValue(e.key, e.value)).toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 110),
              children: [
                Panel(
                  gradient: LinearGradient(colors: [
                    T.coral.withOpacity(.24), T.surface2],
                    begin: Alignment.topRight, end: Alignment.bottomLeft),
                  border: T.coral.withOpacity(.45),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('إجمالي المطلوب تحصيله',
                        style: T.ts(11, c: T.dim, w: FontWeight.w800)),
                    const SizedBox(height: 4),
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
                      child: Text(money(total),
                          style: T.ts(29, w: FontWeight.w900, c: T.coral, tabular: true))),
                    const SizedBox(height: 10),
                    Wrap(spacing: 7, runSpacing: 7, children: [
                      Pill('${p.total} فاتورة', T.dim, icon: Icons.receipt_long_rounded),
                      Pill('${byCustomer.length} عميل', T.violet, icon: Icons.groups_rounded),
                      Pill('متوسط ${compact(total / p.total)}', T.amber,
                          icon: Icons.balance_rounded),
                    ]),
                  ]),
                ),
                if (aging.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  SectionTitle('تقادم الديون', hint: 'كل ما زادت المدة زادت المخاطرة'),
                  Panel(child: Donut(items: aging, centerLabel: 'متأخر',
                      centerValue: compact(aging.fold(0.0, (a, b) => a + b.value)))),
                ],
                const SizedBox(height: 16),
                SectionTitle('حسب العميل', hint: 'الأعلى مستحقات أولاً',
                  action: TextButton.icon(
                    onPressed: () {
                      final csv = toCsv(
                        ['العميل', 'رقم الفاتورة', 'التاريخ', 'الاستحقاق', 'أيام التأخير',
                         'الإجمالي', 'المدفوع', 'المتبقي'],
                        p.items.map((i) => [i.customerName, i.number, dateNum(i.date),
                            dateNum(i.due), i.overdueDays(today), i.total, i.paid, i.remaining]).toList());
                      copyExport(context, csv, 'collections.csv');
                    },
                    icon: const Icon(Icons.table_view_rounded, size: 16),
                    label: const Text('تصدير'))),
                for (final g in groups) ...[
                  Panel(
                    padding: const EdgeInsets.fromLTRB(13, 12, 13, 10),
                    border: T.line,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        const Icon(Icons.storefront_rounded, size: 17, color: T.azure),
                        const SizedBox(width: 8),
                        Expanded(child: Text(g.key,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: T.ts(13.5, w: FontWeight.w800))),
                        Text(money0(g.value.fold(0.0, (a, b) => a + b.remaining)),
                            style: T.ts(14, w: FontWeight.w900, c: T.coral, tabular: true)),
                      ]),
                      const SizedBox(height: 4),
                      Text('${g.value.length} فاتورة · ${g.value.first.customerPhone}',
                          style: T.ts(10.5, c: T.faint, w: FontWeight.w600, tabular: true)),
                      const SizedBox(height: 9),
                      for (final inv in g.value.take(6))
                        InkWell(
                          onTap: () => openInvoice(context, inv.id),
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(children: [
                              Expanded(child: Text(inv.number,
                                  style: T.ts(11.5, w: FontWeight.w700, tabular: true))),
                              StatusPill(inv, today),
                              const SizedBox(width: 8),
                              Text(money0(inv.remaining, symbol: false),
                                  style: T.ts(12, w: FontWeight.w800, tabular: true)),
                              const Icon(Icons.chevron_left_rounded, size: 16, color: T.faint),
                            ]),
                          ),
                        ),
                      if (g.value.length > 6)
                        Align(alignment: Alignment.centerLeft,
                          child: Text('+${g.value.length - 6} فاتورة أخرى',
                              style: T.ts(10.5, c: T.faint, w: FontWeight.w700))),
                    ]),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            );
          },
        ),
      )),
    ]);
  }
}