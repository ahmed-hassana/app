import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'widgets.dart';

class InventoryScreen extends StatefulWidget {
  final String initialSearch;
  const InventoryScreen({super.key, this.initialSearch = ''});
  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);
  final _q = ProductQuery();
  final _search = TextEditingController();
  late Future<Page<Product>> _pf;
  late Future<List<ProfitTier>> _tf;
  String _batchMode = 'soon';
  late Future<List<Batch>> _bf;
  double _tierPercent = 0;
  int? _tierId;

  @override
  void initState() {
    super.initState();

    if (widget.initialSearch.isNotEmpty) {
      _search.text = widget.initialSearch;
      _q.search = widget.initialSearch;
    }

    _tf = context.read<Session>().repo!.tiers();

    _tf.then((t) {
      if (t.isNotEmpty && mounted) {
        setState(() {
          _tierId = t.first.id;
          _tierPercent = t.first.percent;
        });
      }
    });

    _loadP();
    _loadB();
  }

  @override
  void dispose() { _tab.dispose(); _search.dispose(); super.dispose(); }

  void _loadP() { _pf = context.read<Session>().repo!.products(_q); }
  void _loadB() { _bf = context.read<Session>().repo!.batches(mode: _batchMode); }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(
        color: T.ink2.withOpacity(.75),
        child: TabBar(
          controller: _tab,
          indicatorColor: T.azure, indicatorSize: TabBarIndicatorSize.tab,
          labelColor: T.text, unselectedLabelColor: T.faint,
          labelStyle: T.ts(13, w: FontWeight.w800),
          dividerColor: T.line,
          tabs: const [
            Tab(text: 'الأصناف', icon: Icon(Icons.inventory_2_rounded, size: 19)),
            Tab(text: 'الصلاحية', icon: Icon(Icons.event_busy_rounded, size: 19)),
          ]),
      ),
      Expanded(child: TabBarView(controller: _tab, children: [_products(), _batches()])),
    ]);
  }

  Widget _products() => Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(color: T.ink2.withOpacity(.55),
              border: Border(bottom: BorderSide(color: T.line.withOpacity(.7)))),
          child: Column(children: [
            SizedBox(height: 42, child: TextField(
              controller: _search,
              onChanged: (v) => setState(() { _q.search = v; _q.page = 1; _loadP(); }),
              decoration: InputDecoration(
                hintText: 'اسم · كود · باركود · موقع التخزين',
                prefixIcon: const Icon(Icons.search_rounded, size: 19),
                suffixIcon: _q.search.isEmpty ? null : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 17),
                  onPressed: () { _search.clear();
                    setState(() { _q.search = ''; _q.page = 1; _loadP(); }); }),
                contentPadding: const EdgeInsets.symmetric(vertical: 8)))),
            const SizedBox(height: 9),
            ChipRow(value: _q.stock, color: T.amber,
              onChanged: (v) => setState(() { _q.stock = v; _q.page = 1; _loadP(); }),
              options: const [('all', 'الكل'), ('low', 'منخفض'), ('out', 'نفد'), ('good', 'متوفر')]),
            const SizedBox(height: 9),
            FutureBuilder<List<ProfitTier>>(
              future: _tf,
              builder: (_, s) {
                final t = s.data ?? const [];
                if (t.isEmpty) return const SizedBox.shrink();
                return Row(children: [
                  Expanded(child: MiniField(label: 'شريحة الربح (لعرض سعر البيع)',
                    child: DropdownBox<int>(
                      value: _tierId ?? t.first.id,
                      items: t.map((e) => (e.id, '${e.name} · ${e.percent.toStringAsFixed(0)}%')).toList(),
                      onChanged: (v) => setState(() {
                        _tierId = v;
                        _tierPercent = t.firstWhere((x) => x.id == v).percent;
                      })))),
                  const SizedBox(width: 9),
                  Expanded(child: MiniField(label: 'الترتيب',
                    child: DropdownBox<String>(
                      value: _q.sort,
                      items: const [('name', 'الاسم'), ('qty', 'الكمية'),
                        ('value', 'قيمة المخزون'), ('price', 'سعر الشراء'), ('code', 'الكود')],
                      onChanged: (v) => setState(() { _q.sort = v; _q.page = 1; _loadP(); })))),
                ]);
              }),
          ]),
        ),
        Expanded(child: RefreshIndicator(
          onRefresh: () async {
            HapticFeedback.mediumImpact();
            setState(_loadP);
            await _pf.catchError((_) => Page<Product>([], 0, 1, 25));
          },
          color: T.azure, backgroundColor: T.surface2,
          child: FutureBuilder<Page<Product>>(
            future: _pf,
            builder: (ctx, snap) {
              if (snap.connectionState != ConnectionState.done) return const SkeletonList();
              if (snap.hasError) {
                return ErrorView(message: snap.error.toString(), onRetry: () => setState(_loadP));
              }
              final p = snap.data!;
              if (p.items.isEmpty) {
                return ListView(children: const [SizedBox(height: 70),
                  EmptyView(title: 'لا أصناف مطابقة', icon: Icons.inventory_2_rounded)]);
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 110),
                children: [
                  Row(children: [
                    Expanded(child: Text('${p.total} صنف',
                        style: T.ts(12, c: T.dim, w: FontWeight.w800))),
                    GestureDetector(
                      onTap: () => setState(() { _q.desc = !_q.desc; _loadP(); }),
                      child: Pill(_q.desc ? 'تنازلي' : 'تصاعدي', T.violet,
                          icon: _q.desc ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded)),
                    const SizedBox(width: 7),
                    GestureDetector(
                      onTap: () {
                        final csv = toCsv(
                          ['الكود', 'الصنف', 'الكمية', 'الحد الأدنى', 'سعر الشراء',
                           'سعر البيع', 'سعر الجمهور', 'قيمة المخزون', 'الموقع'],
                          p.items.map((e) => [e.code, e.name, e.quantity, e.minQty,
                              e.purchasePrice, e.sellingAt(_tierPercent), e.publicPrice,
                              e.stockValue, e.location]).toList());
                        copyExport(context, csv, 'products.csv');
                      },
                      child: const Pill('تصدير', T.mint, icon: Icons.table_view_rounded)),
                  ]),
                  const SizedBox(height: 11),
                  for (final pr in p.items) _productCard(pr),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: OutlinedButton.icon(
                      onPressed: p.page <= 1 ? null
                          : () => setState(() { _q.page--; _loadP(); }),
                      icon: const Icon(Icons.chevron_right_rounded, size: 18),
                      label: const Text('السابق'))),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text('${p.page} / ${p.pages}',
                          style: T.ts(12.5, w: FontWeight.w800, tabular: true))),
                    Expanded(child: OutlinedButton.icon(
                      onPressed: p.page >= p.pages ? null
                          : () => setState(() { _q.page++; _loadP(); }),
                      icon: const Icon(Icons.chevron_left_rounded, size: 18),
                      label: const Text('التالي'))),
                  ]),
                ],
              );
            },
          ),
        )),
      ]);

  Widget _productCard(Product p) {
    final accent = p.out ? T.coral : (p.low ? T.amber : T.mint);
    final sell = p.sellingAt(_tierPercent);
    final margin = sell - p.purchasePrice;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        border: accent.withOpacity(.3),
        padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 36, height: 36, alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [accent.withOpacity(.28), accent.withOpacity(.08)]),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withOpacity(.38))),
              child: Icon(p.out ? Icons.remove_shopping_cart_rounded : Icons.medication_rounded,
                  size: 18, color: accent)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: T.ts(13.5, w: FontWeight.w800, h: 1.25)),
              const SizedBox(height: 3),
              Text('${p.code}${p.category.isEmpty ? '' : ' · ${p.category}'}',
                  style: T.ts(10.5, c: T.faint, w: FontWeight.w600, tabular: true)),
            ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(qty(p.quantity),
                  style: T.ts(17, w: FontWeight.w900, c: accent, tabular: true)),
              Text(p.unit.isEmpty ? 'وحدة' : p.unit,
                  style: T.ts(9.5, c: T.faint, w: FontWeight.w700)),
            ]),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _cell('شراء', money0(p.purchasePrice, symbol: false), T.dim)),
            Expanded(child: _cell('بيع ${_tierPercent.toStringAsFixed(0)}%',
                money0(sell, symbol: false), T.mint)),
            Expanded(child: _cell('جمهور', money0(p.publicPrice, symbol: false), T.cyan)),
            Expanded(child: _cell('ربح', money0(margin, symbol: false),
                margin >= 0 ? T.violet : T.coral)),
          ]),
          const SizedBox(height: 9),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (p.out) const Pill('نفد', T.coral, solid: true, icon: Icons.error_rounded)
            else if (p.low) Pill('تحت الحد (${qty(p.minQty)})', T.amber, icon: Icons.warning_amber_rounded)
            else const Pill('متوفر', T.mint, icon: Icons.check_circle_rounded),
            Pill('قيمة ${compact(p.stockValue)}', T.azure, icon: Icons.savings_rounded),
            if (p.location.isNotEmpty)
              Pill(p.location, T.dim, icon: Icons.place_rounded),
            if (p.supplier.isNotEmpty)
              Pill(p.supplier, T.violet, icon: Icons.local_shipping_rounded),
          ]),
        ]),
      ),
    );
  }

  Widget _cell(String k, String v, Color c) => Column(children: [
        Text(k, style: T.ts(9.5, c: T.faint, w: FontWeight.w800)),
        const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown,
            child: Text(v, style: T.ts(12.5, w: FontWeight.w800, c: c, tabular: true))),
      ]);

  Widget _batches() => Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(color: T.ink2.withOpacity(.55),
              border: Border(bottom: BorderSide(color: T.line.withOpacity(.7)))),
          child: ChipRow(value: _batchMode, color: T.coral,
            onChanged: (v) => setState(() { _batchMode = v; _loadB(); }),
            options: const [('expired', 'منتهية'), ('soon', 'تنتهي ≤ 60 يوم'),
              ('good', 'صالحة'), ('all', 'الكل')]),
        ),
        Expanded(child: RefreshIndicator(
          onRefresh: () async {
            HapticFeedback.mediumImpact();
            setState(_loadB);
            await _bf.catchError((_) => <Batch>[]);
          },
          color: T.coral, backgroundColor: T.surface2,
          child: FutureBuilder<List<Batch>>(
            future: _bf,
            builder: (ctx, snap) {
              if (snap.connectionState != ConnectionState.done) return const SkeletonList();
              if (snap.hasError) {
                return ErrorView(message: snap.error.toString(), onRetry: () => setState(_loadB));
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return ListView(children: const [SizedBox(height: 70),
                  EmptyView(title: 'لا تشغيلات في هذه الفئة', icon: Icons.event_available_rounded)]);
              }
              final today = dayOnly(DateTime.now());
              final value = list.fold(0.0, (a, b) => a + b.value);
              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 110),
                children: [
                  Panel(
                    border: T.coral.withOpacity(.35),
                    child: Row(children: [
                      Expanded(child: _cell('تشغيلات', '${list.length}', T.text)),
                      Expanded(child: _cell('كميات',
                          compact(list.fold(0.0, (a, b) => a + b.quantity)), T.azure)),
                      Expanded(child: _cell('قيمة معرّضة', compact(value), T.coral)),
                    ]),
                  ),
                  const SizedBox(height: 11),
                  Align(alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () {
                        final csv = toCsv(
                          ['رقم التشغيلة', 'الصنف', 'الصلاحية', 'الأيام المتبقية', 'الكمية', 'القيمة'],
                          list.map((b) => [b.number, b.productName, dateNum(b.expiry),
                              b.daysLeft(today), b.quantity, b.value]).toList());
                        copyExport(context, csv, 'batches.csv');
                      },
                      child: const Pill('تصدير CSV', T.mint, icon: Icons.table_view_rounded))),
                  const SizedBox(height: 11),
                  for (final b in list) _batchCard(b, today),
                ],
              );
            },
          ),
        )),
      ]);

  Widget _batchCard(Batch b, DateTime today) {
    final d = b.daysLeft(today);
    final c = d < 0 ? T.coral : (d <= 30 ? T.amber : (d <= 90 ? T.cyan : T.mint));
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Panel(
        border: c.withOpacity(.3),
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
        child: Row(children: [
          Container(width: 44, height: 44, alignment: Alignment.center,
            decoration: BoxDecoration(color: c.withOpacity(.15),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: c.withOpacity(.4))),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(d < 0 ? 'انتهت' : '$d',
                  style: T.ts(d < 0 ? 9 : 15, w: FontWeight.w900, c: c, tabular: true)),
              if (d >= 0) Text('يوم', style: T.ts(8, c: c, w: FontWeight.w700)),
            ])),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.productName, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: T.ts(13, w: FontWeight.w800)),
            const SizedBox(height: 3),
            Text(b.number, style: T.ts(10, c: T.faint, w: FontWeight.w600, tabular: true)),
            const SizedBox(height: 5),
            Wrap(spacing: 6, children: [
              Pill(dateNum(b.expiry), c, icon: Icons.event_rounded),
              Pill('${qty(b.quantity)} وحدة', T.dim),
              Pill(compact(b.value), T.azure),
            ]),
          ])),
        ]),
      ),
    );
  }
}