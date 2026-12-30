import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'net_config.dart';
import 'secure_storage.dart';

class ApiException implements Exception {
  final String message;
  final bool network;
  final int? status;
  final bool fromCache;
  ApiException(this.message, {this.network = false, this.status, this.fromCache = false});
  @override
  String toString() => message;
}

class LoginPayload {
  final String token;
  final Map<String, dynamic> user;
  final Map<String, dynamic> tenant;
  final Map<String, String> settings;
  final List<Map<String, dynamic>> users;
  LoginPayload({
    required this.token,
    required this.user,
    required this.tenant,
    required this.settings,
    required this.users,
  });
}

class ApiClient {
  String baseUrl;
  String? token;
  final http.Client _http = http.Client();
  static const cloudApi = 'https://talvo-api.vercel.app';

  /// آخر استعلام رجع من الكاش (عشان الواجهة تعرف تعرض شارة "بيانات محفوظة")
  bool lastQueryFromCache = false;

  ApiClient(this.baseUrl, {this.token});

  Uri _target(String path) =>
      Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}$path');

  Map<String, String> _headers(Uri target) => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        ...NetConfig.headers(target),
      };

  static String _hint(Object err) {
    final s = err.toString().toLowerCase();
    final looksBlocked = s.contains('failed to fetch') ||
        s.contains('xmlhttprequest') ||
        s.contains('clientexception') ||
        s.contains('network');
    if (kIsWeb && looksBlocked && !NetConfig.enabled) {
      return '\n\n⚠️ أنت على الويب — المتصفح يمنع الطلبات (CORS).\n'
          'على الموبايل مش هتواجه المشكلة دي.';
    }
    return '';
  }

  Future<dynamic> _send(
    String method,
    Uri target, {
    Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 45),
    bool retry = true,
  }) async {
    final uri = NetConfig.route(target);
    final headers = _headers(target);
    Object? lastErr;

    for (var attempt = 0; attempt < (retry ? 2 : 1); attempt++) {
      try {
        late http.Response res;
        final payload = body == null ? null : jsonEncode(body);
        switch (method) {
          case 'POST':
            res = await _http.post(uri, headers: headers, body: payload).timeout(timeout);
            break;
          case 'PUT':
            res = await _http.put(uri, headers: headers, body: payload).timeout(timeout);
            break;
          default:
            res = await _http.get(uri, headers: headers).timeout(timeout);
        }

        final text = utf8.decode(res.bodyBytes);
        dynamic decoded;
        try {
          decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
        } catch (_) {
          throw ApiException(
              'رد غير مفهوم من السيرفر (HTTP ${res.statusCode})',
              status: res.statusCode);
        }

        if (res.statusCode == 401 || res.statusCode == 403) {
          final msg = decoded is Map
              ? (decoded['error'] ?? 'انتهت الجلسة — سجّل الدخول مرة أخرى')
              : 'غير مصرح';
          throw ApiException(msg.toString(), status: res.statusCode);
        }
        if (res.statusCode >= 400) {
          final msg = decoded is Map
              ? (decoded['error'] ?? decoded['message'])
              : null;
          throw ApiException(
              msg?.toString() ?? 'خطأ في السيرفر (HTTP ${res.statusCode})',
              status: res.statusCode);
        }
        return decoded;
      } on ApiException {
        rethrow;
      } on TimeoutException catch (e) {
        lastErr = e;
      } catch (e) {
        lastErr = e;
      }
      if (attempt == 0) {
        await Future.delayed(const Duration(milliseconds: 400));
      }
    }

    throw ApiException(
      'تعذّر الوصول للسيرفر. تأكد من تشغيل الماستر والنفق.\n$lastErr'
      '${_hint(lastErr ?? '')}',
      network: true,
    );
  }

  Future<Map<String, dynamic>> status() async {
    final r = await _send('GET', _target('/api/server/status'),
        timeout: const Duration(seconds: 25));
    return Map<String, dynamic>.from(r as Map);
  }

  Future<Map<String, dynamic>> initInfo() async {
    final r = await _send('GET', _target('/api/server/init-info'),
        timeout: const Duration(seconds: 35));
    return Map<String, dynamic>.from(r as Map);
  }

  Future<LoginPayload> login({
    required String username,
    required String password,
    String? licenseKey,
    String? branchCode,
  }) async {
    final r = await _send('POST', _target('/api/server/login'), body: {
      'username': username,
      'password': password,
      if (branchCode != null && branchCode.isNotEmpty) 'branch_code': branchCode,
      if (licenseKey != null && licenseKey.isNotEmpty) 'license_key': licenseKey,
    });
    final m = Map<String, dynamic>.from(r as Map);
    if (m['success'] != true) {
      throw ApiException((m['error'] ?? 'فشل تسجيل الدخول').toString());
    }
    return LoginPayload(
      token: (m['token'] ?? '').toString(),
      user: Map<String, dynamic>.from(m['user'] ?? {}),
      tenant: Map<String, dynamic>.from(m['tenant'] ?? {}),
      settings: (m['settings'] as Map? ?? {})
          .map((k, v) => MapEntry(k.toString(), (v ?? '').toString())),
      users: (m['users'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }

  static final _readOnly =
      RegExp(r'^\s*(select|with|pragma)\b', caseSensitive: false);

  /// ✅ الاستعلام مع كاش محلي — لو النت قطع يرجع آخر نسخة محفوظة
  Future<List<Map<String, dynamic>>> query(String sql,
      [List<dynamic> params = const []]) async {
    if (!_readOnly.hasMatch(sql)) {
      throw ApiException('تم منع أمر غير قرائي — التطبيق يعمل للقراءة فقط.');
    }

    lastQueryFromCache = false;

    try {
      final r = await _send('POST', _target('/api/server/query'), body: {
        'sql': sql,
        'params': params,
      });
      final m = Map<String, dynamic>.from(r as Map);
      if (m['success'] != true) {
        throw ApiException((m['error'] ?? 'فشل الاستعلام').toString());
      }
      final data = m['data'];
      List<Map<String, dynamic>> result;
      if (data is List) {
        result = data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else {
        result = const [];
      }

      // ✅ حفظ في الكاش (في الخلفية — مش بيأخر الواجهة)
      SecureStorage.cacheQuery(sql, params, data);

      return result;
    } catch (e) {
      // ✅ لو فشل الشبكة → جرب الكاش
      final cached = await SecureStorage.loadCachedQuery(sql, params);
      if (cached != null && cached is List) {
        lastQueryFromCache = true;
        return cached.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      // لو مفيش كاش → ارمي الخطأ الأصلي
      rethrow;
    }
  }

  /// حل كود الفرع / مفتاح الترخيص عبر السحابة
  static Future<Map<String, dynamic>> resolveCode(String code) async {
    final client = http.Client();
    try {
      final isBranch = code.toUpperCase().startsWith('BR-');
      final path = isBranch
          ? '/api/v1/branches/$code/validate'
          : '/api/v1/licenses/$code/validate';
      final target = Uri.parse('$cloudApi$path');
      final uri = NetConfig.route(target);
      final headers = {
        'Accept': 'application/json',
        ...NetConfig.headers(target),
      };

      final res = await client
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 40));

      if (res.statusCode >= 400) {
        throw ApiException(
            'السحابة أرجعت HTTP ${res.statusCode}', status: res.statusCode);
      }
      final m = jsonDecode(utf8.decode(res.bodyBytes));
      if (m is! Map || m['valid'] != true) {
        throw ApiException(
            isBranch ? 'كود الفرع غير صحيح' : 'مفتاح الترخيص غير صحيح');
      }
      return Map<String, dynamic>.from(m);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(
          'فشل التحقق عبر السحابة: $e${_hint(e)}', network: true);
    } finally {
      client.close();
    }
  }

  void close() => _http.close();
}