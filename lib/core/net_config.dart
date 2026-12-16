import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إعدادات الشبكة — بروكسي الويب لتجاوز CORS أثناء التطوير.
/// على الموبايل (Android/iOS) الملف ده مش بيأثر — CORS غير موجود.
class NetConfig {
  static const _k = 'talvo.proxy_base';
  static String proxyBase = '';

  static bool get isWeb => kIsWeb;
  static bool get enabled => proxyBase.trim().isNotEmpty;

  static String get normalized {
    var v = proxyBase.trim();
    if (v.isEmpty) return '';
    if (!v.startsWith('http://') && !v.startsWith('https://')) {
      v = 'https://$v';
    }
    return v.replaceAll(RegExp(r'/+$'), '');
  }

  static Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    proxyBase = sp.getString(_k) ?? '';
  }

  static Future<void> set(String value) async {
    proxyBase = value.trim();
    final sp = await SharedPreferences.getInstance();
    if (proxyBase.isEmpty) {
      await sp.remove(_k);
    } else {
      await sp.setString(_k, normalized);
      proxyBase = normalized;
    }
  }

  static Uri route(Uri target) {
    if (!enabled) return target;
    final p = Uri.parse(normalized);
    return p.replace(
      path: target.path,
      query: target.hasQuery ? target.query : null,
    );
  }

  static Map<String, String> headers(Uri target) {
    if (!enabled) return const {};
    return {'X-Target-Base': '${target.scheme}://${target.authority}'};
  }
}