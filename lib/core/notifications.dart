import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notif_backend_stub.dart'
    if (dart.library.io) 'notif_backend_io.dart' as backend;

/// نوع الحدث
enum EvKind {
  sale, purchase, paymentIn, paymentOut, treasury,
  stockOut, stockLow, expirySoon, expired,
  overdue, customer, supplier, product, employee, salary, security,
}

/// مواصفات قناة إشعار
class EvChannel {
  final String id, name, description;
  final bool high;
  const EvChannel(this.id, this.name, this.description, {this.high = false});
}

const kChannels = <String, EvChannel>{
  'sales': EvChannel('sales', 'المبيعات', 'فواتير البيع الجديدة والمرتجعات', high: true),
  'purchases': EvChannel('purchases', 'المشتريات', 'فواتير الشراء والاستلام'),
  'money': EvChannel('money', 'الخزينة والدفعات', 'المقبوضات والمدفوعات والمصروفات', high: true),
  'stock': EvChannel('stock', 'المخزون', 'نفاد الأصناف والحد الأدنى', high: true),
  'expiry': EvChannel('expiry', 'الصلاحية', 'التشغيلات المنتهية والقرب من الانتهاء', high: true),
  'overdue': EvChannel('overdue', 'المتأخرات', 'الفواتير المتأخرة عن السداد', high: true),
  'parties': EvChannel('parties', 'العملاء والموردون', 'إضافة عملاء وموردين وأصناف'),
  'hr': EvChannel('hr', 'الموظفون والرواتب', 'صرف الرواتب والسلف'),
  'security': EvChannel('security', 'الأمان', 'تسجيل الدخول والجلسات', high: true),
};

/// حدث واحد
class EvItem {
  final String id;
  final EvKind kind;
  final String channel;
  final String title, body;
  final DateTime at;
  final int? refId;
  final String refType;
  final double amount;
  final int days;
  final bool read;

  EvItem({
    required this.id,
    required this.kind,
    required this.channel,
    required this.title,
    required this.body,
    required this.at,
    this.refId,
    this.refType = '',
    this.amount = 0,
    this.days = 0,
    this.read = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'channel': channel,
        'title': title,
        'body': body,
        'at': at.millisecondsSinceEpoch,
        'refId': refId,
        'refType': refType,
        'amount': amount,
        'days': days,
        'read': read,
      };

  factory EvItem.fromJson(Map<String, dynamic> j) => EvItem(
        id: j['id'].toString(),
        kind: EvKind.values.firstWhere(
          (e) => e.name == j['kind'],
          orElse: () => EvKind.treasury,
        ),
        channel: (j['channel'] ?? 'money').toString(),
        title: (j['title'] ?? '').toString(),
        body: (j['body'] ?? '').toString(),
        at: DateTime.fromMillisecondsSinceEpoch(
            (j['at'] as num?)?.toInt() ?? 0),
        refId: j['refId'] == null ? null : (j['refId'] as num).toInt(),
        refType: (j['refType'] ?? '').toString(),
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        days: (j['days'] as num?)?.toInt() ?? 0,
        read: j['read'] == true,
      );

  EvItem markRead() => EvItem(
        id: id, kind: kind, channel: channel, title: title, body: body,
        at: at, refId: refId, refType: refType, amount: amount,
        days: days, read: true,
      );
}

/// سجل الإشعارات المحلي
class EvStore extends ChangeNotifier {
  static const _kLog = 'talvo_ev_log';
  static const _kMax = 250;

  List<EvItem> items = [];
  bool loaded = false;

  int get unread => items.where((e) => !e.read).length;

  Set<String> get ids => items.map((e) => e.id).toSet();

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kLog);
    if (raw != null) {
      try {
        final l = jsonDecode(raw) as List;
        items = l
            .map((e) => EvItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        items = [];
      }
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> add(EvItem e) async {
    items.insert(0, e);
    if (items.length > _kMax) items = items.sublist(0, _kMax);
    await _save();
    notifyListeners();
  }

  Future<void> addAll(List<EvItem> list) async {
    if (list.isEmpty) return;
    items.insertAll(0, list);
    if (items.length > _kMax) items = items.sublist(0, _kMax);
    await _save();
    notifyListeners();
  }

  Future<void> markRead(String id) async {
    final i = items.indexWhere((e) => e.id == id);
    if (i < 0) return;
    items[i] = items[i].markRead();
    await _save();
    notifyListeners();
  }

  Future<void> markAllRead() async {
    items = items.map((e) => e.markRead()).toList();
    await _save();
    notifyListeners();
  }

  Future<void> clear() async {
    items = [];
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
        _kLog, jsonEncode(items.map((e) => e.toJson()).toList()));
  }
}

/// خدمة الإشعارات (واجهة موحّدة)
class NotifService {
  static const _kEnabled = 'talvo_notif_enabled';
  static const _kOff = 'talvo_notif_off';
  static const _kQuiet = 'talvo_notif_quiet';

  static EvStore? store;
  static bool enabled = true;
  static bool quietMode = false;
  static Set<String> offChannels = {};
  static bool _ready = false;

  /// Payload آخر إشعار تم الضغط عليه
  static String? pendingPayload;

  static Future<void> init({EvStore? evStore}) async {
    store = evStore ?? store;
    final p = await SharedPreferences.getInstance();
    enabled = p.getBool(_kEnabled) ?? true;
    quietMode = p.getBool(_kQuiet) ?? false;
    offChannels = (p.getStringList(_kOff) ?? []).toSet();

    await backend.NotifBackend.init(
      channels: kChannels.values
          .map((c) => {
                'id': c.id,
                'name': c.name,
                'desc': c.description,
                'high': c.high,
              })
          .toList(),
      onTap: (payload) => pendingPayload = payload,
    );
    _ready = true;
  }

  static Future<bool> requestPermission() =>
      backend.NotifBackend.requestPermission();

  static bool _allowed(EvItem e) =>
      _ready && enabled && !offChannels.contains(e.channel);

  /// عرض إشعار واحد + تسجيله
  static Future<void> show(EvItem e) async {
    await store?.add(e);
    if (!_allowed(e)) return;
    final c = kChannels[e.channel] ?? kChannels['money']!;
    await backend.NotifBackend.show(
      id: e.id.hashCode & 0x7FFFFFFF,
      channelId: c.id,
      channelName: c.name,
      channelDesc: c.description,
      title: e.title,
      body: e.body,
      high: c.high,
      sound: !quietMode,
      payload: jsonEncode({
        'refType': e.refType,
        'refId': e.refId,
        'kind': e.kind.name,
      }),
    );
  }

  /// عرض مجموعة
  static Future<void> showAll(List<EvItem> list) async {
    if (list.isEmpty) return;
    await store?.addAll(list);
    for (final e in list) {
      if (!_allowed(e)) continue;
      final c = kChannels[e.channel] ?? kChannels['money']!;
      await backend.NotifBackend.show(
        id: e.id.hashCode & 0x7FFFFFFF,
        channelId: c.id,
        channelName: c.name,
        channelDesc: c.description,
        title: e.title,
        body: e.body,
        high: c.high,
        sound: !quietMode,
        payload: jsonEncode({
          'refType': e.refType,
          'refId': e.refId,
          'kind': e.kind.name,
        }),
      );
    }
  }

  static Future<void> setEnabled(bool v) async {
    enabled = v;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEnabled, v);
    if (!v) await backend.NotifBackend.cancelAll();
  }

  static Future<void> toggleChannel(String id, bool on) async {
    if (on) {
      offChannels.remove(id);
    } else {
      offChannels.add(id);
    }
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kOff, offChannels.toList());
  }

  static Future<void> setQuiet(bool v) async {
    quietMode = v;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kQuiet, v);
  }

  static Future<void> cancelAll() => backend.NotifBackend.cancelAll();

  static Future<void> registerBackground() =>
      backend.NotifBackend.registerBackground();

  static Future<void> cancelBackground() =>
      backend.NotifBackend.cancelBackground();
}