import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/local.dart';
import '../core/models.dart';
import '../core/net.dart';
import '../core/notifications.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'alerts.dart';
import 'collections.dart';
import 'dashboard.dart';
import 'hub.dart';
import 'inventory.dart';
import 'invoices.dart';
import 'notifications_screen.dart';
import 'reports.dart';
import 'settings.dart';
import 'treasury.dart';
import 'widgets.dart';
import '../core/brand.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;
  String _due = 'all';
  int _alertCount = 0;
  final _key = GlobalKey<ScaffoldState>();

  static const _titles = ['نظرة عامة', 'الفواتير', 'التحصيلات', 'المخزون', 'المزيد'];
  static const _icons = [
    Icons.dashboard_rounded, Icons.receipt_long_rounded,
    Icons.payments_rounded, Icons.inventory_2_rounded, Icons.apps_rounded,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAlerts());
  }

  Future<void> _loadAlerts() async {
    final ops = context.read<Session>().ops;
    if (ops == null) return;
    try {
      final l = await ops.alerts();
      if (mounted) setState(() => _alertCount = l.where((a) => a.severity == 2).length);
    } catch (_) {}
  }

  void _go(int i, {String due = 'all'}) {
    HapticFeedback.selectionClick();
    setState(() { _i = i; _due = due; });
    if (i == 0) _loadAlerts();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final net = context.watch<NetMonitor>();
    final pages = [
      DashboardScreen(go: (i) => _go(i, due: i == 2 ? 'overdue' : 'all')),
      InvoicesScreen(key: ValueKey('inv_$_due'), initialDue: _due),
      const CollectionsScreen(),
      const InventoryScreen(),
      const HubScreen(),
    ];

    return Scaffold(
      key: _key,
      drawer: _drawer(s, net),
      appBar: AppBar(
        backgroundColor: T.ink.withOpacity(.82),
        flexibleSpace: const Glass(child: SizedBox.expand()),
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded, size: 22),
          onPressed: () => _key.currentState?.openDrawer()),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_titles[_i], style: T.ts(16, w: FontWeight.w900)),
          Text(s.company, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: T.ts(10, c: T.cyan, w: FontWeight.w700)),
        ]),
        actions: [
          IconButton(tooltip: 'بحث شامل', onPressed: _search,
              icon: const Icon(Icons.search_rounded, size: 21)),

          // ✅ الإشعارات (النظام) — عدّاد غير المقروء
          Consumer<EvStore>(
            builder: (_, ev, __) {
              final n = ev.unread;
              return Stack(alignment: Alignment.center, children: [
                IconButton(
                  tooltip: 'الإشعارات',
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(
                          builder: (_) => const NotificationsScreen())),
                  icon: const Icon(Icons.notifications_rounded, size: 21)),
                if (n > 0)
                  Positioned(top: 7, left: 5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(color: T.coral,
                          borderRadius: BorderRadius.circular(9)),
                      child: Text(n > 99 ? '99+' : '$n',
                          style: T.ts(9, w: FontWeight.w900, c: Colors.white)),
                    )),
              ]);
            },
          ),

          // ✅ التنبيهات (التحليلية) — عدّاد الحرج
          Stack(alignment: Alignment.center, children: [
            IconButton(
              tooltip: 'التنبيهات',
              onPressed: () async {
                await Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const AlertsScreen()));
                _loadAlerts();
              },
              icon: const Icon(Icons.warning_amber_rounded, size: 21)),
            if (_alertCount > 0)
              Positioned(top: 7, left: 5,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(color: T.amber,
                      borderRadius: BorderRadius.circular(9)),
                  child: Text('$_alertCount',
                      style: T.ts(9, w: FontWeight.w900, c: Colors.black)),
                )),
          ]),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: T.line.withOpacity(.8))),
      ),
      body: Column(children: [
        if (!net.online)
          GestureDetector(
            onTap: () => net.ping(),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              color: T.coral.withOpacity(.18),
              child: Row(children: [
                const Icon(Icons.cloud_off_rounded, size: 16, color: T.coral),
                const SizedBox(width: 9),
                Expanded(child: Text(
                  'انقطع الاتصال بالماستر — البيانات المعروضة قد تكون قديمة. اضغط لإعادة الفحص.',
                  style: T.ts(11, c: T.text, w: FontWeight.w700))),
                if (net.checking)
                  const SizedBox(width: 14, height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: T.coral)),
              ]),
            ),
          ),
        Expanded(child: IndexedStack(index: _i, children: pages)),
      ]),
      bottomNavigationBar: Glass(
        blur: 22,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: T.line.withOpacity(.8)))),
          child: NavigationBar(
            selectedIndex: _i,
            onDestinationSelected: (i) => _go(i),
            destinations: [
              for (var k = 0; k < _titles.length; k++)
                NavigationDestination(icon: Icon(_icons[k]), label: _titles[k]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _drawer(Session s, NetMonitor net) {
    final local = context.watch<LocalStore>();
    final views = local.views;
    final quick = <(IconData, String, Widget)>[
      (Icons.notifications_active_rounded, 'مركز الإشعارات', const NotificationsScreen()),
      (Icons.account_balance_wallet_rounded, 'الخزينة والجارد', const TreasuryScreen()),
      (Icons.analytics_rounded, 'التقارير المتقدمة', const ReportsScreen()),
      (Icons.warning_amber_rounded, 'مركز التنبيهات', const AlertsScreen()),
      (Icons.settings_rounded, 'الإعدادات والتشخيص', const SettingsScreen()),
    ];
    return Drawer(
      backgroundColor: T.ink2,
      child: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 24), children: [
          Panel(
            gradient: T.heroGrad, border: T.azure.withOpacity(.4),
            child: Row(children: [
              const BrandLogo(size: 46, radius: 14, glow: true),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.user?.fullName ?? 'مستخدم',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: T.ts(14, w: FontWeight.w900, c: Colors.white)),
                Text(s.user?.isAdmin == true ? 'مدير · كل الصلاحيات' : '${s.perms.length} صلاحية',
                    style: T.ts(10.5, c: Colors.white70, w: FontWeight.w700)),
              ])),
            ]),
          ),
          const SizedBox(height: 12),
          Panel(padding: const EdgeInsets.all(13),
            border: (net.online ? T.mint : T.coral).withOpacity(.4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 8, height: 8,
                  decoration: BoxDecoration(
                    color: net.online ? T.mint : T.coral, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text(s.repo?.sourceLabel ?? '—', style: T.ts(12, w: FontWeight.w800)),
                const Spacer(),
                Pill(net.quality, net.online ? T.cyan : T.coral),
              ]),
              if (!s.demo) ...[
                const SizedBox(height: 6),
                Text(s.baseUrl, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: T.ts(10, c: T.faint, w: FontWeight.w600)),
                Text('${net.latencyMs} ms',
                    style: T.ts(10, c: T.dim, w: FontWeight.w700, tabular: true)),
              ],
              const SizedBox(height: 8),
              const Pill('قراءة فقط — لا كتابة على السيرفر', T.mint, icon: Icons.shield_rounded),
            ])),
          const SizedBox(height: 16),
          const SectionTitle('تنقّل سريع'),
          for (var k = 0; k < _titles.length; k++)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              selected: _i == k, selectedTileColor: T.azure.withOpacity(.12),
              leading: Icon(_icons[k], size: 20, color: _i == k ? T.azure : T.dim),
              title: Text(_titles[k]),
              onTap: () { Navigator.pop(context); _go(k); }),
          for (final (icon, title, screen) in quick)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              leading: Icon(icon, size: 20, color: T.violet),
              title: Text(title),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
              }),
          const SizedBox(height: 12),
          SectionTitle('العروض المحفوظة', hint: 'اسحب للترتيب',
            action: views.isEmpty ? null : Pill('${views.length}', T.violet)),
          if (views.isEmpty)
            Panel(padding: const EdgeInsets.all(14),
              child: Text('مفيش عروض محفوظة. من شاشة الفواتير اضغط 🔖 لحفظ الفلاتر.',
                  style: T.ts(11.5, c: T.faint, w: FontWeight.w600)))
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ReorderableListView.builder(
                shrinkWrap: true, buildDefaultDragHandles: false,
                itemCount: views.length,
                onReorder: (a, b) {
                  context.read<LocalStore>().reorder(a, b);
                  HapticFeedback.selectionClick();
                },
                itemBuilder: (_, i) {
                  final v = views[i];
                  return Container(
                    key: ValueKey(v.id),
                    margin: const EdgeInsets.only(bottom: 7),
                    decoration: BoxDecoration(
                      color: T.surface2.withOpacity(.7),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: T.line)),
                    child: ListTile(
                      dense: true,
                      leading: ReorderableDragStartListener(index: i,
                          child: const Icon(Icons.drag_handle_rounded, size: 19, color: T.faint)),
                      title: Text(v.name, style: T.ts(12.5, w: FontWeight.w800)),
                      subtitle: Text(v.screen == 'invoices' ? 'فواتير' : v.screen,
                          style: T.ts(10, c: T.faint, w: FontWeight.w600)),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: T.coral),
                        onPressed: () {
                          final r = context.read<LocalStore>().removeView(v.id);
                          if (r != null) {
                            toast(context, 'حُذف «${r.name}»', color: T.coral,
                                icon: Icons.delete_rounded, actionLabel: 'تراجع',
                                onAction: () => context.read<LocalStore>().undo());
                          }
                        }),
                      onTap: () {
                        Navigator.pop(context); _go(1);
                        toast(context, 'افتح الفواتير واختر «${v.name}»',
                            color: T.violet, icon: Icons.bookmark_rounded);
                      }),
                  );
                },
              ),
            ),
          const SizedBox(height: 14),
          const SectionTitle('لون الواجهة'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < T.chart.length; i++)
              GestureDetector(
                onTap: () { s.setAccent(i); HapticFeedback.selectionClick(); },
                child: Container(
                  width: 32, height: 32,
                  decoration: BoxDecoration(
                    color: T.chart[i], shape: BoxShape.circle,
                    border: Border.all(
                      color: s.accentIndex == i ? Colors.white : Colors.transparent, width: 2.5)),
                  child: s.accentIndex == i
                      ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null),
              ),
          ]),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: T.coral,
              side: BorderSide(color: T.coral.withOpacity(.55))),
            onPressed: () async {
              Navigator.pop(context);
              final ok = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('تسجيل الخروج؟'),
                  content: const Text('العروض المحفوظة والملاحظات تبقى على الجهاز.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false),
                        child: const Text('إلغاء')),
                    FilledButton(onPressed: () => Navigator.pop(context, true),
                        style: FilledButton.styleFrom(backgroundColor: T.coral),
                        child: const Text('خروج')),
                  ]),
              );
              if (ok == true && mounted) await context.read<Session>().signOut();
            },
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('تسجيل الخروج')),
          const SizedBox(height: 12),
          Center(child: Text('Talvo Console · v1.3.0',
              style: T.ts(10, c: T.faint, w: FontWeight.w700))),
        ]),
      ),
    );
  }

  void _search() {
    final repo = context.read<Session>().repo!;
    final c = TextEditingController();
    sheet<void>(context, title: 'بحث شامل', child: StatefulBuilder(
      builder: (ctx, setSt) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(children: [
          TextField(controller: c, autofocus: true,
            onChanged: (_) => setSt(() {}),
            decoration: const InputDecoration(
              hintText: 'فاتورة · عميل · منتج · باركود',
              prefixIcon: Icon(Icons.search_rounded, size: 19))),
          const SizedBox(height: 14),
          Expanded(child: c.text.trim().length < 2
              ? const EmptyView(title: 'اكتب حرفين على الأقل',
                  hint: 'البحث يشمل الفواتير والعملاء والمنتجات.',
                  icon: Icons.search_rounded)
              : FutureBuilder<List<NamedValue>>(
                  future: repo.searchAll(c.text),
                  builder: (_, s) {
                    if (s.connectionState != ConnectionState.done) return const LoadingView();
                    final r = s.data ?? const [];
                    if (r.isEmpty) return const EmptyView(title: 'لا نتائج');
                    return ListView.separated(
                      itemCount: r.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => Panel(
                        padding: const EdgeInsets.all(13),
                        child: Row(children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r[i].label, style: T.ts(12.5, w: FontWeight.w800)),
                              if (r[i].hint.isNotEmpty)
                                Text(r[i].hint,
                                    style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
                            ])),
                          Text(compact(r[i].value),
                              style: T.ts(13, w: FontWeight.w900, c: T.azure, tabular: true)),
                        ]),
                      ),
                    );
                  })),
        ]),
      )));
  }
}