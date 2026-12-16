import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/local.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'sheets.dart';
import 'widgets.dart';

class InvoicesScreen extends StatefulWidget {
  final String initialDue;
  const InvoicesScreen({super.key, this.initialDue = 'all'});
  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  final _q = InvoiceQuery();
  final _search = TextEditingController();
  late Future<Page<Invoice>> _f;
  final Set<int> _sel = {};
  bool _selecting = false;

  @override
  void initState() {
    super.initState();
    _q.due = widget.initialDue;
    if (_q.due != 'all') _q.status = 'unpaid';
    _load();
  }

  @override
  void dispose() { _search.dispose(); super.dispose(); }

  void _load() { _f = context.read<Session>().repo!.invoices(_q.copy()); }

  Future<void> _refresh() async {
    HapticFeedback.mediumImpact();
    setState(_load);
    await _f.catchError((_) => Page<Invoice>([], 0, 1, 25));
  }

  void _apply(void Function() change) {
    setState(() { change(); _q.page = 1; _sel.clear(); _load(); });
  }

  void _clearAll() {
    _search.clear();
    _apply(() {
      _q.search = ''; _q.status = 'all'; _q.due = 'all';
      _q.customerId = null; _q.from = null; _q.to = null;
    });
  }

  Widget _searchField() {
    return SizedBox(
      height: 42,
      child: TextField(
        controller: _search,
        onChanged: (v) => _apply(() => _q.search = v),
        decoration: InputDecoration(
          hintText: 'رقم فاتورة · اسم عميل · هاتف',
          prefixIcon: const Icon(Icons.search_rounded, size: 19),
          suffixIcon: _q.search.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 17),
                  onPressed: () {
                    _search.clear();
                    _apply(() => _q.search = '');
                  },
                ),
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final local = context.watch<LocalStore>();
    final today = dayOnly(DateTime.now());
    final views = local.views.where((v) => v.screen == 'invoices').toList();

    return Column(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        decoration: BoxDecoration(
          color: T.ink2.withOpacity(.75),
          border: Border(bottom: BorderSide(color: T.line.withOpacity(.8)))),
        child: Column(children: [
          Row(children: [
            Expanded(child: _searchField()),
            const SizedBox(width: 8),
            _iconBtn(Icons.sort_rounded, _sortSheet),
            const SizedBox(width: 6),
            _iconBtn(Icons.bookmark_add_rounded, _saveViewSheet,
                color: _q.isFiltered ? T.amber : T.dim),
          ]),
          const SizedBox(height: 9),
          ChipRow(
            value: _q.due,
            onChanged: (v) => _apply(() {
              _q.due = v;
              if (v != 'all' && _q.status == 'all') _q.status = 'unpaid';
            }),
            options: const [
              ('all', 'الكل'), ('overdue', 'متأخرة'), ('today', 'اليوم'),
              ('tomorrow', 'غداً'), ('week', 'أسبوع'), ('month', 'شهر'),
              ('nodate', 'بدون موعد'),
            ],
          ),
          const SizedBox(height: 7),
          Row(children: [
            Expanded(child: ChipRow(
              value: _q.status, color: T.mint,
              onChanged: (v) => _apply(() => _q.status = v),
              options: const [('all', 'كل الحالات'), ('unpaid', 'غير مدفوعة'),
                ('partial', 'جزئية'), ('paid', 'مدفوعة'), ('pending', 'معلقة')])),
            if (_q.isFiltered) ...[
              const SizedBox(width: 6),
              _iconBtn(Icons.filter_alt_off_rounded, () {
                _clearAll();
                toast(context, 'تم مسح كل الفلاتر',
                    color: T.dim, icon: Icons.filter_alt_off_rounded);
              }, color: T.coral),
            ],
          ]),
          if (views.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(height: 30,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: views.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () {
                    _search.text = (views[i].filters['search'] ?? '').toString();
                    _apply(() => _q.fromJson(views[i].filters));
                    toast(context, 'تم تطبيق «${views[i].name}»');
                  },
                  onLongPress: () => _viewActions(views[i]),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: T.violet.withOpacity(.14),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: T.violet.withOpacity(.45))),
                    child: Row(children: [
                      const Icon(Icons.bookmark_rounded, size: 12, color: T.violet),
                      const SizedBox(width: 5),
                      Text(views[i].name,
                          style: T.ts(10.5, w: FontWeight.w800, c: T.violet)),
                    ]),
                  ),
                ),
              )),
          ],
        ]),
      ),

      if (_selecting)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          color: T.azure.withOpacity(.14),
          child: Row(children: [
            Text('${_sel.length} محددة', style: T.ts(12.5, w: FontWeight.w800)),
            const Spacer(),
            TextButton(onPressed: () => setState(() { _sel.clear(); _selecting = false; }),
                child: const Text('إلغاء')),
            const SizedBox(width: 4),
            FilledButton.icon(
              onPressed: _sel.isEmpty ? null : _exportSelected,
              icon: const Icon(Icons.table_view_rounded, size: 16),
              label: const Text('تصدير')),
          ]),
        ),

      Expanded(child: RefreshIndicator(
        onRefresh: _refresh, color: T.azure, backgroundColor: T.surface2,
        child: FutureBuilder<Page<Invoice>>(
          future: _f,
          builder: (ctx, snap) {
            if (snap.connectionState != ConnectionState.done) return const SkeletonList();
            if (snap.hasError) {
              return ErrorView(message: snap.error.toString(), onRetry: () => setState(_load));
            }
            final p = snap.data!;
            if (p.items.isEmpty) {
              return ListView(children: [
                const SizedBox(height: 60),
                EmptyView(title: 'لا فواتير مطابقة',
                    hint: 'جرّب توسيع الفترة أو مسح الفلاتر.',
                    icon: Icons.receipt_long_rounded,
                    action: _q.isFiltered
                        ? OutlinedButton.icon(
                            onPressed: _clearAll,
                            icon: const Icon(Icons.filter_alt_off_rounded, size: 17),
                            label: const Text('مسح الفلاتر'))
                        : null),
              ]);
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 110),
              children: [
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: T.azure.withOpacity(.35),
                  child: Row(children: [
                    Expanded(child: _sum('فواتير', '${p.total}', T.text)),
                    Expanded(child: _sum('الإجمالي', compact(p.sums['total'] ?? 0), T.azure)),
                    Expanded(child: _sum('مدفوع', compact(p.sums['paid'] ?? 0), T.mint)),
                    Expanded(child: _sum('متبقي', compact(p.sums['remaining'] ?? 0), T.coral)),
                  ]),
                ),
                const SizedBox(height: 12),
                for (final inv in p.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: GestureDetector(
                      onLongPress: () {
                        HapticFeedback.selectionClick();
                        setState(() { _selecting = true; _sel.add(inv.id); });
                      },
                      child: InvoiceCard(
                        inv: inv, today: today,
                        selecting: _selecting, selected: _sel.contains(inv.id),
                        watched: local.isWatched('invoice:${inv.id}'),
                        onTap: () {
                          if (_selecting) {
                            setState(() {
                              if (_sel.contains(inv.id)) {
                                _sel.remove(inv.id);
                              } else {
                                _sel.add(inv.id);
                              }
                              if (_sel.isEmpty) _selecting = false;
                            });
                          } else {
                            openInvoice(context, inv.id);
                          }
                        }),
                    ),
                  ),
                const SizedBox(height: 6),
                _pager(p),
              ],
            );
          },
        ),
      )),
    ]);
  }

  Widget _sum(String k, String v, Color c) => Column(children: [
        Text(k, style: T.ts(9.5, c: T.faint, w: FontWeight.w800)),
        const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown,
            child: Text(v, style: T.ts(14, w: FontWeight.w900, c: c, tabular: true))),
      ]);

  Widget _iconBtn(IconData i, VoidCallback onTap, {Color color = T.dim}) =>
      Material(color: T.surface2.withOpacity(.8),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap,
          child: Container(width: 42, height: 42,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
                border: Border.all(color: T.line)),
            child: Icon(i, size: 19, color: color))));

  Widget _pager(Page<Invoice> p) => Row(children: [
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
      ]);

  void _sortSheet() {
    sheet<void>(context, title: 'الترتيب', child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        for (final entry in const [
          ('date', 'تاريخ الفاتورة'), ('due', 'تاريخ الاستحقاق'),
          ('total', 'الإجمالي'), ('remaining', 'المتبقي'),
          ('profit', 'الربح'), ('customer', 'اسم العميل'), ('number', 'رقم الفاتورة'),
        ])
          RadioListTile<String>(
            value: entry.$1, groupValue: _q.sort,
            activeColor: T.azure,
            title: Text(entry.$2, style: T.ts(13, w: FontWeight.w700)),
            onChanged: (v) { Navigator.pop(context); _apply(() => _q.sort = v!); }),
        Divider(color: T.line),
        LabeledSwitch(label: 'ترتيب تنازلي', value: _q.desc,
            onChanged: (v) { Navigator.pop(context); _apply(() => _q.desc = v); }),
        const SizedBox(height: 12),
        MiniField(label: 'عدد الصفوف', child: DropdownBox<int>(
          value: _q.perPage,
          items: const [(10, '10'), (25, '25'), (50, '50'), (100, '100')],
          onChanged: (v) { Navigator.pop(context); _apply(() => _q.perPage = v); })),
      ]));
  }

  void _saveViewSheet() {
    final c = TextEditingController(text: 'عرض ${DateTime.now().day}/${DateTime.now().month}');
    sheet<void>(context, title: 'حفظ العرض الحالي', child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 26),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Panel(padding: const EdgeInsets.all(12), border: T.violet.withOpacity(.4),
          child: Row(children: [
            const Icon(Icons.info_outline_rounded, color: T.violet, size: 18),
            const SizedBox(width: 9),
            Expanded(child: Text('يُحفظ محلياً على جهازك — يعطيك وصول سريع لنفس الفلاتر.',
                style: T.ts(11.5, c: T.dim, w: FontWeight.w600))),
          ])),
        const SizedBox(height: 14),
        TextField(controller: c, autofocus: true,
            decoration: const InputDecoration(labelText: 'اسم العرض')),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () {
            context.read<LocalStore>().addView(
                c.text.trim().isEmpty ? 'عرض' : c.text.trim(),
                'invoices', _q.toJson());
            Navigator.pop(context);
            HapticFeedback.mediumImpact();
            toast(context, 'تم حفظ العرض');
          },
          icon: const Icon(Icons.bookmark_added_rounded, size: 18),
          label: const Text('حفظ')),
      ])));
  }

  void _viewActions(SavedView v) {
    final rename = TextEditingController(text: v.name);
    sheet<void>(context, title: v.name, child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 26),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: rename,
            decoration: const InputDecoration(labelText: 'إعادة تسمية')),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: FilledButton.icon(
            onPressed: () {
              context.read<LocalStore>().renameView(v.id, rename.text.trim());
              Navigator.pop(context);
              toast(context, 'تم تحديث الاسم');
            },
            icon: const Icon(Icons.save_rounded, size: 17), label: const Text('حفظ'))),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
                foregroundColor: T.coral, side: BorderSide(color: T.coral.withOpacity(.6))),
            onPressed: () {
              final removed = context.read<LocalStore>().removeView(v.id);
              Navigator.pop(context);
              if (removed != null) {
                toast(context, 'تم حذف «${removed.name}»', color: T.coral,
                    icon: Icons.delete_rounded, actionLabel: 'تراجع',
                    onAction: () => context.read<LocalStore>().undo());
              }
            },
            icon: const Icon(Icons.delete_rounded, size: 17), label: const Text('حذف'))),
        ]),
      ])));
  }

  Future<void> _exportSelected() async {
    final page = await _f;
    final rows = page.items.where((e) => _sel.contains(e.id)).map((e) => [
      e.number, e.customerName, dateNum(e.date), dateNum(e.due),
      e.total, e.paid, e.remaining, e.statusLabel]).toList();
    if (!mounted) return;
    await copyExport(context,
      toCsv(['رقم الفاتورة', 'العميل', 'التاريخ', 'الاستحقاق', 'الإجمالي', 'المدفوع', 'المتبقي', 'الحالة'], rows),
      'invoices_selected.csv');
    if (mounted) setState(() { _sel.clear(); _selecting = false; });
  }
}