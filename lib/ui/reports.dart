import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'charts.dart';
import 'widgets.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _q = ReportQuery();
  late Future<ReportData> _f;
  late Future<List<Party>> _customers;

  @override
  void initState() {
    super.initState();
    _customers = context.read<Session>().repo!.parties(PartyKind.customer, sort: 'name', desc: false);
    _load();
  }
  void _load() { _f = context.read<Session>().repo!.report(_q); }
  void _live(void Function() change) { setState(() { change(); _load(); }); }

  double _val(DayPoint p) {
    switch (_q.metric) {
      case 'profit': return p.profit;
      case 'collections': return p.collections;
      case 'expense': return p.outgoing;
      case 'purchases': return p.outgoing;
      default: return p.sales;
    }
  }

  List<DayPoint> _grouped(List<DayPoint> src) {
    if (_q.group == 'day' || src.isEmpty) return src;
    final out = <DayPoint>[];
    var i = 0;
    while (i < src.length) {
      final size = _q.group == 'week' ? 7 : 30;
      final chunk = src.sublist(i, (i + size).clamp(0, src.length));
      out.add(DayPoint(chunk.first.day,
        sales: chunk.fold(0.0, (a, b) => a + b.sales),
        profit: chunk.fold(0.0, (a, b) => a + b.profit),
        incoming: chunk.fold(0.0, (a, b) => a + b.incoming),
        outgoing: chunk.fold(0.0, (a, b) => a + b.outgoing),
        collections: chunk.fold(0.0, (a, b) => a + b.collections),
        count: chunk.fold(0, (a, b) => a + b.count)));
      i += size;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final (f, e) = _q.resolve();
    return Scaffold(
      appBar: AppBar(
        title: const Text('التقارير المتقدمة'),
        backgroundColor: T.ink.withOpacity(.82),
        actions: [
          IconButton(
            tooltip: 'إعادة ضبط الأدوات',
            onPressed: () {
              setState(() {
                _q.preset = 'month'; _q.metric = 'sales'; _q.group = 'day';
                _q.chart = 'area'; _q.compare = true; _q.overlayProfit = true;
                _q.smoothing = .32; _q.gridDensity = 4; _q.customerId = null;
                _q.from = null; _q.to = null;
                _load();
              });
              HapticFeedback.mediumImpact();
              toast(context, 'تمت إعادة ضبط كل الأدوات', color: T.violet,
                  icon: Icons.restart_alt_rounded);
            },
            icon: const Icon(Icons.restart_alt_rounded, size: 20)),
        ],
      ),
      body: Column(children: [
        // ══ لوحة الأدوات — ظاهرة دائماً ══
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              T.surface2.withOpacity(.92), T.ink2.withOpacity(.92)],
                begin: Alignment.topRight, end: Alignment.bottomLeft),
            border: Border(bottom: BorderSide(color: T.azure.withOpacity(.35)))),
          child: Column(children: [
            Row(children: [
              const Icon(Icons.tune_rounded, size: 15, color: T.azure),
              const SizedBox(width: 6),
              Text('أدوات التحكم', style: T.ts(11.5, w: FontWeight.w900)),
              const Spacer(),
              Text('${dateNum(f)}  ←  ${dateNum(e)}',
                  style: T.ts(10, c: T.cyan, w: FontWeight.w800, tabular: true)),
            ]),
            const SizedBox(height: 8),
            ChipRow(value: _q.preset, onChanged: (v) => _live(() => _q.preset = v),
              options: const [('today', 'اليوم'), ('week', '٧ أيام'), ('month', '٣٠ يوم'),
                ('quarter', '٩٠ يوم'), ('year', 'السنة'), ('custom', 'مخصص')]),
            if (_q.preset == 'custom') ...[
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: _dateBtn('من', f, (d) => _live(() {
                  _q.from = d; _q.preset = 'custom'; }))),
                const SizedBox(width: 8),
                Expanded(child: _dateBtn('إلى', e, (d) => _live(() {
                  _q.to = d; _q.preset = 'custom'; }))),
              ]),
            ],
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: MiniField(label: 'المقياس',
                child: DropdownBox<String>(value: _q.metric, height: 36,
                  items: const [('sales', 'المبيعات'), ('profit', 'الربح'),
                    ('collections', 'التحصيل'), ('expense', 'المنصرف')],
                  onChanged: (v) => _live(() => _q.metric = v)))),
              const SizedBox(width: 7),
              Expanded(child: MiniField(label: 'التجميع',
                child: DropdownBox<String>(value: _q.group, height: 36,
                  items: const [('day', 'يومي'), ('week', 'أسبوعي'), ('month', 'شهري')],
                  onChanged: (v) => _live(() => _q.group = v)))),
              const SizedBox(width: 7),
              Expanded(child: MiniField(label: 'الشكل',
                child: DropdownBox<String>(value: _q.chart, height: 36,
                  items: const [('area', 'مساحة'), ('line', 'خط'), ('bars', 'أعمدة')],
                  onChanged: (v) => _live(() => _q.chart = v)))),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: SliderField(label: 'الانسيابية', value: _q.smoothing,
                divisions: 20, fmt: (v) => '${(v * 100).round()}%',
                onChanged: (v) => setState(() => _q.smoothing = v))),
              const SizedBox(width: 10),
              Expanded(child: SliderField(label: 'خطوط الشبكة', value: _q.gridDensity,
                min: 2, max: 8, divisions: 6, fmt: (v) => '${v.round()}',
                onChanged: (v) => setState(() => _q.gridDensity = v))),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: LabeledSwitch(label: 'مقارنة سابقة', value: _q.compare,
                  onChanged: (v) => _live(() => _q.compare = v))),
              const SizedBox(width: 7),
              Expanded(child: LabeledSwitch(label: 'خط الربح', value: _q.overlayProfit,
                  onChanged: (v) => _live(() => _q.overlayProfit = v))),
            ]),
            const SizedBox(height: 7),
            FutureBuilder<List<Party>>(
              future: _customers,
              builder: (_, s) {
                final list = s.data ?? const <Party>[];
                return MiniField(label: 'تصفية بعميل',
                  child: DropdownBox<int>(value: _q.customerId ?? -1, height: 36,
                    items: [(-1, 'كل العملاء'),
                      ...list.map((p) => (p.id, p.name))],
                    onChanged: (v) => _live(() => _q.customerId = v == -1 ? null : v)));
              }),
          ]),
        ),

        // ══ النتائج ══
        Expanded(child: RefreshIndicator(
          onRefresh: () async {
            HapticFeedback.mediumImpact();
            setState(_load);
            await _f.catchError((_) => ReportData());
          },
          color: T.azure, backgroundColor: T.surface2,
          child: FutureBuilder<ReportData>(
            future: _f,
            builder: (ctx, snap) {
              if (snap.connectionState != ConnectionState.done) return const SkeletonList();
              if (snap.hasError) {
                return ErrorView(message: snap.error.toString(), onRetry: () => setState(_load));
              }
              final d = snap.data!;
              final pts = _grouped(d.points);
              final prev = _grouped(d.previous);
              final main = pts.map(_val).toList();
              final series = <Series>[
                Series(_metricLabel, _metricColor, main),
              ];
              if (_q.overlayProfit && _q.metric == 'sales') {
                series.add(Series('الربح', T.mint, pts.map((p) => p.profit).toList()));
              }
              if (_q.compare && prev.isNotEmpty) {
                series.add(Series('الفترة السابقة', T.violet,
                    prev.map(_val).toList(), dashed: true));
              }
              final delta = d.prevTotal <= 0
                  ? (d.total > 0 ? 100.0 : 0.0)
                  : (d.total - d.prevTotal) / d.prevTotal * 100;

              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
                children: [
                  Panel(
                    gradient: T.heroGrad, border: T.azure.withOpacity(.4),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('إجمالي المبيعات في الفترة',
                                style: T.ts(10.5, c: Colors.white70, w: FontWeight.w800)),
                            const SizedBox(height: 4),
                            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
                              child: Text(money(d.total),
                                  style: T.ts(25, w: FontWeight.w900,
                                      c: Colors.white, tabular: true))),
                          ])),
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
                      const SizedBox(height: 13),
                      Row(children: [
                        Expanded(child: _h('ربح', compact(d.profit), T.mint)),
                        Expanded(child: _h('تحصيل', compact(d.collections), T.cyan)),
                        Expanded(child: _h('منصرف', compact(d.expense), T.coral)),
                        Expanded(child: _h('فواتير', '${d.invoiceCount}', T.amber)),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  SectionTitle(_metricLabel, hint: 'اضغط أو اسحب على الرسم للقراءة'),
                  Panel(child: TrendChart(
                    series: series,
                    labels: pts.map((p) => p.day).toList(),
                    kind: _q.chart, smoothing: _q.smoothing,
                    gridLines: _q.gridDensity, height: 230)),
                  const SizedBox(height: 14),
                  SectionTitle('وارد مقابل منصرف'),
                  Panel(child: TrendChart(
                    labels: pts.map((p) => p.day).toList(),
                    series: [
                      Series('وارد', T.mint, pts.map((p) => p.incoming).toList()),
                      Series('منصرف', T.coral, pts.map((p) => p.outgoing).toList()),
                    ],
                    kind: 'bars', gridLines: _q.gridDensity, height: 180)),
                  if (d.breakdown.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    SectionTitle('توزيع الحركات النقدية'),
                    Panel(child: Donut(items: d.breakdown,
                        centerLabel: 'إجمالي الحركات',
                        centerValue: compact(d.breakdown.fold(0.0, (a, b) => a + b.value)))),
                  ],
                  const SizedBox(height: 14),
                  SectionTitle('أعلى الأصناف', hint: 'حسب قيمة المبيعات'),
                  Panel(child: RankBars(d.topProducts)),
                  const SizedBox(height: 14),
                  SectionTitle('أعلى العملاء'),
                  Panel(child: RankBars(d.topCustomers, color: T.violet)),
                  const SizedBox(height: 14),
                  SectionTitle('جدول الفترة', hint: '${pts.length} صف'),
                  Panel(padding: const EdgeInsets.all(4), child: Column(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                      decoration: BoxDecoration(color: T.ink.withOpacity(.6),
                          borderRadius: BorderRadius.circular(10)),
                      child: Row(children: [
                        Expanded(flex: 3, child: Text('التاريخ', style: T.ts(10.5, c: T.faint, w: FontWeight.w800))),
                        Expanded(flex: 2, child: Text('فواتير', textAlign: TextAlign.center, style: T.ts(10.5, c: T.faint, w: FontWeight.w800))),
                        Expanded(flex: 3, child: Text('مبيعات', textAlign: TextAlign.center, style: T.ts(10.5, c: T.faint, w: FontWeight.w800))),
                        Expanded(flex: 3, child: Text('ربح', textAlign: TextAlign.center, style: T.ts(10.5, c: T.faint, w: FontWeight.w800))),
                      ])),
                    for (var i = 0; i < pts.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                        decoration: BoxDecoration(
                          color: i.isOdd ? T.surface2.withOpacity(.35) : Colors.transparent,
                          borderRadius: BorderRadius.circular(8)),
                        child: Row(children: [
                          Expanded(flex: 3, child: Text(dateShort(pts[i].day),
                              style: T.ts(11, w: FontWeight.w700))),
                          Expanded(flex: 2, child: Text('${pts[i].count}', textAlign: TextAlign.center,
                              style: T.ts(11, c: T.dim, w: FontWeight.w700, tabular: true))),
                          Expanded(flex: 3, child: Text(compact(pts[i].sales), textAlign: TextAlign.center,
                              style: T.ts(11, c: T.azure, w: FontWeight.w800, tabular: true))),
                          Expanded(flex: 3, child: Text(compact(pts[i].profit), textAlign: TextAlign.center,
                              style: T.ts(11, c: T.mint, w: FontWeight.w800, tabular: true))),
                        ])),
                  ])),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(child: FilledButton.icon(
                      onPressed: () {
                        final csv = toCsv(
                          ['التاريخ', 'عدد الفواتير', 'المبيعات', 'الربح', 'الوارد', 'المنصرف', 'التحصيل'],
                          pts.map((p) => [dateNum(p.day), p.count, p.sales, p.profit,
                              p.incoming, p.outgoing, p.collections]).toList());
                        copyExport(context, csv, 'report_${dateNum(f)}_${dateNum(e)}.csv');
                      },
                      icon: const Icon(Icons.table_view_rounded, size: 18),
                      label: const Text('تصدير CSV'))),
                    const SizedBox(width: 10),
                    Expanded(child: OutlinedButton.icon(
                      onPressed: () {
                        final csv = toCsv(['الصنف', 'القيمة', 'الكمية'],
                          d.topProducts.map((x) => [x.label, x.value, x.extra]).toList());
                        copyExport(context, csv, 'top_products.csv');
                      },
                      icon: const Icon(Icons.inventory_2_rounded, size: 18),
                      label: const Text('أعلى الأصناف'))),
                  ]),
                ],
              );
            },
          ),
        )),
      ]),
    );
  }

  String get _metricLabel => const {
        'sales': 'المبيعات', 'profit': 'الربح',
        'collections': 'التحصيل', 'expense': 'المنصرف', 'purchases': 'المشتريات',
      }[_q.metric] ?? 'المبيعات';

  Color get _metricColor => const {
        'sales': T.azure, 'profit': T.mint,
        'collections': T.cyan, 'expense': T.coral, 'purchases': T.violet,
      }[_q.metric] ?? T.azure;

  Widget _h(String k, String v, Color c) => Column(children: [
        Text(k, style: T.ts(9.5, c: Colors.white60, w: FontWeight.w800)),
        const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown,
            child: Text(v, style: T.ts(13.5, w: FontWeight.w900, c: c, tabular: true))),
      ]);

  Widget _dateBtn(String label, DateTime value, ValueChanged<DateTime> onPick) =>
      OutlinedButton.icon(
        onPressed: () async {
          final d = await showDatePicker(
            context: context, initialDate: value,
            firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)),
            builder: (ctx, child) => Theme(
              data: Theme.of(ctx).copyWith(
                colorScheme: const ColorScheme.dark(
                  primary: T.azure, surface: T.surface2, onSurface: T.text)),
              child: child!),
          );
          if (d != null) onPick(d);
        },
        icon: const Icon(Icons.calendar_today_rounded, size: 15),
        label: Text('$label · ${dateShort(value)}', style: T.ts(11.5, w: FontWeight.w800)));
}