import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../core/net_config.dart';
import '../core/theme.dart';
import 'widgets.dart';

/// لوحة إعداد بروكسي الويب — تظهر فقط على الويب.
/// على الموبايل بتختفي تلقائياً (kIsWeb = false).
class WebProxyPanel extends StatefulWidget {
  const WebProxyPanel({super.key});
  @override
  State<WebProxyPanel> createState() => _WebProxyPanelState();
}

class _WebProxyPanelState extends State<WebProxyPanel> {
  late final TextEditingController _c =
      TextEditingController(text: NetConfig.proxyBase);
  bool _busy = false;
  String? _result;
  bool _ok = false;

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  Future<void> _save() async {
    await NetConfig.set(_c.text);
    if (!mounted) return;
    setState(() { _c.text = NetConfig.proxyBase; _result = null; });
    HapticFeedback.mediumImpact();
    toast(context, NetConfig.enabled ? 'تم تفعيل البروكسي' : 'تم إلغاء البروكسي',
        color: NetConfig.enabled ? T.mint : T.dim);
  }

  Future<void> _test() async {
    final base = _c.text.trim().isEmpty ? '' : NetConfig.normalized;
    if (base.isEmpty) {
      setState(() { _ok = false; _result = 'اكتب رابط البروكسي أولاً'; });
      return;
    }
    setState(() { _busy = true; _result = null; });
    try {
      final res = await http
          .get(Uri.parse('$base/__ping'))
          .timeout(const Duration(seconds: 20));
      final m = jsonDecode(utf8.decode(res.bodyBytes));
      final good = res.statusCode == 200 && m is Map && m['ok'] == true;
      setState(() {
        _ok = good;
        _result = good
            ? 'البروكسي يعمل ✅ — احفظ ثم افحص الاتصال'
            : 'رد غير متوقع (HTTP ${res.statusCode})';
      });
    } catch (e) {
      setState(() {
        _ok = false;
        _result = 'تعذّر الوصول للبروكسي: $e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // ✅ على الموبايل — اختفي تماماً
    if (!kIsWeb) return const SizedBox.shrink();

    return Panel(
      border: T.amber.withOpacity(.45),
      gradient: LinearGradient(colors: [
        T.amber.withOpacity(.14), T.surface2.withOpacity(.6)],
        begin: Alignment.topRight, end: Alignment.bottomLeft),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.swap_horiz_rounded, size: 18, color: T.amber),
          const SizedBox(width: 8),
          Expanded(child: Text('بروكسي الويب (تجاوز CORS)',
              style: T.ts(13, w: FontWeight.w900))),
          Pill(NetConfig.enabled ? 'مفعّل' : 'متوقف',
              NetConfig.enabled ? T.mint : T.faint),
        ]),
        const SizedBox(height: 10),
        TextField(
          controller: _c,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            hintText: 'https://<name>-8081.app.github.dev',
            prefixIcon: Icon(Icons.alt_route_rounded, size: 18)),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.save_rounded, size: 17),
            label: const Text('حفظ'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(
            onPressed: _busy ? null : _test,
            icon: _busy
                ? const SizedBox(width: 14, height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.network_check_rounded, size: 17),
            label: const Text('فحص'))),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'إلغاء البروكسي',
            onPressed: () async {
              _c.clear();
              await NetConfig.set('');
              if (mounted) setState(() => _result = null);
            },
            icon: const Icon(Icons.link_off_rounded, size: 19, color: T.coral)),
        ]),
        if (_result != null) ...[
          const SizedBox(height: 10),
          Panel(
            padding: const EdgeInsets.all(11),
            border: (_ok ? T.mint : T.coral).withOpacity(.45),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(_ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                  size: 17, color: _ok ? T.mint : T.coral),
              const SizedBox(width: 8),
              Expanded(child: Text(_result!,
                  style: T.ts(11, c: T.text, w: FontWeight.w600))),
            ]),
          ),
        ],
      ]),
    );
  }
}