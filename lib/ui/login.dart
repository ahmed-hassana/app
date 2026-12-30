import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/brand.dart';
import '../core/fmt.dart';
import '../core/secure_storage.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'charts.dart';
import 'web_setup.dart';
import 'widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  late final AnimationController _in = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..forward();
  int _step = 0;
  bool _obscure = true;
  bool _rememberMe = true;
  String? _err;
  List<String> _users = [];
  String _tenant = '';
  bool _autoProbing = false;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  /// ✅ تحميل كود الفرع المحفوظ + بيانات الدخول + محاولة فحص تلقائي
  Future<void> _loadSaved() async {
    final s = context.read<Session>();

    // كود الفرع المحفوظ له أولوية
    final savedBranch = await SecureStorage.getBranchCode();
    if (savedBranch != null && savedBranch.isNotEmpty) {
      _server.text = savedBranch;
    } else {
      _server.text = s.credential.isNotEmpty ? s.credential : s.baseUrl;
    }

    // تذكرني + بيانات الدخول
    final remember = await SecureStorage.getRememberMe();
    final creds = await SecureStorage.getCredentials();
    if (mounted) {
      setState(() {
        _rememberMe = remember;
        if (creds != null && remember) {
          _user.text = creds['username'] ?? '';
          _pass.text = creds['password'] ?? '';
        }
      });
    }

    if (s.knownUsers.isNotEmpty) {
      _users = s.knownUsers;
    }

    // ✅ لو كود الفرع محفوظ → افحص تلقائياً وانتقل للخطوة 2
    if (savedBranch != null && savedBranch.isNotEmpty && mounted) {
      setState(() => _autoProbing = true);
      try {
        final r = await s.probe(savedBranch);
        if (!mounted) return;
        setState(() {
          _step = 1;
          _users = List<String>.from(r['users'] as List);
          _tenant = r['tenant'].toString();
          if (_users.isNotEmpty && _user.text.isEmpty) {
            _user.text = _users.first;
          }
          _autoProbing = false;
        });
      } catch (_) {
        // لو فشل (نت مقطوع مثلاً) → خلي المستخدم يفحص يدوي
        if (mounted) setState(() => _autoProbing = false);
      }
    }
  }

  @override
  void dispose() {
    _in.dispose();
    _server.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _probe() async {
    final s = context.read<Session>();
    setState(() { _err = null; });
    try {
      final r = await s.probe(_server.text);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _step = 1;
        _users = List<String>.from(r['users'] as List);
        _tenant = r['tenant'].toString();
        if (_users.isNotEmpty && _user.text.isEmpty) {
          _user.text = _users.first;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    }
  }

  Future<void> _signIn() async {
    final s = context.read<Session>();
    if (_user.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _err = 'اكتب اسم المستخدم وكلمة المرور');
      return;
    }
    setState(() => _err = null);
    try {
      // ✅ حفظ خيار "تذكرني" قبل تسجيل الدخول
      await SecureStorage.setRememberMe(_rememberMe);
      if (_rememberMe) {
        await SecureStorage.saveCredentials(_user.text.trim(), _pass.text);
      } else {
        await SecureStorage.clearCredentials();
      }

      await s.signIn(_user.text.trim(), _pass.text);
      HapticFeedback.heavyImpact();
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final size = MediaQuery.sizeOf(context);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              FadeTransition(
                opacity: _in,
                child: SlideTransition(
                  position: Tween(
                          begin: const Offset(0, .12), end: Offset.zero)
                      .animate(CurvedAnimation(
                          parent: _in, curve: Curves.easeOutCubic)),
                  child: Column(children: [
                    const BrandLogo(size: 104),
                    const SizedBox(height: 18),
                    Text('تالفو للمستلزمات الطبية',
                        style: T.ts(11, c: T.cyan, w: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text('لوحة الإدارة المتنقّلة',
                        textAlign: TextAlign.center,
                        style: T.ts(26, w: FontWeight.w900, h: 1.2)),
                    const SizedBox(height: 8),
                    Text(
                        'اتصل بالماستر مباشرةً عبر النفق — استعلامات وتقارير لحظية، قراءة فقط.',
                        textAlign: TextAlign.center,
                        style: T.ts(12.5, c: T.dim, w: FontWeight.w600)),
                  ]),
                ),
              ),
              SizedBox(height: size.height * .035),
              Panel(
                padding: const EdgeInsets.all(18),
                gradient: const LinearGradient(
                    colors: [Color(0xFF16203C), Color(0xFF121A2F)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      _StepDot(n: 1, on: true, done: _step == 1, label: 'السيرفر'),
                      Expanded(
                          child: Container(
                              height: 2,
                              color: _step == 1 ? T.azure : T.line)),
                      _StepDot(n: 2, on: _step == 1, done: false, label: 'الدخول'),
                    ]),
                    const SizedBox(height: 20),

                    // ─── الخطوة 0: كود الفرع ───
                    if (_step == 0) ...[
                      Text('كود الفرع أو مفتاح الترخيص أو رابط الماستر',
                          style: T.ts(12.5, w: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text(
                          'مثال: BR-XX-XXXXXXXX · أو 32 حرف · أو https://xxx.trycloudflare.com',
                          style: T.ts(10.5, c: T.faint, w: FontWeight.w600)),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _server,
                        textInputAction: TextInputAction.go,
                        onSubmitted: (_) => _probe(),
                        decoration: const InputDecoration(
                          hintText: 'BR-… / مفتاح الترخيص / رابط السيرفر',
                          prefixIcon: Icon(Icons.lan_rounded, size: 19),
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: (s.busy || _autoProbing) ? null : _probe,
                        icon: (s.busy || _autoProbing)
                            ? const SizedBox(
                                width: 16, height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.bolt_rounded, size: 19),
                        label: Text((s.busy || _autoProbing)
                            ? 'جاري الفحص…' : 'فحص الاتصال'),
                      ),
                    ]

                    // ─── الخطوة 1: المستخدم + كلمة السر ───
                    else ...[
                      Panel(
                        padding: const EdgeInsets.all(12),
                        border: T.mint.withOpacity(.42),
                        gradient: LinearGradient(colors: [
                          T.mint.withOpacity(.14),
                          T.surface2.withOpacity(.5)
                        ]),
                        child: Row(children: [
                          const Icon(Icons.verified_rounded, color: T.mint, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_tenant.isEmpty ? 'السيرفر متصل' : _tenant,
                                  style: T.ts(13, w: FontWeight.w800)),
                              Text(s.baseUrl,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: T.ts(10, c: T.dim, w: FontWeight.w600)),
                            ],
                          )),
                          TextButton(
                              onPressed: () => setState(() => _step = 0),
                              child: const Text('تغيير')),
                        ]),
                      ),
                      const SizedBox(height: 16),
                      if (_users.isNotEmpty) ...[
                        Text('المستخدم',
                            style: T.ts(11, c: T.faint, w: FontWeight.w800)),
                        const SizedBox(height: 6),
                        DropdownBox<String>(
                          value: _users.contains(_user.text)
                              ? _user.text : _users.first,
                          items: _users.map((e) => (e, e)).toList(),
                          onChanged: (v) => setState(() => _user.text = v),
                        ),
                        const SizedBox(height: 12),
                      ] else ...[
                        TextField(
                            controller: _user,
                            decoration: const InputDecoration(
                                labelText: 'اسم المستخدم',
                                prefixIcon: Icon(Icons.person_rounded, size: 19))),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _pass,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.go,
                        onSubmitted: (_) => _signIn(),
                        decoration: InputDecoration(
                          labelText: 'كلمة المرور',
                          prefixIcon: const Icon(Icons.lock_rounded, size: 19),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _obscure = !_obscure),
                            icon: Icon(
                                _obscure
                                    ? Icons.visibility_rounded
                                    : Icons.visibility_off_rounded,
                                size: 19, color: T.dim),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // ✅ تذكرني
                      Row(children: [
                        SizedBox(
                          width: 24, height: 24,
                          child: Checkbox(
                            value: _rememberMe,
                            activeColor: T.azure,
                            onChanged: (v) =>
                                setState(() => _rememberMe = v ?? false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: GestureDetector(
                            onTap: () =>
                                setState(() => _rememberMe = !_rememberMe),
                            child: Text('تذكرني على هذا الجهاز',
                                style: T.ts(12, w: FontWeight.w700, c: T.dim)),
                          ),
                        ),
                      ]),

                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: s.busy ? null : _signIn,
                        icon: s.busy
                            ? const SizedBox(
                                width: 16, height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.login_rounded, size: 19),
                        label: Text(s.busy ? 'جاري الدخول…' : 'تسجيل الدخول'),
                      ),
                    ],

                    // ─── رسالة الخطأ ───
                    if (_err != null) ...[
                      const SizedBox(height: 14),
                      Panel(
                        padding: const EdgeInsets.all(12),
                        border: T.coral.withOpacity(.5),
                        gradient: LinearGradient(colors: [
                          T.coral.withOpacity(.15),
                          T.surface2.withOpacity(.4)
                        ]),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.error_outline_rounded,
                                color: T.coral, size: 18),
                            const SizedBox(width: 9),
                            Expanded(
                                child: Text(_err!,
                                    style: T.ts(11.5, c: T.text, w: FontWeight.w600))),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: Divider(color: T.line)),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text('أو',
                        style: T.ts(11, c: T.faint, w: FontWeight.w700))),
                Expanded(child: Divider(color: T.line)),
              ]),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () async {
                  HapticFeedback.mediumImpact();
                  await context.read<Session>().enterDemo();
                },
                icon: const Icon(Icons.science_rounded, size: 19, color: T.amber),
                label: const Text('استكشف بوضع تجريبي — بيانات جاهزة'),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: T.amber.withOpacity(.55)),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),

              const SizedBox(height: 14),
              const WebProxyPanel(),

              const SizedBox(height: 22),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: const [
                  Pill('قراءة فقط — لا يكتب على السيرفر', T.mint,
                      icon: Icons.shield_rounded),
                  Pill('JWT · 7 أيام', T.cyan, icon: Icons.vpn_key_rounded),
                  Pill('يعمل عبر Cloudflare Tunnel', T.violet,
                      icon: Icons.cloud_rounded),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  final int n;
  final bool on, done;
  final String label;
  const _StepDot(
      {required this.n, required this.on, required this.done, required this.label});
  @override
  Widget build(BuildContext context) => Column(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          width: 30, height: 30, alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: on ? const LinearGradient(colors: [T.azure, T.cyan]) : null,
            color: on ? null : T.surface2,
            shape: BoxShape.circle,
            border: Border.all(color: on ? T.azure : T.line),
          ),
          child: done
              ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
              : Text('$n',
                  style: T.ts(12, w: FontWeight.w900, c: on ? Colors.white : T.faint)),
        ),
        const SizedBox(height: 5),
        Text(label,
            style: T.ts(10, c: on ? T.text : T.faint, w: FontWeight.w700)),
      ]);
}