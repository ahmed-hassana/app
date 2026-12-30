import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/models.dart';
import '../core/notifications.dart';
import '../core/theme.dart';
import '../core/watcher.dart';
import 'parties.dart';
import 'purchases.dart';
import 'sheets.dart';
import 'widgets.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _ch = 'all';
  bool _scanning = false;

  Future<void> _scanNow() async {
    setState(() => _scanning = true);
    HapticFeedback.mediumImpact();
    final n = await EventWatcher.scan();
    if (!mounted) return;
    setState(() => _scanning = false);
    toast(context, n > 0 ? '✅ $n إشعار جديد' : 'مفيش جديد دلوقتي',
        color: n > 0 ? T.mint : T.dim,
        icon: n > 0
            ? Icons.notifications_active_rounded
            : Icons.check_circle_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<EvStore>();
    var list = store.items;
    if (_ch != 'all') list = list.where((e) => e.channel == _ch).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('🔔 مركز الإشعارات'),
        backgroundColor: T.ink.withOpacity(.82),
        actions: [
          IconButton(
            tooltip: 'فحص الآن',
            onPressed: _scanning ? null : _scanNow,
            icon: _scanning
                ? const SizedBox(
                    width: 17, height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh_rounded, size: 20)),
          IconButton(
            tooltip: 'تعليم الكل مقروء',
            onPressed: store.unread == 0 ? null : () => store.markAllRead(),
            icon: const Icon(Icons.done_all_rounded, size: 20)),
          IconButton(
            tooltip: 'الإعدادات',
            onPressed: _settings,
            icon: const Icon(Icons.tune_rounded, size: 20)),
        ],
      ),
      body: Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
              color: T.ink2.withOpacity(.75),
              border: Border(bottom: BorderSide(color: T.line.withOpacity(.8)))),
          child: ChipRow(
            value: _ch,
            color: T.azure,
            onChanged: (v) => setState(() => _ch = v),
            options: const [
              ('all', 'الكل'),
              ('sales', '🧾 بيع'),
              ('purchases', '🛒 شراء'),
              ('money', '💰 خزينة'),
              ('stock', '📦 مخزون'),
              ('expiry', '⏰ صلاحية'),
              ('overdue', '💸 متأخرات'),
              ('parties', '👥 أطراف'),
              ('hr', '👤 موظفون'),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? ListView(children: [
                  const SizedBox(height: 70),
                  EmptyView(
                    title: 'مفيش إشعارات',
                    hint: 'اضغط 🔄 للفحص الآن — التطبيق بيفحص كل دقيقة وهو مفتوح، '
                        'وكل 15 دقيقة وهو مقفول.',
                    icon: Icons.notifications_none_rounded,
                    action: FilledButton.icon(
                      onPressed: _scanning ? null : _scanNow,
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('فحص الآن')),
                  ),
                ])
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
                  itemCount: list.length + 1,
                  itemBuilder: (_, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Panel(
                          border: T.azure.withOpacity(.35),
                          child: Row(children: [
                            Expanded(child: _s('الكل', '${store.items.length}', T.text)),
                            Expanded(child: _s('غير مقروء', '${store.unread}', T.coral)),
                            Expanded(child: _s('معروض', '${list.length}', T.azure)),
                          ]),
                        ),
                      );
                    }
                    return _card(list[i - 1]);
                  }),
        ),
      ]),
    );
  }

  Widget _s(String k, String v, Color c) => Column(children: [
        Text(k, style: T.ts(9.5, c: T.faint, w: FontWeight.w800)),
        const SizedBox(height: 3),
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(v,
                style: T.ts(15, w: FontWeight.w900, c: c, tabular: true))),
      ]);

  Widget _card(EvItem e) {
    final color = {
          'sales': T.azure,
          'purchases': T.violet,
          'money': T.mint,
          'stock': T.amber,
          'expiry': T.coral,
          'overdue': T.coral,
          'parties': T.cyan,
          'hr': T.rose,
          'security': T.violet,
        }[e.channel] ??
        T.azure;

    final icon = {
          EvKind.sale: Icons.receipt_long_rounded,
          EvKind.purchase: Icons.shopping_cart_rounded,
          EvKind.paymentIn: Icons.south_west_rounded,
          EvKind.paymentOut: Icons.north_east_rounded,
          EvKind.treasury: Icons.account_balance_wallet_rounded,
          EvKind.stockOut: Icons.remove_shopping_cart_rounded,
          EvKind.stockLow: Icons.warning_amber_rounded,
          EvKind.expirySoon: Icons.hourglass_bottom_rounded,
          EvKind.expired: Icons.dangerous_rounded,
          EvKind.overdue: Icons.payments_rounded,
          EvKind.customer: Icons.storefront_rounded,
          EvKind.supplier: Icons.local_shipping_rounded,
          EvKind.product: Icons.inventory_2_rounded,
          EvKind.employee: Icons.badge_rounded,
          EvKind.salary: Icons.account_balance_rounded,
          EvKind.security: Icons.shield_rounded,
        }[e.kind] ??
        Icons.notifications_rounded;

    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Panel(
        onTap: () {
          context.read<EvStore>().markRead(e.id);
          _open(e);
        },
        border: e.read ? T.line : color.withOpacity(.45),
        gradient: e.read
            ? null
            : LinearGradient(
                colors: [color.withOpacity(.10), T.surface2.withOpacity(.7)]),
        padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              width: 38, height: 38, alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: color.withOpacity(.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color.withOpacity(.4))),
              child: Icon(icon, size: 19, color: color)),
          const SizedBox(width: 11),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(e.title,
                      style: T.ts(13.5,
                          w: e.read ? FontWeight.w700 : FontWeight.w900))),
              if (!e.read)
                Container(
                    width: 8, height: 8,
                    decoration:
                        BoxDecoration(color: color, shape: BoxShape.circle)),
            ]),
            const SizedBox(height: 4),
            Text(e.body,
                style: T.ts(11.5, c: T.dim, w: FontWeight.w600, h: 1.45)),
            const SizedBox(height: 7),
            Wrap(spacing: 6, runSpacing: 6, children: [
              Pill(dateTimeShort(e.at), T.faint, icon: Icons.schedule_rounded),
              if (e.amount != 0) Pill(money0(e.amount.abs()), color),
            ]),
          ])),
        ]),
      ),
    );
  }

  void _open(EvItem e) {
    if (e.refId == null) return;
    switch (e.refType) {
      case 'invoice':
        openInvoice(context, e.refId!);
        break;
      case 'customer':
        openParty(context, PartyKind.customer, e.refId!);
        break;
      case 'supplier':
        openParty(context, PartyKind.supplier, e.refId!);
        break;
      case 'purchase':
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const PurchasesScreen()));
        break;
      default:
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const PartiesScreen()));
    }
  }

  void _settings() {
    sheet<void>(context,
        title: 'إعدادات الإشعارات',
        child: StatefulBuilder(
            builder: (ctx, setSt) => ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
                  children: [
                    Panel(
                      border: T.mint.withOpacity(.35),
                      child: Column(children: [
                        LabeledSwitch(
                          label: 'تفعيل الإشعارات',
                          value: NotifService.enabled,
                          onChanged: (v) async {
                            await NotifService.setEnabled(v);
                            if (v) await NotifService.requestPermission();
                            setSt(() {});
                          },
                        ),
                        const SizedBox(height: 8),
                        LabeledSwitch(
                          label: 'الوضع الصامت (بدون صوت/اهتزاز)',
                          value: NotifService.quietMode,
                          onChanged: (v) async {
                            await NotifService.setQuiet(v);
                            setSt(() {});
                          },
                        ),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    const SectionTitle('القنوات', hint: 'اقفل اللي مش عايزه'),
                    Panel(
                        child: Column(children: [
                      for (final c in kChannels.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: LabeledSwitch(
                            label: c.name,
                            value: !NotifService.offChannels.contains(c.id),
                            onChanged: (v) async {
                              await NotifService.toggleChannel(c.id, v);
                              setSt(() {});
                            },
                          ),
                        ),
                    ])),
                    const SizedBox(height: 16),
                    Row(children: [
                      Expanded(
                          child: OutlinedButton.icon(
                              onPressed: () async {
                                final ok =
                                    await NotifService.requestPermission();
                                if (ctx.mounted) {
                                  toast(ctx,
                                      ok ? '✅ الإذن ممنوح' : '⚠️ الإذن مرفوض',
                                      color: ok ? T.mint : T.amber);
                                }
                              },
                              icon: const Icon(Icons.verified_user_rounded,
                                  size: 17),
                              label: const Text('طلب الإذن'))),
                      const SizedBox(width: 9),
                      Expanded(
                          child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  foregroundColor: T.coral,
                                  side: BorderSide(
                                      color: T.coral.withOpacity(.55))),
                              onPressed: () async {
                                await context.read<EvStore>().clear();
                                await EventWatcher.reset();
                                if (ctx.mounted) {
                                  Navigator.pop(ctx);
                                  toast(context,
                                      'تم مسح السجل وإعادة ضبط المراقبة',
                                      color: T.coral);
                                }
                              },
                              icon: const Icon(Icons.delete_sweep_rounded,
                                  size: 17),
                              label: const Text('مسح السجل'))),
                    ]),
                    const SizedBox(height: 14),
                    Panel(
                      padding: const EdgeInsets.all(13),
                      border: T.cyan.withOpacity(.3),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ℹ️ إزاي بيشتغل؟',
                                style: T.ts(12.5, w: FontWeight.w900)),
                            const SizedBox(height: 7),
                            Text(
                                '• التطبيق مفتوح → فحص كل دقيقة\n'
                                '• التطبيق مقفول → فحص كل 15 دقيقة (أندرويد)\n'
                                '• أول فحص بيسجّل الوضع الحالي بدون إزعاج\n'
                                '• الإشعارات بتظهر في شريط النظام زي أي تطبيق\n'
                                '• اضغط على الإشعار يفتح الفاتورة/العميل مباشرة',
                                style: T.ts(11,
                                    c: T.dim, w: FontWeight.w600, h: 1.7)),
                          ]),
                    ),
                  ],
                )));
  }
}