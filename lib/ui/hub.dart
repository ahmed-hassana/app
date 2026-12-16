import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/net.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'alerts.dart';
import 'employees.dart';
import 'parties.dart';
import 'purchases.dart';
import 'reports.dart';
import 'settings.dart';
import 'treasury.dart';
import 'widgets.dart';
import '../core/brand.dart';

class HubScreen extends StatelessWidget {
  const HubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final net = context.watch<NetMonitor>();
    final items = <(IconData, String, String, Color, Widget)>[
      (Icons.account_balance_wallet_rounded, 'الخزينة والجارد',
          'يومي · شهري · رصيد لحظي', T.mint, const TreasuryScreen()),
      (Icons.shopping_cart_rounded, 'فواتير الشراء',
          'الاستلام · الدفعات · الموردين', T.violet, const PurchasesScreen()),
      (Icons.groups_rounded, 'العملاء والموردون',
          'الأرصدة · كشوف الحساب', T.azure, const PartiesScreen()),
      (Icons.badge_rounded, 'الموظفون والرواتب',
          'المستحقات · السلف · الصرف', T.cyan, const EmployeesScreen()),
      (Icons.analytics_rounded, 'التقارير المتقدمة',
          'رسوم · مقارنة · تصدير', T.rose, const ReportsScreen()),
      (Icons.notifications_active_rounded, 'مركز التنبيهات',
          'صلاحية · مخزون · متأخرات', T.amber, const AlertsScreen()),
      (Icons.settings_rounded, 'الإعدادات والتشخيص',
          'الاتصال · الصلاحيات · المظهر', T.faint, const SettingsScreen()),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 110),
      children: [
        Panel(
          gradient: T.heroGrad, border: T.azure.withOpacity(.4),
          child: Row(children: [
            const BrandLogo(size: 46, radius: 14, glow: true),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('مركز الإدارة', style: T.ts(16, w: FontWeight.w900, c: Colors.white)),
              const SizedBox(height: 2),
              Text(s.company, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: T.ts(11, c: Colors.white70, w: FontWeight.w700)),
            ])),
            Container(width: 9, height: 9,
              decoration: BoxDecoration(
                color: net.online ? T.mint : T.coral, shape: BoxShape.circle,
                boxShadow: [BoxShadow(
                  color: (net.online ? T.mint : T.coral).withOpacity(.7), blurRadius: 9)])),
          ]),
        ),
        const SizedBox(height: 16),
        for (final (icon, title, sub, color, screen) in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Panel(
              border: color.withOpacity(.3),
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
              },
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Row(children: [
                Container(width: 42, height: 42, alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      color.withOpacity(.30), color.withOpacity(.10)]),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: color.withOpacity(.38))),
                  child: Icon(icon, size: 21, color: color)),
                const SizedBox(width: 13),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: T.ts(14, w: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text(sub, style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
                ])),
                const Icon(Icons.chevron_left_rounded, size: 20, color: T.faint),
              ]),
            ),
          ),
      ],
    );
  }
}