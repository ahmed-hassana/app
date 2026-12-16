import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/models.dart';
import '../core/ops_models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'charts.dart';
import 'widgets.dart';

const _arMonths = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
];

class TreasuryScreen extends StatefulWidget {
  const TreasuryScreen({super.key});
  @override
  State<TreasuryScreen> createState() => _TreasuryScreenState();
}

class _TreasuryScreenState extends State<TreasuryScreen> {
  bool _monthly = false;
  DateTime _day = dayOnly(DateTime.now());
  int _y = DateTime.now().year, _m = DateTime.now().month;
  String _party = 'all', _type = 'all';
  late Future<DayBook> _df;
  late Future<MonthBook> _mf;

  @override
  void initState() { super.initState(); _load(); }

  void _load() {
    final ops = context.read<Session>().ops!;
    _df = ops.dayBook(_day, partyType: _party, type: _type);
    _mf = ops.monthBook(_y, _m);
  }

  void _shift(int dir) {
    setState(() {
      if (_monthly) {
        var m = _m + dir, y = _y;
        if (m > 12) { m = 1; y++; }
        if (m < 1) { m = 12; y--; }
        _m = m; _y = y;
      } else {
        _day = _day.add(Duration(days: dir));
      }
      _load();
    });
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🏦 الخزينة والجارد'),
        backgroundColor: T.ink.withOpacity(.82),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: () { setState(_load); HapticFeedback.mediumImpact(); },
            icon: const Icon(Icons.refresh_rounded, size: 20)),
        ],
      ),
      body: Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              T.surface2.withOpacity(.92), T.ink2.withOpacity(.92)],
                begin: Alignment.topRight, end: Alignment.bottomLeft),
            border: Border(bottom: BorderSide(color: T.azure.withOpacity(.35)))),
          child: Column(children: [
            Row(children: [
              Expanded(child: ChipRow(
                value: _monthly ? 'm' : 'd',
                onChanged: (v) => setState(() { _monthly = v == 'm'; _load(); }),
                options: const [('d', '📅 جارد يومي'), ('m', '🗓️ جارد شهري')])),
            ]),
            const SizedBox(height: 9),
            Row(children: [
              _navBtn(Icons.chevron_right_rounded, () => _shift(-1)),
              Expanded(child: GestureDetector(
                onTap: _monthly ? null : () async {
                  final d = await showDatePicker(
                    context: context, initialDate: _day,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                    builder: (c, w) => Theme(
                      data: Theme.of(c).copyWith(
                        colorScheme: const ColorScheme.dark(
                          primary: T.azure, surface: T.surface2, onSurface: T.text)),
                      child: w!),
                  );
                  if (d != null) setState(() { _day = dayOnly(d); _load(); });
                },
                child: Container(
                  height: 40, alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: T.ink.withOpacity(.6),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: T.line)),
                  child: Text(
                    _monthly ? '${_arMonths[_m - 1]} $_y' : dateLong(_day),
                    style: T.ts(14, w: FontWeight.w900)),
                ),
              )),
              _navBtn(Icons.chevron_left_rounded, () => _shift(1)),
            ]),
            const SizedBox(height: 9),
            ChipRow(value: _party, color: T.violet,
              onChanged: (v) => setState(() { _party = v; _load(); }),
              options: const [('all', 'كل الأطراف'), ('customer', 'عملاء'),
                ('supplier', 'موردون'), ('employee', 'موظفون'), ('general', 'عام')]),
            const SizedBox(height: 7),
            MiniField(label: 'نوع الحركة',
              child: DropdownBox<String>(value: _type, height: 36,
                items: const [
                  ('all', 'كل الحركات النقدية'), ('in', 'الوارد فقط'), ('out', 'المنصرف فقط'),
                  ('sale_payment', 'دفعات العملاء'), ('purchase_payment', 'دفعات الموردين'),
                  ('expense', 'مصروفات'), ('salary_paid', 'رواتب مصروفة'),
                  ('salary_advance', 'سلف الموظفين'), ('deposit', 'إيداعات'),
                  ('withdraw', 'سحب'), ('customer_return', 'مرتجعات عملاء'),
                ],
                onChanged: (v) => setState(() { _type = v; _load(); }))),
          ]),
        ),
        Expanded(child: _monthly ? _monthView() : _dayView()),
      ]),
    );
  }

  Widget _navBtn(IconData i, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Material(color: T.surface2, borderRadius: BorderRadius.circular(12),
          child: InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap,
            child: Container(width: 40, height: 40,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: T.line)),
              child: Icon(i, size: 22, color: T.azure)))),
      );

  Widget _dayView() => FutureBuilder<DayBook>(
        future: _df,
        builder: (ctx, s) {
          if (s.connectionState != ConnectionState.done) return const SkeletonList();
          if (s.hasError) {
            return ErrorView(message: s.error.toString(), onRetry: () => setState(_load));
          }
          final b = s.data!;
          return RefreshIndicator(
            onRefresh: () async { setState(_load); await _df.catchError((_) => DayBook(day: _day)); },
            color: T.azure, backgroundColor: T.surface2,
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 40), children: [
              _balanceCard(b.opening, b.incoming, b.outgoing, b.closing, b.net),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2, shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.5,
                children: [
                  StatTile(label: 'مبيعات اليوم', value: compact(b.salesTotal),
                      sub: '${b.salesCount} فاتورة', icon: Icons.point_of_sale_rounded, color: T.azure),
                  StatTile(label: 'تحصيلات', value: compact(b.collectionsTotal),
                      icon: Icons.call_received_rounded, color: T.mint),
                  StatTile(label: 'مشتريات', value: compact(b.purchasesTotal),
                      sub: '${b.purchasesCount} فاتورة',
                      icon: Icons.shopping_cart_rounded, color: T.violet),
                  StatTile(label: 'مصروفات', value: compact(b.expensesTotal),
                      icon: Icons.call_made_rounded, color: T.coral),
                ],
              ),
              if (b.byType.isNotEmpty) ...[
                const SizedBox(height: 16),
                const SectionTitle('توزيع الحركات', hint: 'حسب نوع المعاملة'),
                Panel(child: Donut(items: b.byType, centerLabel: 'إجمالي الحركات',
                    centerValue: compact(b.byType.fold(0.0, (a, x) => a + x.value)))),
              ],
              const SizedBox(height: 16),
              SectionTitle('دفتر اليومية', hint: '${b.txns.length} حركة',
                action: TextButton.icon(
                  onPressed: () => _export(b.txns, 'journal_${dateNum(b.day)}.csv'),
                  icon: const Icon(Icons.table_view_rounded, size: 16),
                  label: const Text('تصدير'))),
              if (b.txns.isEmpty)
                const Panel(child: EmptyView(title: 'لا حركات في هذا اليوم',
                    icon: Icons.event_busy_rounded))
              else
                _txnList(b.txns),
            ]),
          );
        },
      );

  Widget _monthView() => FutureBuilder<MonthBook>(
        future: _mf,
        builder: (ctx, s) {
          if (s.connectionState != ConnectionState.done) return const SkeletonList();
          if (s.hasError) {
            return ErrorView(message: s.error.toString(), onRetry: () => setState(_load));
          }
          final b = s.data!;
          return RefreshIndicator(
            onRefresh: () async { setState(_load); await _mf.catchError((_) => MonthBook(year: _y, month: _m)); },
            color: T.azure, backgroundColor: T.surface2,
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 40), children: [
              _balanceCard(b.opening, b.incoming, b.outgoing, b.closing, b.net,
                  delta: b.delta),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2, shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.5,
                children: [
                  StatTile(label: 'مبيعات الشهر', value: compact(b.salesTotal),
                      sub: '${b.salesCount} فاتورة', icon: Icons.point_of_sale_rounded, color: T.azure),
                  StatTile(label: 'تحصيلات', value: compact(b.collectionsTotal),
                      icon: Icons.call_received_rounded, color: T.mint),
                  StatTile(label: 'مشتريات', value: compact(b.purchasesTotal),
                      icon: Icons.shopping_cart_rounded, color: T.violet),
                  StatTile(label: 'مصروفات', value: compact(b.expensesTotal),
                      sub: '${b.txnCount} حركة', icon: Icons.call_made_rounded, color: T.coral),
                ],
              ),
              const SizedBox(height: 16),
              const SectionTitle('وارد مقابل منصرف', hint: 'اضغط على الرسم للقراءة'),
              Panel(child: TrendChart(
                labels: b.days.map((d) => d.day).toList(),
                series: [
                  Series('وارد', T.mint, b.days.map((d) => d.incoming).toList()),
                  Series('منصرف', T.coral, b.days.map((d) => d.outgoing).toList()),
                ],
                kind: 'bars', height: 200, gridLines: 4)),
              const SizedBox(height: 12),
              Panel(child: TrendChart(
                labels: b.days.map((d) => d.day).toList(),
                series: [
                  Series('مبيعات', T.azure, b.days.map((d) => d.sales).toList()),
                  Series('تحصيل', T.mint, b.days.map((d) => d.collections).toList()),
                ],
                kind: 'area', smoothing: .35, height: 190, gridLines: 4)),
              if (b.byType.isNotEmpty) ...[
                const SizedBox(height: 16),
                const SectionTitle('توزيع الحركات'),
                Panel(child: Donut(items: b.byType, centerLabel: 'إجمالي الحركات',
                    centerValue: compact(b.byType.fold(0.0, (a, x) => a + x.value)))),
              ],
              const SizedBox(height: 16),
              SectionTitle('حركات الشهر', hint: 'أحدث ${b.txns.length} حركة',
                action: TextButton.icon(
                  onPressed: () => _export(b.txns, 'journal_${_y}_${_m}.csv'),
                  icon: const Icon(Icons.table_view_rounded, size: 16),
                  label: const Text('تصدير'))),
              _txnList(b.txns),
            ]),
          );
        },
      );

  Widget _balanceCard(double op, double inc, double outg, double cl, double net,
      {double? delta}) =>
      Panel(
        gradient: T.heroGrad, border: T.azure.withOpacity(.4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('الرصيد الختامي للخزينة',
                  style: T.ts(10.5, c: Colors.white70, w: FontWeight.w800)),
              const SizedBox(height: 4),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
                child: Text(money(cl),
                    style: T.ts(27, w: FontWeight.w900, c: Colors.white, tabular: true))),
            ])),
            if (delta != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: (delta >= 0 ? T.mint : T.coral).withOpacity(.22),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: (delta >= 0 ? T.mint : T.coral).withOpacity(.5))),
                child: Row(children: [
                  Icon(delta >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                      size: 15, color: delta >= 0 ? T.mint : T.coral),
                  const SizedBox(width: 5),
                  Text('${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)}%',
                      style: T.ts(12, w: FontWeight.w900,
                          c: delta >= 0 ? T.mint : T.coral, tabular: true)),
                ])),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _h('افتتاحي', compact(op), T.cyan)),
            Expanded(child: _h('وارد', compact(inc), T.mint)),
            Expanded(child: _h('منصرف', compact(outg), T.coral)),
            Expanded(child: _h('الصافي', compact(net), net >= 0 ? T.mint : T.coral)),
          ]),
        ]),
      );

  Widget _h(String k, String v, Color c) => Column(children: [
        Text(k, style: T.ts(9.5, c: Colors.white60, w: FontWeight.w800)),
        const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown,
            child: Text(v, style: T.ts(13.5, w: FontWeight.w900, c: c, tabular: true))),
      ]);

  Widget _txnList(List<CashTxn> txns) => Panel(
        padding: const EdgeInsets.all(4),
        child: Column(children: [
          for (var i = 0; i < txns.length; i++) ...[
            if (i > 0) Divider(height: 1, color: T.line.withOpacity(.5)),
            ListTile(
              dense: true,
              leading: Container(width: 32, height: 32, alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: (txns[i].incoming ? T.mint : T.coral).withOpacity(.15),
                  borderRadius: BorderRadius.circular(10)),
                child: Icon(txns[i].incoming
                    ? Icons.south_west_rounded : Icons.north_east_rounded,
                    size: 16, color: txns[i].incoming ? T.mint : T.coral)),
              title: Text(money(txns[i].amount.abs()),
                  style: T.ts(13, w: FontWeight.w800, tabular: true,
                      c: txns[i].incoming ? T.mint : T.coral)),
              subtitle: Text(
                '${txns[i].label} · ${txns[i].partyName}'
                '${txns[i].description.isEmpty ? '' : ' · ${txns[i].description}'}',
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(dateTimeShort(txns[i].date),
                      style: T.ts(10, c: T.dim, w: FontWeight.w700, tabular: true)),
                  Text('رصيد ${compact(txns[i].balanceAfter)}',
                      style: T.ts(9.5, c: T.faint, w: FontWeight.w700, tabular: true)),
                ]),
            ),
          ],
        ]),
      );

  void _export(List<CashTxn> txns, String name) {
    final csv = toCsv(
      ['التاريخ', 'النوع', 'الطرف', 'اسم الطرف', 'الوصف', 'المبلغ', 'رصيد الخزينة'],
      txns.map((t) => [dateTimeShort(t.date), t.label, t.partyLabel, t.partyName,
          t.description, t.amount, t.balanceAfter]).toList());
    copyExport(context, csv, name);
  }
}