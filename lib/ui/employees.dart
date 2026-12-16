import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/ops_models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'widgets.dart';

class EmployeesScreen extends StatefulWidget {
  const EmployeesScreen({super.key});
  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen> {
  final _search = TextEditingController();
  String _filter = 'all';
  late Future<List<Employee>> _f;

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _search.dispose(); super.dispose(); }
  void _load() {
    _f = context.read<Session>().ops!
        .employees(search: _search.text, filter: _filter);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('👥 الموظفون والرواتب'),
          backgroundColor: T.ink.withOpacity(.82)),
      body: Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          decoration: BoxDecoration(color: T.ink2.withOpacity(.75),
              border: Border(bottom: BorderSide(color: T.line.withOpacity(.8)))),
          child: Column(children: [
            SizedBox(height: 42, child: TextField(
              controller: _search,
              onChanged: (_) => setState(_load),
              decoration: InputDecoration(
                hintText: 'اسم · كود · وظيفة · هاتف',
                prefixIcon: const Icon(Icons.search_rounded, size: 19),
                suffixIcon: _search.text.isEmpty ? null : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 17),
                  onPressed: () { _search.clear(); setState(_load); }),
                contentPadding: const EdgeInsets.symmetric(vertical: 8)))),
            const SizedBox(height: 9),
            ChipRow(value: _filter, color: T.cyan,
              onChanged: (v) => setState(() { _filter = v; _load(); }),
              options: const [('all', 'الكل'), ('due', 'له مستحقات'),
                ('debt', 'عليه سلف'), ('active', 'نشط'), ('inactive', 'غير نشط')]),
          ]),
        ),
        Expanded(child: RefreshIndicator(
          onRefresh: () async {
            HapticFeedback.mediumImpact(); setState(_load);
            await _f.catchError((_) => <Employee>[]);
          },
          color: T.cyan, backgroundColor: T.surface2,
          child: FutureBuilder<List<Employee>>(
            future: _f,
            builder: (ctx, s) {
              if (s.connectionState != ConnectionState.done) return const SkeletonList();
              if (s.hasError) {
                return ErrorView(message: s.error.toString(), onRetry: () => setState(_load));
              }
              final l = s.data!;
              if (l.isEmpty) {
                return ListView(children: const [SizedBox(height: 70),
                  EmptyView(title: 'لا موظفين مطابقين', icon: Icons.groups_rounded)]);
              }
              final due = l.where((e) => e.balance > 0.009).fold(0.0, (a, b) => a + b.balance);
              final debt = l.where((e) => e.balance < -0.009).fold(0.0, (a, b) => a - b.balance);
              final payroll = l.where((e) => e.active).fold(0.0, (a, b) => a + b.salary);
              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
                children: [
                  Panel(border: T.cyan.withOpacity(.35),
                    child: Row(children: [
                      Expanded(child: _s('موظفون', '${l.length}', T.text)),
                      Expanded(child: _s('رواتب شهرية', compact(payroll), T.azure)),
                      Expanded(child: _s('مستحقات لهم', compact(due), T.mint)),
                      Expanded(child: _s('سلف عليهم', compact(debt), T.coral)),
                    ])),
                  const SizedBox(height: 12),
                  Align(alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () {
                        final csv = toCsv(
                          ['الكود', 'الاسم', 'الوظيفة', 'القسم', 'الهاتف', 'الراتب',
                           'السلف', 'المستحق', 'الرصيد', 'الحالة'],
                          l.map((e) => [e.code, e.name, e.position, e.department, e.phone,
                              e.salary, e.advances, e.earned, e.balance,
                              e.active ? 'نشط' : 'غير نشط']).toList());
                        copyExport(context, csv, 'employees.csv');
                      },
                      child: const Pill('تصدير CSV', T.mint, icon: Icons.table_view_rounded))),
                  const SizedBox(height: 12),
                  for (final e in l) _card(e),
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

  Widget _card(Employee e) {
    final c = e.balance > 0.009 ? T.mint : (e.balance < -0.009 ? T.coral : T.dim);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        onTap: () => _detail(e.id),
        border: c.withOpacity(.3),
        padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 38, height: 38, alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  T.cyan.withOpacity(.28), T.azure.withOpacity(.10)]),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: T.cyan.withOpacity(.35))),
              child: Text(e.name.characters.take(1).toString(),
                  style: T.ts(16, w: FontWeight.w900, c: T.cyan))),
            const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: T.ts(13.5, w: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('${e.code} · ${e.position.isEmpty ? '—' : e.position}',
                  style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
            ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(money0(e.balance.abs(), symbol: false),
                  style: T.ts(15, w: FontWeight.w900, c: c, tabular: true)),
              Text(e.balance > 0.009 ? 'مستحق له'
                  : (e.balance < -0.009 ? 'سلف عليه' : 'متوازن'),
                  style: T.ts(9.5, c: T.faint, w: FontWeight.w700)),
            ]),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Pill('راتب ${compact(e.salary)}', T.azure, icon: Icons.payments_rounded),
            if (e.advances > 0) Pill('سلف ${compact(e.advances)}', T.coral),
            if (e.extras > 0) Pill('إضافات ${compact(e.extras)}', T.violet),
            if (e.department.isNotEmpty) Pill(e.department, T.dim),
            Pill(e.active ? 'نشط' : 'غير نشط', e.active ? T.mint : T.faint),
            if (e.lastPaid != null)
              Pill('آخر صرف ${dateShort(e.lastPaid)}', T.cyan, icon: Icons.event_available_rounded),
          ]),
        ]),
      ),
    );
  }

  Future<void> _detail(int id) async {
    final ops = context.read<Session>().ops!;
    await sheet<void>(context, title: 'ملف الموظف',
      child: FutureBuilder<EmployeeDetail>(
        future: ops.employee(id),
        builder: (ctx, s) {
          if (s.connectionState != ConnectionState.done) return const LoadingView();
          if (s.hasError) {
            return ErrorView(message: s.error.toString(), onRetry: () => Navigator.pop(ctx));
          }
          final d = s.data!;
          final e = d.employee;
          final c = e.balance > 0.009 ? T.mint : (e.balance < -0.009 ? T.coral : T.azure);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 26), children: [
            Panel(
              gradient: LinearGradient(colors: [c.withOpacity(.22), T.surface2],
                  begin: Alignment.topRight, end: Alignment.bottomLeft),
              border: c.withOpacity(.45),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(e.name, style: T.ts(19, w: FontWeight.w900)),
                const SizedBox(height: 3),
                Text('${e.code} · ${e.position}',
                    style: T.ts(12.5, c: T.dim, w: FontWeight.w700)),
                if (e.phone.isNotEmpty)
                  Text(e.phone, style: T.ts(11.5, c: T.faint, tabular: true)),
                const SizedBox(height: 14),
                Text(e.balance > 0.009 ? 'صافي المستحق للموظف'
                    : (e.balance < -0.009 ? 'صافي السلف على الموظف' : 'الرصيد متوازن'),
                    style: T.ts(10.5, c: T.faint, w: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(money(e.balance.abs()),
                    style: T.ts(28, w: FontWeight.w900, c: c, tabular: true)),
                const SizedBox(height: 12),
                Wrap(spacing: 7, runSpacing: 7, children: [
                  Pill('راتب ${money(e.salary)}', T.azure, icon: Icons.payments_rounded),
                  Pill('استحقاقات ${compact(e.earned)}', T.mint),
                  Pill('مصروف ${compact(e.paidOut)}', T.violet),
                  Pill('سلف ${compact(e.advances)}', T.coral),
                  if (e.hireDate != null)
                    Pill('تعيين ${dateNum(e.hireDate)}', T.dim, icon: Icons.event_rounded),
                ]),
              ]),
            ),
            const SizedBox(height: 16),
            SectionTitle('سجل الحركات', hint: '${d.txns.length} حركة'),
            if (d.txns.isEmpty)
              const Panel(child: EmptyView(title: 'لا حركات لهذا الموظف',
                  icon: Icons.receipt_long_rounded))
            else
              Panel(padding: const EdgeInsets.all(4), child: Column(children: [
                for (var i = 0; i < d.txns.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: T.line.withOpacity(.5)),
                  ListTile(dense: true,
                    leading: Icon(d.txns[i].incoming
                        ? Icons.south_west_rounded : Icons.north_east_rounded,
                        size: 18, color: d.txns[i].incoming ? T.mint : T.coral),
                    title: Text(money(d.txns[i].amount.abs()),
                        style: T.ts(12.5, w: FontWeight.w800, tabular: true,
                            c: d.txns[i].incoming ? T.mint : T.coral)),
                    subtitle: Text('${d.txns[i].label}'
                        '${d.txns[i].description.isEmpty ? '' : ' · ${d.txns[i].description}'}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(dateShort(d.txns[i].date),
                            style: T.ts(10, c: T.dim, w: FontWeight.w700)),
                        Text(compact(d.txns[i].partyBalanceAfter),
                            style: T.ts(9.5, c: T.faint, w: FontWeight.w700, tabular: true)),
                      ])),
                ],
              ])),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () {
                final csv = toCsv(
                  ['التاريخ', 'النوع', 'الوصف', 'المبلغ', 'الرصيد بعد'],
                  d.txns.map((t) => [dateTimeShort(t.date), t.label, t.description,
                      t.amount, t.partyBalanceAfter]).toList());
                copyExport(context, csv, '${e.code}_statement.csv');
              },
              icon: const Icon(Icons.table_view_rounded, size: 18),
              label: const Text('تصدير كشف حساب الموظف')),
          ]);
        },
      ));
  }
}