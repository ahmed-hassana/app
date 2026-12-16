import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/local.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'charts.dart';
import 'sheets.dart';
import 'widgets.dart';

class PartiesScreen extends StatefulWidget {
  const PartiesScreen({super.key});
  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);
  final _search = TextEditingController();
  String _sort = 'balance', _filter = 'all';
  bool _desc = true;
  late Future<List<Party>> _fc, _fs;

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _tab.dispose(); _search.dispose(); super.dispose(); }

  void _load() {
    final r = context.read<Session>().repo!;
    _fc = r.parties(PartyKind.customer, search: _search.text, sort: _sort, desc: _desc, filter: _filter);
    _fs = r.parties(PartyKind.supplier, search: _search.text, sort: _sort, desc: _desc, filter: _filter);
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          decoration: BoxDecoration(color: T.ink2.withOpacity(.75),
              border: Border(bottom: BorderSide(color: T.line.withOpacity(.8)))),
          child: Column(children: [
            SizedBox(height: 42, child: TextField(
              controller: _search,
              onChanged: (_) => setState(_load),
              decoration: InputDecoration(
                hintText: 'اسم · كود · هاتف',
                prefixIcon: const Icon(Icons.search_rounded, size: 19),
                suffixIcon: _search.text.isEmpty ? null : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 17),
                  onPressed: () { _search.clear(); setState(_load); }),
                contentPadding: const EdgeInsets.symmetric(vertical: 8)))),
            const SizedBox(height: 9),
            Row(children: [
              Expanded(child: MiniField(label: 'الترتيب',
                child: DropdownBox<String>(value: _sort,
                  items: const [('balance', 'الرصيد'), ('name', 'الاسم'),
                    ('purchases', 'إجمالي التعامل'), ('invoices', 'عدد الفواتير'),
                    ('overdue', 'المتأخرات')],
                  onChanged: (v) => setState(() { _sort = v; _load(); })))),
              const SizedBox(width: 9),
              Expanded(child: MiniField(label: 'الرصيد',
                child: DropdownBox<String>(value: _filter,
                  items: const [('all', 'الكل'), ('debit', 'مدين (عليه)'),
                    ('credit', 'دائن (له)'), ('zero', 'صفر')],
                  onChanged: (v) => setState(() { _filter = v; _load(); })))),
              const SizedBox(width: 8),
              Padding(padding: const EdgeInsets.only(top: 16),
                child: GestureDetector(
                  onTap: () => setState(() { _desc = !_desc; _load(); }),
                  child: Container(width: 40, height: 40,
                    decoration: BoxDecoration(color: T.surface2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: T.line)),
                    child: Icon(_desc ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                        size: 18, color: T.violet)))),
            ]),
          ]),
        ),
        Container(
          color: T.ink2.withOpacity(.5),
          child: TabBar(controller: _tab,
            indicatorColor: T.azure, dividerColor: T.line,
            labelColor: T.text, unselectedLabelColor: T.faint,
            labelStyle: T.ts(13, w: FontWeight.w800),
            tabs: const [Tab(text: 'العملاء'), Tab(text: 'الموردون')])),
        Expanded(child: TabBarView(controller: _tab, children: [
          _list(_fc, PartyKind.customer),
          _list(_fs, PartyKind.supplier),
        ])),
      ]);

  Widget _list(Future<List<Party>> f, PartyKind kind) => RefreshIndicator(
        onRefresh: () async {
          HapticFeedback.mediumImpact();
          setState(_load);
          await f.catchError((_) => <Party>[]);
        },
        color: T.azure, backgroundColor: T.surface2,
        child: FutureBuilder<List<Party>>(
          future: f,
          builder: (ctx, snap) {
            if (snap.connectionState != ConnectionState.done) return const SkeletonList();
            if (snap.hasError) {
              return ErrorView(message: snap.error.toString(), onRetry: () => setState(_load));
            }
            final list = snap.data!;
            if (list.isEmpty) {
              return ListView(children: [const SizedBox(height: 70),
                EmptyView(title: 'لا نتائج', icon: Icons.groups_rounded)]);
            }
            final local = context.watch<LocalStore>();
            final watched = list.where((p) => local.isWatched('${kind.name}:${p.id}')).toList();
            final rest = list.where((p) => !local.isWatched('${kind.name}:${p.id}')).toList();
            final totalBal = list.fold(0.0, (a, b) => a + b.balance);
            final totalOver = list.fold(0.0, (a, b) => a + b.overdueAmount);
            final top = [...list]..sort((a, b) => b.balance.abs().compareTo(a.balance.abs()));

            return ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 110),
              children: [
                Panel(
                  border: T.azure.withOpacity(.32),
                  child: Row(children: [
                    Expanded(child: _s('عدد', '${list.length}', T.text)),
                    Expanded(child: _s(kind == PartyKind.customer ? 'لنا' : 'علينا',
                        compact(totalBal), T.amber)),
                    Expanded(child: _s('متأخر', compact(totalOver), T.coral)),
                  ]),
                ),
                const SizedBox(height: 12),
                Panel(child: Donut(
                  items: top.take(6).where((e) => e.balance.abs() > 0)
                      .map((e) => NamedValue(e.name, e.balance.abs())).toList(),
                  centerLabel: kind == PartyKind.customer ? 'أعلى مديونيات' : 'أعلى مستحقات',
                  centerValue: compact(top.take(6).fold(0.0, (a, b) => a + b.balance.abs())),
                  size: 150)),
                const SizedBox(height: 12),
                Align(alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    onTap: () {
                      final csv = toCsv(
                        ['الكود', 'الاسم', 'الهاتف', 'الرصيد', 'التصنيف', 'عدد الفواتير',
                         'غير مدفوعة', 'متأخرات', 'إجمالي التعامل'],
                        list.map((p) => [p.code, p.name, p.phone, p.balance, p.tier,
                            p.invoiceCount, p.unpaidCount, p.overdueAmount, p.totalPurchases]).toList());
                      copyExport(context, csv,
                          kind == PartyKind.customer ? 'customers.csv' : 'suppliers.csv');
                    },
                    child: const Pill('تصدير CSV', T.mint, icon: Icons.table_view_rounded))),
                if (watched.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const SectionTitle('المتابَعة', hint: 'مثبّتة على جهازك'),
                  for (final p in watched) _card(p, true),
                ],
                const SizedBox(height: 14),
                SectionTitle(kind == PartyKind.customer ? 'كل العملاء' : 'كل الموردين',
                    hint: '${rest.length} سجل'),
                for (final p in rest) _card(p, false),
              ],
            );
          },
        ),
      );

  Widget _s(String k, String v, Color c) => Column(children: [
        Text(k, style: T.ts(9.5, c: T.faint, w: FontWeight.w800)),
        const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown,
            child: Text(v, style: T.ts(15, w: FontWeight.w900, c: c, tabular: true))),
      ]);

  Widget _card(Party p, bool watched) {
    final c = p.balance > 0.009 ? T.coral : (p.balance < -0.009 ? T.mint : T.dim);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Panel(
        onTap: () => openParty(context, p.kind, p.id),
        border: c.withOpacity(.28),
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 36, height: 36, alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [c.withOpacity(.26), c.withOpacity(.07)]),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.withOpacity(.35))),
              child: Icon(p.kind == PartyKind.customer
                  ? Icons.storefront_rounded : Icons.local_shipping_rounded,
                  size: 18, color: c)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: T.ts(13.5, w: FontWeight.w800))),
                if (watched) const Icon(Icons.star_rounded, size: 15, color: T.amber),
              ]),
              const SizedBox(height: 2),
              Text('${p.code}${p.phone.isEmpty ? '' : ' · ${p.phone}'}',
                  style: T.ts(10.5, c: T.faint, w: FontWeight.w600, tabular: true)),
            ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(money0(p.balance.abs(), symbol: false),
                  style: T.ts(15, w: FontWeight.w900, c: c, tabular: true)),
              Text(p.balance > 0.009 ? 'مستحق' : (p.balance < -0.009 ? 'دائن' : 'صفر'),
                  style: T.ts(9.5, c: T.faint, w: FontWeight.w700)),
            ]),
          ]),
          const SizedBox(height: 9),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (p.tier.isNotEmpty) Pill(p.tier, T.violet),
            Pill('${p.invoiceCount} فاتورة', T.dim, icon: Icons.receipt_long_rounded),
            if (p.unpaidCount > 0) Pill('${p.unpaidCount} غير مدفوعة', T.amber),
            if (p.overdueCount > 0)
              Pill('${p.overdueCount} متأخرة', T.coral, icon: Icons.warning_amber_rounded),
            if (p.creditLimit > 0 && p.balance > p.creditLimit)
              const Pill('تجاوز الحد', T.coral, solid: true),
          ]),
        ]),
      ),
    );
  }
}