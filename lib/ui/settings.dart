import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fmt.dart';
import '../core/local.dart';
import '../core/models.dart';
import '../core/net.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'charts.dart';
import 'widgets.dart';
import 'web_setup.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<List<NamedValue>>? _counts;

  void _loadCounts() {
    _counts = context.read<Session>().ops?.tableCounts();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final net = context.watch<NetMonitor>();
    final local = context.watch<LocalStore>();

    // ✅ القيمة تُحسب هنا — مش داخل const
    final permsHint = s.user?.isAdmin == true
        ? 'مدير — كل الصلاحيات'
        : '${s.perms.length} صلاحية';

    return Scaffold(
      appBar: AppBar(title: const Text('⚙️ الإعدادات والتشخيص'),
          backgroundColor: T.ink.withOpacity(.82)),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 40), children: [
        // ── الاتصال ──
        const SectionTitle('الاتصال بالماستر', hint: 'حالة النفق وجودة الاستجابة'),
        Panel(
          gradient: LinearGradient(colors: [
            (net.online ? T.mint : T.coral).withOpacity(.18), T.surface2],
              begin: Alignment.topRight, end: Alignment.bottomLeft),
          border: (net.online ? T.mint : T.coral).withOpacity(.45),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(width: 10, height: 10,
                decoration: BoxDecoration(
                  color: net.online ? T.mint : T.coral, shape: BoxShape.circle,
                  boxShadow: [BoxShadow(
                    color: (net.online ? T.mint : T.coral).withOpacity(.6), blurRadius: 10)])),
              const SizedBox(width: 9),
              Text(net.online ? 'متصل' : 'غير متصل',
                  style: T.ts(15, w: FontWeight.w900,
                      c: net.online ? T.mint : T.coral)),
              const Spacer(),
              Pill(net.quality, net.online ? T.cyan : T.coral),
            ]),
            const SizedBox(height: 12),
            _row('الشركة', s.company),
            _row('المصدر', s.repo?.sourceLabel ?? '—'),
            if (!s.demo) ...[
              _row('الرابط', s.baseUrl.isEmpty ? '—' : s.baseUrl),
              _row('الكود', s.credential.isEmpty ? '—' : s.credential),
              _row('زمن الاستجابة', '${net.latencyMs} ms'),
              _row('آخر فحص ناجح', net.lastOk == null ? '—' : dateTimeShort(net.lastOk)),
              if (net.error != null) _row('الخطأ', net.error!, color: T.coral),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: FilledButton.icon(
                onPressed: net.checking ? null : () => net.ping(),
                icon: net.checking
                    ? const SizedBox(width: 15, height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.network_check_rounded, size: 17),
                label: Text(net.checking ? 'جاري الفحص…' : 'فحص الآن'))),
              const SizedBox(width: 9),
              Expanded(child: OutlinedButton.icon(
                onPressed: () async {
                  await net.ping();
                  if (!context.mounted) return;
                  toast(context, net.online ? 'الاتصال سليم ✅' : 'لسه مش متصل ❌',
                      color: net.online ? T.mint : T.coral);
                },
                icon: const Icon(Icons.sync_rounded, size: 17),
                label: const Text('إعادة المحاولة'))),
            ]),
          ]),
        ),

        const SizedBox(height: 18),
        const WebProxyPanel(),
        // ── المظهر ──
        const SizedBox(height: 18),
        const SectionTitle('لون الواجهة', hint: 'يتحفظ على جهازك ويُطبّق فوراً'),
        Panel(child: Wrap(spacing: 12, runSpacing: 12, children: [
          for (var i = 0; i < T.chart.length; i++)
            GestureDetector(
              onTap: () { s.setAccent(i); HapticFeedback.selectionClick(); },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: T.chart[i], shape: BoxShape.circle,
                  border: Border.all(
                    color: s.accentIndex == i ? Colors.white : Colors.transparent, width: 3),
                  boxShadow: [BoxShadow(color: T.chart[i].withOpacity(.45), blurRadius: 12)]),
                child: s.accentIndex == i
                    ? const Icon(Icons.check_rounded, size: 20, color: Colors.white) : null),
            ),
        ])),

        // ── الصلاحيات ──
        const SizedBox(height: 18),
        SectionTitle('صلاحيات الحساب', hint: permsHint),   // ✅ بدون const
        Panel(child: s.user?.isAdmin == true
            ? const Pill('وصول كامل لكل الشاشات', T.mint, icon: Icons.verified_user_rounded)
            : s.perms.isEmpty
                ? Text('لا توجد صلاحيات محمّلة.', style: T.ts(12, c: T.faint))
                : Wrap(spacing: 6, runSpacing: 6,
                    children: s.perms.take(60).map((p) => Pill(p, T.cyan)).toList())),

        // ── البيانات المحلية ──
        const SizedBox(height: 18),
        const SectionTitle('البيانات المحلية', hint: 'محفوظة على جهازك فقط — لا تُرسل للسيرفر'),
        Panel(child: Column(children: [
          _row('العروض المحفوظة', '${local.views.length}'),
          _row('عناصر المتابعة', '${local.watch.length}'),
          _row('الملاحظات', '${local.notes.length}'),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: T.coral,
                side: BorderSide(color: T.coral.withOpacity(.55))),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('مسح البيانات المحلية؟'),
                    content: const Text(
                      'هيتم مسح العروض المحفوظة والمتابعة والملاحظات من الجهاز ده. '
                      'بيانات السيرفر مش هتتأثر إطلاقاً.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false),
                          child: const Text('إلغاء')),
                      FilledButton(onPressed: () => Navigator.pop(context, true),
                          style: FilledButton.styleFrom(backgroundColor: T.coral),
                          child: const Text('مسح')),
                    ]),
                );
                if (ok != true || !context.mounted) return;
                final st = context.read<LocalStore>();
                for (final v in [...st.views]) { st.removeView(v.id); }
                for (final k in [...st.watch]) { st.toggleWatch(k); }
                for (final k in [...st.notes.keys]) { st.setNote(k, ''); }
                HapticFeedback.mediumImpact();
                if (context.mounted) {
                  toast(context, 'تم مسح البيانات المحلية', color: T.coral,
                      icon: Icons.delete_sweep_rounded);
                }
              },
              icon: const Icon(Icons.delete_sweep_rounded, size: 17),
              label: const Text('مسح الكل'))),
          ]),
        ])),

        // ── سلامة البيانات ──
        const SizedBox(height: 18),
        const SectionTitle('فحص سلامة البيانات', hint: 'عدد السجلات في كل جدول'),
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OutlinedButton.icon(
            onPressed: () { setState(_loadCounts); HapticFeedback.mediumImpact(); },
            icon: const Icon(Icons.fact_check_rounded, size: 18),
            label: const Text('تشغيل الفحص')),
          if (_counts != null) ...[
            const SizedBox(height: 12),
            FutureBuilder<List<NamedValue>>(
              future: _counts,
              builder: (_, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(padding: EdgeInsets.all(16), child: LoadingView());
                }
                if (snap.hasError) {
                  return Text('فشل الفحص: ${snap.error}',
                      style: T.ts(11.5, c: T.coral));
                }
                return RankBars(snap.data!, money: false, color: T.cyan);
              }),
          ],
        ])),

        // ── حول ──
        const SizedBox(height: 18),
        const SectionTitle('حول التطبيق'),
        Panel(child: Column(children: [
          _row('الاسم', 'Talvo Management Console'),
          _row('الإصدار', '1.1.0'),
          _row('الوضع', s.demo ? 'تجريبي' : 'مباشر · قراءة فقط'),
          _row('المستخدم', s.user?.fullName ?? '—'),
          const SizedBox(height: 10),
          const Pill('لا يكتب أي بيانات على السيرفر', T.mint, icon: Icons.shield_rounded),
        ])),

        const SizedBox(height: 20),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: T.coral,
            side: BorderSide(color: T.coral.withOpacity(.6)),
            padding: const EdgeInsets.symmetric(vertical: 15)),
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('تسجيل الخروج؟'),
                content: const Text('سيتم مسح الجلسة من هذا الجهاز.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context, false),
                      child: const Text('إلغاء')),
                  FilledButton(onPressed: () => Navigator.pop(context, true),
                      style: FilledButton.styleFrom(backgroundColor: T.coral),
                      child: const Text('خروج')),
                ]),
            );
            if (ok == true && context.mounted) {
              final session = context.read<Session>();   // ✅ قبل الـ pop
              Navigator.of(context).popUntil((r) => r.isFirst);
              await session.signOut();
            }
          },
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: const Text('تسجيل الخروج')),
      ]),
    );
  }

  Widget _row(String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(k, style: T.ts(11.5, c: T.faint, w: FontWeight.w800))),
          Expanded(child: Text(v,
              style: T.ts(11.5, c: color ?? T.text, w: FontWeight.w600),
              maxLines: 3, overflow: TextOverflow.ellipsis)),
        ]),
      );
}