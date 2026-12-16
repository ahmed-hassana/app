import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/models.dart';          // ✅ PartyKind
import '../core/ops_models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'inventory.dart';
import 'parties.dart';
import 'sheets.dart';
import 'widgets.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  String _kind = 'all';
  late Future<List<AlertItem>> _f;

  @override
  void initState() { super.initState(); _load(); }
  void _load() { _f = context.read<Session>().ops!.alerts(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('🔔 مركز التنبيهات'),
          backgroundColor: T.ink.withOpacity(.82),
          actions: [
            IconButton(onPressed: () { setState(_load); HapticFeedback.mediumImpact(); },
                icon: const Icon(Icons.refresh_rounded, size: 20)),
          ]),
      body: Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(color: T.ink2.withOpacity(.75),
              border: Border(bottom: BorderSide(color: T.line.withOpacity(.8)))),
          child: ChipRow(value: _kind, color: T.amber,
            onChanged: (v) => setState(() => _kind = v),
            options: const [('all', 'الكل'), ('expiry', '⏳ صلاحية'),
              ('stock', '📦 مخزون'), ('overdue', '💰 متأخرات'), ('credit', '💳 ائتمان')]),
        ),
        Expanded(child: RefreshIndicator(
          onRefresh: () async { setState(_load); await _f.catchError((_) => <AlertItem>[]); },
          color: T.amber, backgroundColor: T.surface2,
          child: FutureBuilder<List<AlertItem>>(
            future: _f,
            builder: (ctx, s) {
              if (s.connectionState != ConnectionState.done) return const SkeletonList();
              if (s.hasError) {
                return ErrorView(message: s.error.toString(), onRetry: () => setState(_load));
              }
              var l = s.data!;
              final all = l;
              if (_kind != 'all') l = l.where((a) => a.kind.name == _kind).toList();
              if (l.isEmpty) {
                return ListView(children: const [SizedBox(height: 70),
                  EmptyView(title: 'مفيش تنبيهات 🎉', hint: 'كل حاجة تحت السيطرة.',
                      icon: Icons.verified_rounded)]);
              }
              final danger = all.where((a) => a.severity == 2).length;
              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
                children: [
                  Panel(
                    gradient: LinearGradient(colors: [
                      T.coral.withOpacity(.20), T.amber.withOpacity(.10)],
                        begin: Alignment.topRight, end: Alignment.bottomLeft),
                    border: T.coral.withOpacity(.45),
                    child: Row(children: [
                      Expanded(child: _s('إجمالي', '${all.length}', T.text)),
                      Expanded(child: _s('حرج', '$danger', T.coral)),
                      Expanded(child: _s('تحذير', '${all.length - danger}', T.amber)),
                      Expanded(child: _s('معروض', '${l.length}', T.azure)),
                    ])),
                  const SizedBox(height: 12),
                  Align(alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () {
                        final csv = toCsv(
                          ['النوع', 'العنوان', 'التفاصيل', 'القيمة', 'الأيام', 'الخطورة'],
                          l.map((a) => [a.kindLabel, a.title, a.subtitle, a.value, a.days,
                              a.severity == 2 ? 'حرج' : 'تحذير']).toList());
                        copyExport(context, csv, 'alerts.csv');
                      },
                      child: const Pill('تصدير CSV', T.mint, icon: Icons.table_view_rounded))),
                  const SizedBox(height: 12),
                  for (final a in l) _card(a),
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
            child: Text(v, style: T.ts(15, w: FontWeight.w900, c: c, tabular: true))),
      ]);

  Widget _card(AlertItem a) {
    final c = a.severity == 2 ? T.coral : T.amber;
    final icon = {
      AlertKind.expiry: Icons.event_busy_rounded,
      AlertKind.stock: Icons.inventory_2_rounded,
      AlertKind.overdue: Icons.payments_rounded,
      AlertKind.credit: Icons.credit_score_rounded,
    }[a.kind]!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        border: c.withOpacity(.35),
        onTap: () => _open(a),
        padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 38, height: 38, alignment: Alignment.center,
            decoration: BoxDecoration(color: c.withOpacity(.16),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.withOpacity(.4))),
            child: Icon(icon, size: 19, color: c)),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: T.ts(13.5, w: FontWeight.w800, h: 1.25)),
            const SizedBox(height: 4),
            Text(a.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
            const SizedBox(height: 7),
            Wrap(spacing: 6, runSpacing: 6, children: [
              Pill(a.kindLabel, c),
              if (a.kind == AlertKind.expiry)
                Pill(a.days < 0 ? 'انتهت منذ ${-a.days} يوم' : 'باقي ${a.days} يوم', c)
              else if (a.value > 0)
                Pill(money0(a.value), T.dim),
            ]),
          ])),
          const Icon(Icons.chevron_left_rounded, size: 18, color: T.faint),
        ]),
      ),
    );
  }

  void _open(AlertItem a) {
    if (a.refId == null) return;
    switch (a.refType) {
      case 'invoice':
        openInvoice(context, a.refId!);
        break;
      case 'customer':
        openParty(context, PartyKind.customer, a.refId!);
        break;
      case 'product':
        // ✅ فتح صفحة المخزون مع بحث تلقائي باسم المنتج
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => InventoryScreen(initialSearch: a.title),
          ),
        );
        break;
      default:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PartiesScreen()),
        );
    }
  }
}