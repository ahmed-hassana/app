import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/brand.dart';
import 'core/local.dart';
import 'core/net.dart';
import 'core/net_config.dart';
import 'core/notifications.dart';
import 'core/secure_storage.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'core/watcher.dart';
import 'ui/charts.dart';
import 'ui/login.dart';
import 'ui/shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFFFFFFFF),
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  final session = Session();
  final local = LocalStore();
  final net = NetMonitor(session);
  final events = EvStore();

  runApp(TalvoApp(
      session: session, local: local, net: net, events: events));

  // التهيئة في الخلفية — شاشة البداية تظهر لحد ما تخلص
  () async {
    await NetConfig.load();
    await Future.wait([
      session.bootstrap(),
      local.load(),
      events.load(),
    ]);

    // ✅ تهيئة الإشعارات + الإذن + المهمة الخلفية
    await NotifService.init(evStore: events);
    await NotifService.requestPermission();
    await NotifService.registerBackground();

    await _tryAutoLogin(session);

    // ✅ بدء المراقبة لو مسجّل دخول حقيقي
    if (session.signedIn && !session.demo) {
      EventWatcher.startForeground(events);
    }

    // ✅ تشغيل/إيقاف المراقبة مع تغيّر حالة الدخول
    session.addListener(() {
      if (session.signedIn && !session.demo) {
        EventWatcher.startForeground(events);
      } else {
        EventWatcher.stop();
      }
    });
  }();
}

/// تسجيل دخول تلقائي صامت — لو "تذكرني" + كود فرع + بيانات محفوظة
Future<void> _tryAutoLogin(Session session) async {
  if (session.signedIn) return;
  try {
    final remember = await SecureStorage.getRememberMe();
    if (!remember) return;

    final branch = await SecureStorage.getBranchCode();
    final creds = await SecureStorage.getCredentials();
    if (branch == null || branch.isEmpty || creds == null) return;

    await session.probe(branch);
    await session.signIn(creds['username']!, creds['password']!);
    debugPrint('✅ Auto-login successful');
  } catch (e) {
    debugPrint('⚠️ Auto-login failed (user will login manually): $e');
  }
}

class TalvoApp extends StatelessWidget {
  final Session session;
  final LocalStore local;
  final NetMonitor net;
  final EvStore events;
  const TalvoApp({
    super.key,
    required this.session,
    required this.local,
    required this.net,
    required this.events,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider.value(value: local),
        ChangeNotifierProvider.value(value: net),
        ChangeNotifierProvider.value(value: events),
      ],
      child: Consumer<Session>(
        builder: (ctx, s, _) {
          final accent = T.chart[s.accentIndex % T.chart.length];
          if (s.signedIn) net.start();
          return MaterialApp(
            title: 'Talvo',
            debugShowCheckedModeBanner: false,
            theme: T.theme(accent),
            locale: const Locale('ar', 'EG'),
            supportedLocales: const [Locale('ar', 'EG'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) => Directionality(
              textDirection: TextDirection.rtl,
              child: Stack(children: [
                const AuroraBackground(),
                const GrainOverlay(),
                if (child != null) child,
              ]),
            ),
            home: AnimatedSwitcher(
              duration: const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              child: !s.bootstrapped
                  ? const BootSplash(key: ValueKey('boot'))
                  : s.signedIn
                      ? const Shell(key: ValueKey('shell'))
                      : const LoginScreen(key: ValueKey('login')),
            ),
          );
        },
      ),
    );
  }
}

/// ═══════════════════════════════════════════
/// شاشة البداية — لوجوك بنبض خفيف
/// ═══════════════════════════════════════════
class BootSplash extends StatefulWidget {
  const BootSplash({super.key});
  @override
  State<BootSplash> createState() => _BootSplashState();
}

class _BootSplashState extends State<BootSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final v = Curves.easeInOut.transform(_c.value);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.scale(
                  scale: .96 + v * .06,
                  child: const BrandLogo(size: 140),
                ),
                const SizedBox(height: 28),
                Text('Talvo',
                    style: T.ts(14, c: T.cyan, w: FontWeight.w900)),
                const SizedBox(height: 6),
                Text('نظام إدارة المستلزمات الطبية',
                    style: T.ts(11, c: T.dim, w: FontWeight.w600)),
                const SizedBox(height: 24),
                SizedBox(
                  width: 140,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      backgroundColor: T.line.withOpacity(.5),
                      valueColor: AlwaysStoppedAnimation(
                          Color.lerp(T.azure, T.mint, v)!),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('جاري تحميل النظام…',
                    style: T.ts(11, c: T.faint, w: FontWeight.w700)),
              ],
            );
          },
        ),
      ),
    );
  }
}