import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'fmt.dart';
import 'models.dart';
import 'ops_repo.dart';
import 'repo.dart';
import 'secure_storage.dart';

class UserProfile {
  final int id;
  final String username, fullName;
  final bool isAdmin;
  final int? roleId;
  UserProfile({required this.id, required this.username,
      required this.fullName, this.isAdmin = false, this.roleId});
  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
        id: asInt(j['id']),
        username: (j['username'] ?? '').toString(),
        fullName: (j['full_name'] ?? j['username'] ?? 'مستخدم').toString(),
        isAdmin: asBool(j['is_admin']),
        roleId: j['role_id'] == null ? null : asInt(j['role_id']),
      );
  Map<String, dynamic> toJson() => {
        'id': id, 'username': username, 'full_name': fullName,
        'is_admin': isAdmin, 'role_id': roleId,
      };
}

class Session extends ChangeNotifier {
  static const _k = 'talvo.session.v1';
  static const _kAccent = 'talvo.accent';

  ApiClient? api;
  TalvoRepo? repo;
  OpsRepo? ops;
  UserProfile? user;
  String tenantName = '';
  String baseUrl = '';
  String credential = '';
  bool demo = false;
  bool busy = false;
  String? error;
  Set<String> perms = {};
  Map<String, String> settings = {};
  List<String> knownUsers = [];
  int accentIndex = 0;
  bool bootstrapped = false;

  bool get signedIn => repo != null && ops != null;

  bool can(String p) {
    if (demo) return true;
    if (user?.isAdmin == true) return true;
    return perms.contains(p);
  }

  String get company =>
      settings['company_arabic_name'] ??
      settings['company_name'] ??
      (tenantName.isEmpty ? 'Talvo' : tenantName);

  Future<void> bootstrap() async {
    final sp = await SharedPreferences.getInstance();
    accentIndex = sp.getInt(_kAccent) ?? 0;
    final raw = sp.getString(_k);
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        if (j['demo'] == true) {
          _applyDemo();
        } else {
          baseUrl = (j['baseUrl'] ?? '').toString();
          credential = (j['credential'] ?? '').toString();
          tenantName = (j['tenant'] ?? '').toString();
          user = UserProfile.fromJson(Map<String, dynamic>.from(j['user'] ?? {}));
          perms = Set<String>.from(j['perms'] ?? []);
          settings = Map<String, String>.from(j['settings'] ?? {});
          final token = (j['token'] ?? '').toString();
          final tid = asInt(j['tenantId']);
          if (baseUrl.isNotEmpty && token.isNotEmpty && tid > 0) {
            api = ApiClient(baseUrl, token: token);
            repo = LiveRepo(api!, tid);
            ops = LiveOpsRepo(api!, tid);
          }
        }
      } catch (_) {
        await sp.remove(_k);
      }
    }

    // ✅ لو مفيش جلسة محفوظة، جرب كود الفرع المحفوظ
    if (!signedIn && !demo) {
      final savedBranch = await SecureStorage.getBranchCode();
      if (savedBranch != null && savedBranch.isNotEmpty) {
        credential = savedBranch;
        final savedUrl = await SecureStorage.getServerUrl();
        if (savedUrl != null && savedUrl.isNotEmpty) {
          baseUrl = savedUrl;
        }
      }
    }

    bootstrapped = true;
    notifyListeners();
  }

  void _applyDemo() {
    demo = true;
    api = null;
    repo = DemoRepo();
    ops = DemoOpsRepo();
    tenantName = 'مستلزمات طبية — عرض تجريبي';
    user = UserProfile(id: 0, username: 'demo', fullName: 'مدير تجريبي', isAdmin: true);
    perms = {};
    settings = {'company_arabic_name': 'تالفو للمستلزمات الطبية'};
  }

  Future<void> setAccent(int i) async {
    accentIndex = i;
    final sp = await SharedPreferences.getInstance();
    await sp.setInt(_kAccent, i);
    notifyListeners();
  }

  Future<void> enterDemo() async {
    _applyDemo();
    await _persist({'demo': true});
    notifyListeners();
  }

  Future<Map<String, dynamic>> probe(String input) async {
    busy = true; error = null; notifyListeners();
    try {
      final v = input.trim();
      String url;
      String cred = v;
      if (v.startsWith('http://') || v.startsWith('https://')) {
        url = v.replaceAll(RegExp(r'/+$'), '');
        cred = '';
      } else {
        final r = await ApiClient.resolveCode(v);
        final t = Map<String, dynamic>.from(r['tenant'] ?? {});
        url = (t['primary_server_url'] ?? '').toString();
        if (url.isEmpty) throw ApiException('السيرفر الرئيسي غير مسجّل لهذا الترخيص');
        cred = v;
      }
      final client = ApiClient(url);
      final st = await client.status();
      if (st['status'] != 'online') throw ApiException('السيرفر غير متصل حالياً');
      final info = await client.initInfo();
      final tenant = Map<String, dynamic>.from(info['tenant'] ?? {});
      final users = (info['users'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final sets = <String, String>{};
      (info['settings'] as Map? ?? {}).forEach((k, val) => sets[k.toString()] = (val ?? '').toString());
      baseUrl = url;
      credential = cred.isNotEmpty ? cred : (tenant['license_key'] ?? '').toString();
      tenantName = (tenant['arabic_name'] ?? tenant['name'] ?? 'Talvo').toString();
      knownUsers = users.map((e) => (e['username'] ?? '').toString()).toList();
      settings = sets;
      api = client;

      // ✅ حفظ كود الفرع + الرابط بشكل دائم
      if (cred.isNotEmpty) {
        await SecureStorage.saveBranchCode(cred);
      }
      await SecureStorage.saveServerUrl(url);

      busy = false; notifyListeners();
      return {'url': url, 'tenant': tenantName, 'users': knownUsers};
    } catch (e) {
      busy = false; error = e.toString(); notifyListeners(); rethrow;
    }
  }

  Future<void> signIn(String username, String password) async {
    if (api == null) throw ApiException('افحص السيرفر أولاً');
    busy = true; error = null; notifyListeners();
    try {
      final isBranch = credential.toUpperCase().startsWith('BR-');
      final res = await api!.login(
        username: username, password: password,
        branchCode: isBranch ? credential : null,
        licenseKey: isBranch ? null : credential,
      );
      api!.token = res.token;
      user = UserProfile.fromJson(res.user);
      tenantName = (res.tenant['arabic_name'] ?? res.tenant['name'] ?? tenantName).toString();
      settings = res.settings.map((k, v) => MapEntry(k, (v ?? '').toString()));
      final tid = asInt(res.tenant['id'], asInt(res.user['tenant_id']));
      perms = await _loadPerms(user!.id);
      repo = LiveRepo(api!, tid);
      ops = LiveOpsRepo(api!, tid);
      demo = false;
      await _persist({
        'demo': false, 'baseUrl': baseUrl, 'token': res.token,
        'credential': credential, 'tenant': tenantName, 'tenantId': tid,
        'user': user!.toJson(), 'perms': perms.toList(), 'settings': settings,
      });

      // ✅ حفظ بيانات الدخول لو "تذكرني" مفعّل
      final remember = await SecureStorage.getRememberMe();
      if (remember) {
        await SecureStorage.saveCredentials(username, password);
      }

      busy = false; notifyListeners();
    } catch (e) {
      busy = false; error = e.toString(); notifyListeners(); rethrow;
    }
  }

  Future<Set<String>> _loadPerms(int uid) async {
    try {
      final rows = await api!.query(
        'SELECT p.name FROM permissions p '
        'JOIN user_permissions up ON p.id=up.permission_id WHERE up.user_id=? '
        'UNION '
        'SELECT p.name FROM permissions p '
        'JOIN role_permissions rp ON p.id=rp.permission_id '
        'JOIN users u ON u.role_id=rp.role_id WHERE u.id=?', [uid, uid]);
      return rows.map((e) => (e['name'] ?? '').toString()).toSet();
    } catch (_) { return {}; }
  }

  /// ✅ تسجيل الخروج — يمسح الجلسة فقط، كود الفرع يفضل محفوظ
  Future<void> signOut() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_k);
    api?.close();
    api = null; repo = null; ops = null; user = null; perms = {};
    demo = false; tenantName = ''; settings = {};

    // ✅ كود الفرع والرابط يفضلوا محفوظين — مش بنمسحهم
    // بس نمسح الكاش عشان لو دخل مستخدم تاني يشوف بياناته
    await SecureStorage.clearCache();

    // ✅ استرجع كود الفرع المحفوظ عشان شاشة الدخول تلاقيه
    final savedBranch = await SecureStorage.getBranchCode();
    if (savedBranch != null && savedBranch.isNotEmpty) {
      credential = savedBranch;
    }
    final savedUrl = await SecureStorage.getServerUrl();
    if (savedUrl != null && savedUrl.isNotEmpty) {
      baseUrl = savedUrl;
    }

    notifyListeners();
  }

  Future<void> _persist(Map<String, dynamic> j) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_k, jsonEncode(j));
  }
}