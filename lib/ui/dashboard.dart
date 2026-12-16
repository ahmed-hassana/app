import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/local.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'charts.dart';
import 'reports.dart';
import 'sheets.dart';
import 'widgets.dart';

class DashboardScreen extends StatefulWidget {
  final void Function(int) go;
  const DashboardScreen({super.key, required this.go});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<Overview> _f;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _f = context.read<Session>().repo!.overview();
  }

  Future<void> _refresh() async {
    HapticFeedback.mediumImpact();
    setState(_load);
    await _f.catchError((_) => Overview());
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final today = dayOnly(DateTime.now());
    return RefreshIndicator(
      onRefresh: _refresh,
      color: T.azure,
      backgroundColor: T.surface2,
      child: FutureBuilder<Overview>(
        future: _f,
        builder: (ctx, snap) {
          if (snap.hasError) {
            return ListView(children: [
              const SizedBox(height: 90),
              ErrorView(
                message: snap.error.toString(),
                onRetry: () => setState(_load),
              ),
            ]);
          }
          if (!snap.hasData) {
            return ListView(children: const [
              SizedBox(height: 20),
              SizedBox(height: 620, child: SkeletonList(count: 7)),
            ]);
          }
          final o = snap.data!;
          final trendSales = o.trend.map((e) => e.sales).toList();
          final trendIn = o.trend.map((e) => e.incoming).toList();
          final trendOut = o.trend.map((e) => e.outgoing).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
            children: [
              // ── البطاقة الرئيسية ──
              Panel(
                gradient: T.heroGrad,
                border: T.azure.withOpacity(.4),
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(.12),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                              color: Colors.white.withOpacity(.18)),
                        ),
                        child: Row(children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                                color: T.mint, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          Text(s.repo?.sourceLabel ?? '—',
                              style: T.ts(10,
                                  w: FontWeight.w800, c: Colors.white)),
                        ]),
                      ),
                      const Spacer(),
                      Text(timeOf(o.generated),
                          style: T.ts(10.5,
                              c: Colors.white70,
                              w: FontWeight.w700,
                              tabular: true)),
                    ]),
                    const SizedBox(height: 16),
                    Text('رصيد الخزينة',
                        style: T.ts(11.5,
                            c: Colors.white70, w: FontWeight.w800)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(money(o.treasury),
                          style: T.ts(33,
                              w: FontWeight.w900,
                              c: Colors.white,
                              tabular: true,
                              h: 1.15)),
                    ),
                    const SizedBox(height: 12),
                    Spark(trendIn, T.mint, height: 40),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                          child: _heroCell(
                              'وارد 30 يوم',
                              compact(o.trend
                                  .fold(0.0, (a, b) => a + b.incoming)),
                              T.mint)),
                      Container(
                          width: 1,
                          height: 30,
                          color: Colors.white.withOpacity(.16)),
                      Expanded(
                          child: _heroCell(
                              'منصرف 30 يوم',
                              compact(o.trend
                                  .fold(0.0, (a, b) => a + b.outgoing)),
                              T.coral)),
                      Container(
                          width: 1,
                          height: 30,
                          color: Colors.white.withOpacity(.16)),
                      Expanded(
                          child: _heroCell(
                              'صافي',
                              compact(o.trend.fold(
                                  0.0, (a, b) => a + b.incoming - b.outgoing)),
                              T.cyan)),
                    ]),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // ── تنبيه المستحقات ──
              if (o.overdueCount > 0 || o.dueTodayCount > 0)
                Panel(
                  onTap: () => widget.go(2),
                  gradient: LinearGradient(colors: [
                    T.coral.withOpacity(.22),
                    T.amber.withOpacity(.10)
                  ], begin: Alignment.topRight, end: Alignment.bottomLeft),
                  border: T.coral.withOpacity(.5),
                  child: Row(children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: T.coral.withOpacity(.25),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: T.coral.withOpacity(.5)),
                      ),
                      child: const Icon(Icons.notifications_active_rounded,
                          color: T.coral, size: 21),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('مستحقات تحتاج تحصيل',
                              style: T.ts(13.5, w: FontWeight.w900)),
                          const SizedBox(height: 3),
                          Text(
                            [
                              if (o.dueTodayCount > 0)
                                'اليوم ${o.dueTodayCount} فاتورة · ${compact(o.dueTodayAmount)}',
                              if (o.overdueCount > 0)
                                'متأخرة ${o.overdueCount} · ${compact(o.overdueAmount)}',
                            ].join('   |   '),
                            style:
                                T.ts(11, c: T.dim, w: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_left_rounded, color: T.dim),
                  ]),
                ),
              const SizedBox(height: 14),

              // ── المؤشرات ──
              GridView.count(
                crossAxisCount:
                    MediaQuery.sizeOf(context).width > 620 ? 4 : 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.16,
                children: [
                  StatTile(
                    label: 'مبيعات اليوم',
                    value: compact(o.todaySales),
                    sub: '${o.todayCount} فاتورة',
                    icon: Icons.point_of_sale_rounded,
                    color: T.azure,
                    spark: trendSales,
                    onTap: () => widget.go(1),
                  ),
                  StatTile(
                    label: 'ربح اليوم',
                    value: compact(o.todayProfit),
                    sub: o.todaySales > 0
                        ? '${(o.todayProfit / o.todaySales * 100).toStringAsFixed(1)}% هامش'
                        : '—',
                    icon: Icons.trending_up_rounded,
                    color: T.mint,
                  ),
                  StatTile(
                    label: 'مبيعات الشهر',
                    value: compact(o.monthSales),
                    sub: '${o.monthCount} فاتورة',
                    icon: Icons.calendar_month_rounded,
                    color: T.violet,
                    onTap: () => widget.go(1),
                  ),
                  StatTile(
                    label: 'ربح الشهر',
                    value: compact(o.monthProfit),
                    sub: 'مشتريات ${compact(o.monthPurchases)}',
                    icon: Icons.insights_rounded,
                    color: T.cyan,
                  ),
                  StatTile(
                    label: 'لنا عند العملاء',
                    value: compact(o.receivables),
                    sub: '${o.customers} عميل',
                    icon: Icons.call_received_rounded,
                    color: T.amber,
                    onTap: () => widget.go(4),
                  ),
                  StatTile(
                    label: 'علينا للموردين',
                    value: compact(o.payables),
                    sub: '${o.suppliers} مورد',
                    icon: Icons.call_made_rounded,
                    color: T.coral,
                    onTap: () => widget.go(4),
                  ),
                  StatTile(
                    label: 'قيمة المخزون',
                    value: compact(o.stockValue),
                    sub: '${o.products} صنف',
                    icon: Icons.inventory_2_rounded,
                    color: T.rose,
                    onTap: () => widget.go(3),
                  ),
                  StatTile(
                    label: 'نواقص المخزون',
                    value: '${o.lowStock + o.outOfStock}',
                    sub: '${o.outOfStock} نفد · ${o.lowStock} منخفض',
                    icon: Icons.report_gmailerrorred_rounded,
                    color: o.outOfStock > 0 ? T.coral : T.amber,
                    onTap: () => widget.go(3),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // ── الرسوم ──
              SectionTitle('حركة 30 يوم',
                  hint: 'اضغط على الرسم لقراءة أي يوم',
                  action: TextButton.icon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const ReportsScreen())),
                    icon: const Icon(Icons.analytics_rounded, size: 17),
                    label: const Text('التقارير'),
                  )),
              Panel(
                  child: TrendChart(
                labels: o.trend.map((e) => e.day).toList(),
                series: [
                  Series('مبيعات', T.azure, trendSales),
                  Series(
                      'تحصيل',
                      T.mint,
                      o.trend.map((e) => e.collections).toList()),
                ],
                height: 200,
                kind: 'area',
                smoothing: .35,
                gridLines: 4,
              )),
              const SizedBox(height: 12),
              Panel(
                  child: TrendChart(
                labels: o.trend.map((e) => e.day).toList(),
                series: [
                  Series('وارد', T.mint, trendIn),
                  Series('منصرف', T.coral, trendOut),
                ],
                height: 168,
                kind: 'bars',
                gridLines: 3,
              )),

              const SizedBox(height: 18),
              const SectionTitle('تنبيهات الصلاحية',
                  hint: 'تشغيلات تحتاج قرار'),
              Row(children: [
                Expanded(
                    child: StatTile(
                  label: 'منتهية الصلاحية',
                  value: '${o.expired}',
                  icon: Icons.dangerous_rounded,
                  color: T.coral,
                  onTap: () => widget.go(3),
                )),
                const SizedBox(width: 10),
                Expanded(
                    child: StatTile(
                  label: 'تنتهي خلال 30 يوم',
                  value: '${o.expiringSoon}',
                  icon: Icons.hourglass_bottom_rounded,
                  color: T.amber,
                  onTap: () => widget.go(3),
                )),
              ]),

              if (o.urgent.isNotEmpty) ...[
                const SizedBox(height: 18),
                SectionTitle('أقرب الاستحقاقات',
                    hint: '${o.urgent.length} فاتورة',
                    action: TextButton(
                        onPressed: () => widget.go(2),
                        child: const Text('الكل'))),
                for (final inv in o.urgent)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: InvoiceCard(
                      inv: inv,
                      today: today,
                      watched: context
                          .watch<LocalStore>()
                          .isWatched('invoice:${inv.id}'),
                      onTap: () => openInvoice(context, inv.id),
                    ),
                  ),
              ],

              const SizedBox(height: 18),
              const SectionTitle('الأكثر مبيعاً هذا الشهر'),
              Panel(child: RankBars(o.topProducts)),
              const SizedBox(height: 14),
              const SectionTitle('أفضل العملاء هذا الشهر'),
              Panel(child: RankBars(o.topCustomers, color: T.violet)),

              if (o.recent.isNotEmpty) ...[
                const SizedBox(height: 18),
                const SectionTitle('آخر حركات الخزينة'),
                Panel(
                  padding: const EdgeInsets.all(4),
                  child: Column(children: [
                    for (var i = 0; i < o.recent.length; i++) ...[
                      if (i > 0)
                        Divider(height: 1, color: T.line.withOpacity(.5)),
                      ListTile(
                        dense: true,
                        leading: Container(
                          width: 32,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: (o.recent[i].incoming
                                    ? T.mint
                                    : T.coral)
                                .withOpacity(.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                              o.recent[i].incoming
                                  ? Icons.south_west_rounded
                                  : Icons.north_east_rounded,
                              size: 16,
                              color: o.recent[i].incoming
                                  ? T.mint
                                  : T.coral),
                        ),
                        title: Text(money(o.recent[i].amount.abs()),
                            style: T.ts(13,
                                w: FontWeight.w800, tabular: true)),
                        subtitle: Text(
                            '${o.recent[i].label}'
                            '${o.recent[i].party.isEmpty ? '' : ' · ${o.recent[i].party}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.ts(10.5,
                                c: T.faint, w: FontWeight.w600)),
                        trailing: Text(dateTimeShort(o.recent[i].date),
                            style: T.ts(10,
                                c: T.dim,
                                w: FontWeight.w700,
                                tabular: true)),
                      ),
                    ],
                  ]),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _heroCell(String k, String v, Color c) => Column(children: [
        Text(k, style: T.ts(9.5, c: Colors.white60, w: FontWeight.w800)),
        const SizedBox(height: 3),
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(v,
                style: T.ts(14, w: FontWeight.w900, c: c, tabular: true))),
      ]);
}