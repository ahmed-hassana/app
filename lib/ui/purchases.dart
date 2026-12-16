import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/models.dart';
import '../core/ops_models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'widgets.dart';

class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});
  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  final _q = PurchaseQuery();
  final _search = TextEditingController();
  late Future<Page<Purchase>> _f;

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _search.dispose(); super.dispose(); }

  void _load() { _f = context.read<Session>().ops!.purchases(_q); }
  void _apply(void Function() c) => setState(() { c(); _q.page = 1; _load(); });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('🛒 فواتير الشراء'),
          backgroundColor: T.ink.withOpacity(.82)),
      body: Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          decoration: BoxDecoration(color: T.ink2.withOpacity(.75),
              border: Border(bottom: BorderSide(color: T.line.withOpacity(.8)))),
          child: Column(children: [
            SizedBox(height: 42, child: TextField(
              controller: _search,
              onChanged: (v) => _apply(() => _q.search = v),
              decoration: InputDecoration(
                hintText: 'رقم الفاتورة · أمر الشراء · المورد',
                prefixIcon: const Icon(Icons.search_rounded, size: 19),
                suffixIcon: _q.search.isEmpty ? null : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 17),
                  onPressed: () { _search.clear(); _apply(() => _q.search = ''); }),
                contentPadding: const EdgeInsets.symmetric(vertical: 8)))),
            const SizedBox(height: 9),
            ChipRow(value: _q.status, color: T.violet,
              onChanged: (v) => _apply(() => _q.status = v),
              options: const [('all', 'الكل'), ('pending', 'بانتظار الاستلام'),
                ('partial', 'جزئية'), ('completed', 'مكتملة'),
                ('unpaid', 'غير مدفوعة'), ('paid', 'مدفوعة')]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: MiniField(label: 'الترتيب',
                child: DropdownBox<String>(value: _q.sort, height: 36,
                  items: const [('date', 'التاريخ'), ('total', 'الإجمالي'),
                    ('remaining', 'المتبقي'), ('supplier', 'المورد'), ('number', 'الرقم')],
                  onChanged: (v) => _apply(() => _q.sort = v)))),
              const SizedBox(width: 8),
              Padding(padding: const EdgeInsets.only(top: 16),
                child: GestureDetector(
                  onTap: () => _apply(() => _q.desc = !_q.desc),
                  child: Container(width: 40, height: 36,
                    decoration: BoxDecoration(color: T.surface2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: T.line)),
                    child: Icon(_q.desc ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                        size: 18, color: T.violet)))),
            ]),
          ]),
        ),
        Expanded(child: RefreshIndicator(
          onRefresh: () async {
            HapticFeedback.mediumImpact(); setState(_load);
            await _f.catchError((_) => Page<Purchase>([], 0, 1, 25));
          },
          color: T.violet, backgroundColor: T.surface2,
          child: FutureBuilder<Page<Purchase>>(
            future: _f,
            builder: (ctx, s) {
              if (s.connectionState != ConnectionState.done) return const SkeletonList();
              if (s.hasError) {
                return ErrorView(message: s.error.toString(), onRetry: () => setState(_load));
              }
              final p = s.data!;
              if (p.items.isEmpty) {
                return ListView(children: const [SizedBox(height: 70),
                  EmptyView(title: 'لا فواتير شراء مطابقة', icon: Icons.shopping_cart_outlined)]);
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
                children: [
                  Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: T.violet.withOpacity(.35),
                    child: Row(children: [
                      Expanded(child: _s('فواتير', '${p.total}', T.text)),
                      Expanded(child: _s('الإجمالي', compact(p.sums['total'] ?? 0), T.violet)),
                      Expanded(child: _s('مدفوع', compact(p.sums['paid'] ?? 0), T.mint)),
                      Expanded(child: _s('متبقي', compact(p.sums['remaining'] ?? 0), T.coral)),
                    ])),
                  const SizedBox(height: 12),
                  for (final pu in p.items) _card(pu),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: OutlinedButton.icon(
                      onPressed: p.page <= 1 ? null : () => _apply(() => _q.page--),
                      icon: const Icon(Icons.chevron_right_rounded, size: 18),
                      label: const Text('السابق'))),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text('${p.page} / ${p.pages}',
                          style: T.ts(12.5, w: FontWeight.w800, tabular: true))),
                    Expanded(child: OutlinedButton.icon(
                      onPressed: p.page >= p.pages ? null : () => _apply(() => _q.page++),
                      icon: const Icon(Icons.chevron_left_rounded, size: 18),
                      label: const Text('التالي'))),
                  ]),
                ],
              );
            },
          ),
        )),
      ]),
    );
  }

  Widget _s(String k, String v, Color c) => Column(children: [
        Text(k, style: T.ts(9.5, c: T.faint, w: FontWeight.w800)),
        const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown,
            child: Text(v, style: T.ts(14, w: FontWeight.w900, c: c, tabular: true))),
      ]);

  Widget _card(Purchase p) {
    final c = p.isCancelled ? T.faint : (p.isPaid ? T.mint : T.violet);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        onTap: () => _detail(p.id),
        border: c.withOpacity(.3),
        padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 34, height: 34, alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [c.withOpacity(.28), c.withOpacity(.08)]),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: c.withOpacity(.35))),
              child: Icon(p.received ? Icons.inventory_rounded : Icons.local_shipping_rounded,
                  size: 17, color: c)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.supplierName, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: T.ts(13.5, w: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('${p.number} · ${dateShort(p.date)}',
                  style: T.ts(10.5, c: T.faint, w: FontWeight.w600, tabular: true)),
            ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(money0(p.total, symbol: false),
                  style: T.ts(15, w: FontWeight.w900, tabular: true)),
              Text('ج.م', style: T.ts(9.5, c: T.faint, w: FontWeight.w700)),
            ]),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Text('الاستلام', style: T.ts(9.5, c: T.faint, w: FontWeight.w800)),
            const Spacer(),
            Text('${qty(p.receivedQty)} / ${qty(p.orderedQty)}',
                style: T.ts(10, c: T.dim, w: FontWeight.w800, tabular: true)),
          ]),
          const SizedBox(height: 5),
          ClipRRect(borderRadius: BorderRadius.circular(5),
            child: Stack(children: [
              Container(height: 5, color: T.line.withOpacity(.55)),
              FractionallySizedBox(widthFactor: p.receiveRatio,
                child: Container(height: 5,
                  decoration: const BoxDecoration(gradient: LinearGradient(
                      colors: [T.cyan, T.mint])))),
            ])),
          const SizedBox(height: 9),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Pill(p.statusLabel, p.received ? T.mint : T.amber),
            if (!p.isPaid) Pill('متبقي ${compact(p.remaining)}', T.coral)
            else const Pill('مدفوعة', T.mint, icon: Icons.check_circle_rounded),
            Pill('${p.itemCount} صنف', T.dim),
            if (p.poNumber.isNotEmpty) Pill(p.poNumber, T.violet, icon: Icons.tag_rounded),
          ]),
        ]),
      ),
    );
  }

  Future<void> _detail(int id) async {
    final ops = context.read<Session>().ops!;
    await sheet<void>(context, title: 'تفاصيل فاتورة الشراء',
      child: FutureBuilder<PurchaseDetail>(
        future: ops.purchase(id),
        builder: (ctx, s) {
          if (s.connectionState != ConnectionState.done) return const LoadingView();
          if (s.hasError) {
            return ErrorView(message: s.error.toString(), onRetry: () => Navigator.pop(ctx));
          }
          final d = s.data!;
          final p = d.purchase;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 26), children: [
            Panel(
              gradient: LinearGradient(colors: [T.violet.withOpacity(.22), T.surface2],
                  begin: Alignment.topRight, end: Alignment.bottomLeft),
              border: T.violet.withOpacity(.45),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(p.number, style: T.ts(19, w: FontWeight.w900, tabular: true)),
                const SizedBox(height: 3),
                Text(p.supplierName, style: T.ts(13.5, c: T.dim, w: FontWeight.w700)),
                if (p.supplierPhone.isNotEmpty)
                  Text(p.supplierPhone, style: T.ts(11.5, c: T.faint, tabular: true)),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: _kv('الإجمالي', money(p.total), T.text)),
                  Expanded(child: _kv('المدفوع', money(p.paid), T.mint)),
                  Expanded(child: _kv('المتبقي', money(p.remaining),
                      p.isPaid ? T.dim : T.coral)),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 7, runSpacing: 7, children: [
                  Pill(p.statusLabel, p.received ? T.mint : T.amber),
                  Pill('تاريخ ${dateNum(p.date)}', T.dim, icon: Icons.event_rounded),
                  if (p.due != null)
                    Pill('استحقاق ${dateNum(p.due)}', T.amber, icon: Icons.alarm_rounded),
                  if (p.poNumber.isNotEmpty)
                    Pill(p.poNumber, T.violet, icon: Icons.tag_rounded),
                ]),
              ]),
            ),
            const SizedBox(height: 16),
            SectionTitle('الأصناف', hint: '${d.lines.length} صنف · مرتّب حسب الاستلام'),
            Panel(padding: const EdgeInsets.all(4), child: Column(children: [
              for (var i = 0; i < d.lines.length; i++) ...[
                if (i > 0) Divider(height: 1, color: T.line.withOpacity(.55)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Container(width: 24, height: 24, alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: T.chart[i % T.chart.length].withOpacity(.16),
                          borderRadius: BorderRadius.circular(7)),
                        child: Text('${i + 1}', style: T.ts(10, w: FontWeight.w900,
                            c: T.chart[i % T.chart.length]))),
                      const SizedBox(width: 10),
                      Expanded(child: Text(d.lines[i].name,
                          style: T.ts(12.5, w: FontWeight.w700))),
                      Text(money0(d.lines[i].total, symbol: false),
                          style: T.ts(13, w: FontWeight.w800, tabular: true)),
                    ]),
                    const SizedBox(height: 6),
                    Text('مطلوب ${qty(d.lines[i].ordered)} ${d.lines[i].unit} · '
                        'مستلم ${qty(d.lines[i].received)} · '
                        'متبقي ${qty(d.lines[i].pending)} · '
                        'سعر ${money(d.lines[i].price, symbol: false)}',
                        style: T.ts(10.5, c: T.faint, w: FontWeight.w600, tabular: true)),
                    const SizedBox(height: 6),
                    ClipRRect(borderRadius: BorderRadius.circular(4),
                      child: Stack(children: [
                        Container(height: 4, color: T.line.withOpacity(.5)),
                        FractionallySizedBox(
                          widthFactor: d.lines[i].ordered <= 0 ? 0
                              : (d.lines[i].received / d.lines[i].ordered).clamp(0.0, 1.0),
                          child: Container(height: 4,
                            decoration: const BoxDecoration(gradient: LinearGradient(
                                colors: [T.cyan, T.mint])))),
                      ])),
                  ]),
                ),
              ],
            ])),
            if (d.payments.isNotEmpty) ...[
              const SizedBox(height: 16),
              SectionTitle('الدفعات', hint: '${d.payments.length} حركة'),
              Panel(padding: const EdgeInsets.all(4), child: Column(children: [
                for (var i = 0; i < d.payments.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: T.line.withOpacity(.5)),
                  ListTile(dense: true,
                    leading: const Icon(Icons.payments_rounded, color: T.coral, size: 19),
                    title: Text(money(d.payments[i].amount.abs()),
                        style: T.ts(13, w: FontWeight.w800, c: T.coral, tabular: true)),
                    subtitle: Text(d.payments[i].description,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
                    trailing: Text(dateTimeShort(d.payments[i].date),
                        style: T.ts(10.5, c: T.dim, w: FontWeight.w700))),
                ],
              ])),
            ],
            if (d.notes.isNotEmpty) ...[
              const SizedBox(height: 14),
              const SectionTitle('ملاحظات'),
              Panel(child: Text(d.notes, style: T.ts(12.5, c: T.dim, w: FontWeight.w600))),
            ],
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () {
                final csv = toCsv(
                  ['رقم الفاتورة', 'المورد', 'التاريخ', 'الصنف', 'مطلوب', 'مستلم', 'السعر', 'الإجمالي'],
                  d.lines.map((l) => [p.number, p.supplierName, dateNum(p.date),
                      l.name, l.ordered, l.received, l.price, l.total]).toList());
                copyExport(context, csv, '${p.number}.csv');
              },
              icon: const Icon(Icons.table_view_rounded, size: 18),
              label: const Text('تصدير أصناف الفاتورة CSV')),
          ]);
        },
      ));
  }

  Widget _kv(String k, String v, Color c) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(k, style: T.ts(10, c: T.faint, w: FontWeight.w800)),
          const SizedBox(height: 3),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
              child: Text(v, style: T.ts(14.5, w: FontWeight.w900, c: c, tabular: true))),
        ],
      );
}