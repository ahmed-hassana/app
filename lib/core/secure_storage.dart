import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// تخزين محلي دائم: كود الفرع + بيانات الدخول + كاش البيانات
class SecureStorage {
  static const _kBranch = 'talvo_branch_code';
  static const _kServerUrl = 'talvo_server_url';
  static const _kRemember = 'talvo_remember_me';
  static const _kUser = 'talvo_username';
  static const _kPass = 'talvo_password_b64';
  static const _kCachePrefix = 'talvo_qcache_';
  static const _kCacheIndex = 'talvo_qcache_index';
  static const _maxCacheEntries = 120;

  // ═══════════ كود الفرع (دائم — لا يُمسح عند الخروج) ═══════════
  static Future<void> saveBranchCode(String code) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kBranch, code);
  }

  static Future<String?> getBranchCode() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kBranch);
  }

  static Future<void> clearBranchCode() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kBranch);
    await p.remove(_kServerUrl);
  }

  // ═══════════ رابط السيرفر المحلول ═══════════
  static Future<void> saveServerUrl(String url) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kServerUrl, url);
  }

  static Future<String?> getServerUrl() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kServerUrl);
  }

  // ═══════════ تذكرني ═══════════
  static Future<void> setRememberMe(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kRemember, v);
  }

  static Future<bool> getRememberMe() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kRemember) ?? false;
  }

  // ═══════════ بيانات المستخدم (base64 — مخفية مش مشفرة) ═══════════
  static Future<void> saveCredentials(String username, String password) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kUser, username);
    await p.setString(_kPass, base64Encode(utf8.encode(password)));
  }

  static Future<Map<String, String>?> getCredentials() async {
    final p = await SharedPreferences.getInstance();
    final u = p.getString(_kUser);
    final b = p.getString(_kPass);
    if (u == null || b == null) return null;
    try {
      return {'username': u, 'password': utf8.decode(base64Decode(b))};
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearCredentials() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kUser);
    await p.remove(_kPass);
    await p.remove(_kRemember);
  }

  // ═══════════ كاش الاستعلامات (للعمل بدون نت) ═══════════

  /// مفتاح الكاش = hash بسيط من SQL + params
  static String _cacheKey(String sql, List<dynamic> params) {
    final raw = '$sql|${jsonEncode(params)}';
    var h = 0;
    for (var i = 0; i < raw.length; i++) {
      h = ((h << 5) - h + raw.codeUnitAt(i)) & 0x7FFFFFFF;
    }
    return '$_kCachePrefix$h';
  }

  /// حفظ نتيجة استعلام ناجح
  static Future<void> cacheQuery(String sql, List<dynamic> params, dynamic data) async {
    try {
      final p = await SharedPreferences.getInstance();
      final key = _cacheKey(sql, params);
      final payload = jsonEncode({
        'ts': DateTime.now().millisecondsSinceEpoch,
        'data': data,
      });
      await p.setString(key, payload);

      // فهرس المفاتيح عشان نعرف نمسح القديم
      final idx = p.getStringList(_kCacheIndex) ?? [];
      idx.remove(key);
      idx.add(key);
      // لو زاد عن الحد، امسح الأقدم
      while (idx.length > _maxCacheEntries) {
        final old = idx.removeAt(0);
        await p.remove(old);
      }
      await p.setStringList(_kCacheIndex, idx);
    } catch (_) {
      // الكاش مش حرج — لو فشل مش مشكلة
    }
  }

  /// جلب نتيجة استعلام من الكاش (لو النت قطع)
  static Future<dynamic> loadCachedQuery(String sql, List<dynamic> params) async {
    try {
      final p = await SharedPreferences.getInstance();
      final key = _cacheKey(sql, params);
      final raw = p.getString(key);
      if (raw == null) return null;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return m['data'];
    } catch (_) {
      return null;
    }
  }

  /// عمر الكاش بالمللي ثانية (null لو مفيش كاش)
  static Future<int?> cacheAge(String sql, List<dynamic> params) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_cacheKey(sql, params));
      if (raw == null) return null;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return DateTime.now().millisecondsSinceEpoch - (m['ts'] as int);
    } catch (_) {
      return null;
    }
  }

  /// مسح كل الكاش (عند تسجيل الخروج أو تغيير الفرع)
  static Future<void> clearCache() async {
    final p = await SharedPreferences.getInstance();
    final idx = p.getStringList(_kCacheIndex) ?? [];
    for (final k in idx) {
      await p.remove(k);
    }
    await p.remove(_kCacheIndex);
  }
}