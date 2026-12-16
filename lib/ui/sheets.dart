import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/local.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'charts.dart';
import 'widgets.dart';

Future<void> openInvoice(BuildContext context, int id) async {
  final repo = context.read<Session>().repo!;
  final local = context.read<LocalStore>();
  await sheet(context, title: 'تفاصيل الفاتورة',
    child: FutureBuilder<InvoiceDetail>(
      future: repo.invoice(id),
      builder: (ctx, snap) {
        if (snap.connectionState != ConnectionState.done) return const LoadingView();
        if (snap.hasError) {
          return ErrorView(message: snap.error.toString(), onRetry: () => Navigator.pop(ctx));
        }
        return _InvoiceBody(detail: snap.data!, local: local);
      },
    ));
}

class _InvoiceBody extends StatefulWidget {
  final InvoiceDetail detail;
  final LocalStore local;
  const _InvoiceBody({required this.detail, required this.local});
  @override
  State<_InvoiceBody> createState() => _InvoiceBodyState();
}

class _InvoiceBodyState extends State<_InvoiceBody> {
  late final TextEditingController _note =
      TextEditingController(text: widget.local.note('invoice:${widget.detail.invoice.id}'));
  bool _editing = false;

  @override
  void dispose() { _note.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final d = widget.detail;
    final inv = d.invoice;
    final today = dayOnly(DateTime.now());
    final key = 'invoice:${inv.id}';
    final watched = context.watch<LocalStore>().isWatched(key);
    final accent = inv.isPaid ? T.mint : (inv.isOverdue(today) ? T.coral : T.azure);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 26),
      children: [
        Panel(
          gradient: LinearGradient(colors: [accent.withOpacity(.24), T.surface2],
              begin: Alignment.topRight, end: Alignment.bottomLeft),
          border: accent.withOpacity(.45),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(inv.number, style: T.ts(19, w: FontWeight.w900, tabular: true)),
                const SizedBox(height: 3),
                Text(inv.customerName, style: T.ts(13.5, c: T.dim, w: FontWeight.w700)),
                if (inv.customerPhone.isNotEmpty)
                  Text(inv.customerPhone, style: T.ts(11.5, c: T.faint, tabular: true)),
              ])),
              IconButton(
                onPressed: () {
                  final added = context.read<LocalStore>().toggleWatch(key);
                  HapticFeedback.selectionClick();
                  toast(context, added ? 'أُضيفت للمتابعة' : 'أُزيلت من المتابعة',
                      color: added ? T.amber : T.dim,
                      icon: added ? Icons.star_rounded : Icons.star_border_rounded,
                      actionLabel: 'تراجع',
                      onAction: () => context.read<LocalStore>().undo());
                },
                icon: Icon(watched ? Icons.star_rounded : Icons.star_border_rounded,
                    color: watched ? T.amber : T.dim, size: 24)),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _kv('الإجمالي', money(inv.total), T.text)),
              Expanded(child: _kv('المدفوع', money(inv.paid), T.mint)),
              Expanded(child: _kv('المتبقي', money(inv.remaining),
                  inv.isPaid ? T.dim : T.coral)),
            ]),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(children: [
                Container(height: 8, color: T.line.withOpacity(.6)),
                FractionallySizedBox(
                  widthFactor: inv.total <= 0 ? 0 : (inv.paid / inv.total).clamp(0.0, 1.0),
                  child: Container(height: 8, decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [T.mint, T.cyan])))),
              ]),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 7, runSpacing: 7, children: [
              StatusPill(inv, today),
              Pill(inv.paymentLabel, T.violet, icon: Icons.payments_rounded),
              Pill('تاريخ ${dateNum(inv.date)}', T.dim, icon: Icons.event_rounded),
              if (inv.due != null)
                Pill('استحقاق ${dateNum(inv.due)}',
                    inv.isOverdue(today) ? T.coral : T.amber, icon: Icons.alarm_rounded),
              if (inv.lastPayment != null)
                Pill('آخر دفعة ${dateNum(inv.lastPayment)}', T.cyan, icon: Icons.history_rounded),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        SectionTitle('الأصناف', hint: '${d.lines.length} صنف'),
        Panel(
          padding: const EdgeInsets.all(4),
          child: Column(children: [
            for (var i = 0; i < d.lines.length; i++) ...[
              if (i > 0) Divider(height: 1, color: T.line.withOpacity(.55)),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(width: 24, height: 24, alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: T.chart[i % T.chart.length].withOpacity(.16),
                      borderRadius: BorderRadius.circular(7)),
                    child: Text('${i + 1}', style: T.ts(10,
                        w: FontWeight.w900, c: T.chart[i % T.chart.length]))),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.lines[i].name, style: T.ts(12.5, w: FontWeight.w700)),
                      const SizedBox(height: 3),
                      Text('${qty(d.lines[i].quantity)} ${d.lines[i].unit} × '
                          '${money(d.lines[i].price, symbol: false)}'
                          '${d.lines[i].discount > 0 ? '  −${money(d.lines[i].discount, symbol: false)}' : ''}',
                          style: T.ts(10.5, c: T.faint, w: FontWeight.w600, tabular: true)),
                    ])),
                  const SizedBox(width: 8),
                  Text(money0(d.lines[i].total, symbol: false),
                      style: T.ts(13, w: FontWeight.w800, tabular: true)),
                ]),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 14),
        Panel(
          child: Column(children: [
            _row('الإجمالي الفرعي', money(d.subtotal)),
            if (d.discount > 0) _row('الخصم', '−${money(d.discount)}', color: T.coral),
            if (d.tax > 0) _row('الضريبة (${d.taxRate.toStringAsFixed(0)}%)', money(d.tax)),
            Divider(color: T.line),
            _row('الإجمالي النهائي', money(inv.total), bold: true),
            if (d.cost > 0) ...[
              _row('التكلفة', money(d.cost), color: T.dim),
              _row('الربح', money(inv.profit),
                  color: inv.profit >= 0 ? T.mint : T.coral, bold: true),
            ],
          ]),
        ),
        if (d.payments.isNotEmpty) ...[
          const SizedBox(height: 16),
          SectionTitle('سجل الدفعات', hint: '${d.payments.length} حركة'),
          Panel(padding: const EdgeInsets.all(4), child: Column(children: [
            for (var i = 0; i < d.payments.length; i++) ...[
              if (i > 0) Divider(height: 1, color: T.line.withOpacity(.55)),
              ListTile(
                dense: true,
                leading: const Icon(Icons.payments_rounded, color: T.mint, size: 19),
                title: Text(money(d.payments[i].amount.abs()),
                    style: T.ts(13, w: FontWeight.w800, c: T.mint, tabular: true)),
                subtitle: Text(d.payments[i].description.isEmpty
                    ? 'دفعة' : d.payments[i].description,
                    style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
                trailing: Text(dateTimeShort(d.payments[i].date),
                    style: T.ts(10.5, c: T.dim, w: FontWeight.w700, tabular: true)),
              ),
            ],
          ])),
        ],
        const SizedBox(height: 16),
        SectionTitle('ملاحظة محلية', hint: 'تُحفظ على جهازك فقط',
          action: TextButton.icon(
            onPressed: () => setState(() => _editing = !_editing),
            icon: Icon(_editing ? Icons.close_rounded : Icons.edit_note_rounded, size: 17),
            label: Text(_editing ? 'إلغاء' : 'تعديل'))),
        if (_editing)
          Column(children: [
            TextField(controller: _note, maxLines: 3,
                decoration: const InputDecoration(hintText: 'اكتب ملاحظة عن هذه الفاتورة…')),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: FilledButton.icon(
                onPressed: () {
                  context.read<LocalStore>().setNote(key, _note.text);
                  setState(() => _editing = false);
                  HapticFeedback.mediumImpact();
                  toast(context, 'تم حفظ الملاحظة محلياً');
                },
                icon: const Icon(Icons.save_rounded, size: 18),
                label: const Text('حفظ'))),
            ]),
          ])
        else
          Panel(
            padding: const EdgeInsets.all(14),
            child: Text(context.watch<LocalStore>().note(key).isEmpty
                ? 'لا توجد ملاحظات — اضغط تعديل لإضافة واحدة.'
                : context.watch<LocalStore>().note(key),
                style: T.ts(12.5, c: T.dim, w: FontWeight.w600))),
        if (d.notes.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionTitle('ملاحظات الفاتورة (من السيرفر)'),
          Panel(child: Text(d.notes, style: T.ts(12.5, c: T.dim, w: FontWeight.w600))),
        ],
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () {
            final csv = toCsv(
              ['رقم الفاتورة', 'العميل', 'التاريخ', 'الاستحقاق', 'الصنف', 'الكمية', 'السعر', 'الإجمالي'],
              d.lines.map((l) => [inv.number, inv.customerName, dateNum(inv.date),
                  dateNum(inv.due), l.name, l.quantity, l.price, l.total]).toList());
            copyExport(context, csv, '${inv.number}.csv');
          },
          icon: const Icon(Icons.table_view_rounded, size: 18),
          label: const Text('تصدير أصناف الفاتورة CSV')),
      ],
    );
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

  Widget _row(String k, String v, {Color? color, bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(k, style: T.ts(12, c: T.dim, w: FontWeight.w600))),
          Text(v, style: T.ts(bold ? 14 : 12.5,
              w: bold ? FontWeight.w900 : FontWeight.w700,
              c: color ?? T.text, tabular: true)),
        ]),
      );
}

Future<void> openParty(BuildContext context, PartyKind kind, int id) async {
  final repo = context.read<Session>().repo!;
  await sheet(context,
    title: kind == PartyKind.customer ? 'ملف العميل' : 'ملف المورد',
    child: FutureBuilder<PartyDetail>(
      future: repo.party(kind, id),
      builder: (ctx, snap) {
        if (snap.connectionState != ConnectionState.done) return const LoadingView();
        if (snap.hasError) {
          return ErrorView(message: snap.error.toString(), onRetry: () => Navigator.pop(ctx));
        }
        return _PartyBody(d: snap.data!);
      },
    ));
}

class _PartyBody extends StatelessWidget {
  final PartyDetail d;
  const _PartyBody({required this.d});
  @override
  Widget build(BuildContext context) {
    final p = d.party;
    final today = dayOnly(DateTime.now());
    final key = '${p.kind.name}:${p.id}';
    final watched = context.watch<LocalStore>().isWatched(key);
    final accent = p.balance > 0.009 ? T.coral : (p.balance < -0.009 ? T.mint : T.azure);
    final overLimit = p.creditLimit > 0 && p.balance > p.creditLimit;

    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 26), children: [
      Panel(
        gradient: LinearGradient(colors: [accent.withOpacity(.22), T.surface2],
            begin: Alignment.topRight, end: Alignment.bottomLeft),
        border: accent.withOpacity(.45),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 46, height: 46, alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [accent.withOpacity(.35), accent.withOpacity(.1)]),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: accent.withOpacity(.4))),
              child: Icon(p.kind == PartyKind.customer
                  ? Icons.storefront_rounded : Icons.local_shipping_rounded,
                  color: accent, size: 22)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, style: T.ts(16.5, w: FontWeight.w900)),
              const SizedBox(height: 3),
              Text('${p.code}${p.phone.isEmpty ? '' : ' · ${p.phone}'}',
                  style: T.ts(11, c: T.dim, w: FontWeight.w600, tabular: true)),
            ])),
            IconButton(
              onPressed: () {
                final added = context.read<LocalStore>().toggleWatch(key);
                HapticFeedback.selectionClick();
                toast(context, added ? 'أُضيف للمتابعة' : 'أُزيل من المتابعة',
                    color: added ? T.amber : T.dim,
                    icon: added ? Icons.star_rounded : Icons.star_border_rounded,
                    actionLabel: 'تراجع',
                    onAction: () => context.read<LocalStore>().undo());
              },
              icon: Icon(watched ? Icons.star_rounded : Icons.star_border_rounded,
                  color: watched ? T.amber : T.dim, size: 24)),
          ]),
          const SizedBox(height: 15),
          Text(p.balance > 0.009 ? 'مستحق عليه' : (p.balance < -0.009 ? 'رصيد دائن' : 'الرصيد صفر'),
              style: T.ts(10.5, c: T.faint, w: FontWeight.w800)),
          const SizedBox(height: 3),
          Text(money(p.balance.abs()),
              style: T.ts(28, w: FontWeight.w900, c: accent, tabular: true)),
          const SizedBox(height: 12),
          Wrap(spacing: 7, runSpacing: 7, children: [
            if (p.tier.isNotEmpty) Pill(p.tier, T.violet, icon: Icons.workspace_premium_rounded),
            Pill(p.dealingLabel, T.cyan, icon: Icons.sell_rounded),
            Pill('${p.invoiceCount} فاتورة', T.dim, icon: Icons.receipt_long_rounded),
            if (p.unpaidCount > 0)
              Pill('${p.unpaidCount} غير مدفوعة', T.amber, icon: Icons.pending_actions_rounded),
            if (p.overdueCount > 0)
              Pill('${p.overdueCount} متأخرة · ${compact(p.overdueAmount)}', T.coral,
                  icon: Icons.warning_amber_rounded),
            if (overLimit)
              const Pill('تجاوز الحد الائتماني', T.coral, solid: true, icon: Icons.gpp_bad_rounded),
          ]),
          if (p.creditLimit > 0) ...[
            const SizedBox(height: 13),
            Row(children: [
              Text('الحد الائتماني', style: T.ts(10.5, c: T.faint, w: FontWeight.w800)),
              const Spacer(),
              Text('${compact(p.balance)} / ${compact(p.creditLimit)}',
                  style: T.ts(11, w: FontWeight.w800, tabular: true)),
            ]),
            const SizedBox(height: 6),
            ClipRRect(borderRadius: BorderRadius.circular(5),
              child: Stack(children: [
                Container(height: 7, color: T.line.withOpacity(.6)),
                FractionallySizedBox(
                  widthFactor: (p.balance / p.creditLimit).clamp(0.0, 1.0),
                  child: Container(height: 7, decoration: BoxDecoration(
                      gradient: LinearGradient(colors: overLimit
                          ? [T.coral, T.rose] : [T.azure, T.cyan])))),
              ])),
          ],
        ]),
      ),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: StatTile(label: 'إجمالي التعامل', value: compact(p.totalPurchases),
            icon: Icons.shopping_bag_rounded, color: T.azure)),
        const SizedBox(width: 10),
        Expanded(child: StatTile(label: 'المدفوع', value: compact(d.paidTotal),
            icon: Icons.task_alt_rounded, color: T.mint)),
        const SizedBox(width: 10),
        Expanded(child: StatTile(label: 'المتبقي', value: compact(d.remainingTotal),
            icon: Icons.hourglass_bottom_rounded, color: T.coral)),
      ]),
      if (d.invoices.isNotEmpty) ...[
        const SizedBox(height: 18),
        SectionTitle('الفواتير', hint: '${d.invoices.length} فاتورة'),
        for (final inv in d.invoices.take(20))
          Padding(padding: const EdgeInsets.only(bottom: 9),
            child: InvoiceCard(inv: inv, today: today,
                onTap: () => openInvoice(context, inv.id))),
      ],
      if (d.transactions.isNotEmpty) ...[
        const SizedBox(height: 12),
        SectionTitle('الحركات المالية', hint: '${d.transactions.length} حركة'),
        Panel(padding: const EdgeInsets.all(4), child: Column(children: [
          for (var i = 0; i < d.transactions.length && i < 25; i++) ...[
            if (i > 0) Divider(height: 1, color: T.line.withOpacity(.5)),
            ListTile(dense: true,
              leading: Icon(d.transactions[i].amount > 0
                  ? Icons.south_west_rounded : Icons.north_east_rounded,
                  color: d.transactions[i].amount > 0 ? T.mint : T.coral, size: 18),
              title: Text(money(d.transactions[i].amount.abs()),
                  style: T.ts(12.5, w: FontWeight.w800, tabular: true,
                      c: d.transactions[i].amount > 0 ? T.mint : T.coral)),
              subtitle: Text('${d.transactions[i].label}'
                  '${d.transactions[i].description.isEmpty ? '' : ' · ${d.transactions[i].description}'}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
              trailing: Text(dateShort(d.transactions[i].date),
                  style: T.ts(10.5, c: T.dim, w: FontWeight.w700))),
          ],
        ])),
      ],
      const SizedBox(height: 18),
      OutlinedButton.icon(
        onPressed: () {
          final csv = toCsv(
            ['الكود', 'الاسم', 'الهاتف', 'الرصيد', 'عدد الفواتير', 'غير مدفوعة', 'متأخر'],
            [[p.code, p.name, p.phone, p.balance, p.invoiceCount, p.unpaidCount, p.overdueAmount]]);
          copyExport(context, csv, '${p.code}.csv');
        },
        icon: const Icon(Icons.table_view_rounded, size: 18),
        label: const Text('تصدير بطاقة الطرف CSV')),
    ]);
  }
}