import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'fmt.dart';
import 'models.dart' show Txn;
import 'notifications.dart';
import 'repo.dart' show kCashTypes, inList;

const _kMarks = 'talvo_watch_marks';
const _kSets = 'talvo_watch_sets';
const _kSeeded = 'talvo_watch_seeded';
const _kLastRun = 'talvo_watch_lastrun';

/// مراقب الأحداث — يفحص السيرفر ويطلق إشعارات
class EventWatcher {
  static Timer? _timer;
  static bool _running = false;
  static EvStore? store;

  /// فحص دوري والتطبيق مفتوح (كل 60 ثانية)
  static void startForeground(EvStore s) {
    store = s;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => scan());
    Future.delayed(const Duration(seconds: 6), () => scan());
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
  }

  static Future<void> registerBackground() => NotifService.registerBackground();
  static Future<void> cancelBackground() => NotifService.cancelBackground();

  /// الفحص الرئيسي — يرجع عدد الإشعارات الجديدة
  static Future<int> scan() async {
    if (_running) return 0;
    _running = true;
    var count = 0;
    ApiClient? api;
    var ownClient = false;

    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('talvo.session.v1');
      if (raw == null) return 0;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      if (j['demo'] == true) return 0;

      final url = (j['baseUrl'] ?? '').toString();
      final tok = (j['token'] ?? '').toString();
      final tid = (j['tenantId'] as num?)?.toInt() ?? 0;
      if (url.isEmpty || tok.isEmpty || tid == 0) return 0;

      api = ApiClient(url, token: tok);
      ownClient = true;

      final marks = Map<String, int>.from(
          (jsonDecode(p.getString(_kMarks) ?? '{}') as Map)
              .map((k, v) => MapEntry(k.toString(), (v as num).toInt())));
      final sets = <String, Set<String>>{};
      (jsonDecode(p.getString(_kSets) ?? '{}') as Map).forEach((k, v) {
        sets[k.toString()] = Set<String>.from((v as List).map((e) => e.toString()));
      });

      final firstRun = !(p.getBool(_kSeeded) ?? false);
      final events = <EvItem>[];
      final now = DateTime.now();

      Future<List<Map<String, dynamic>>> q(String sql,
          [List<dynamic> prm = const []]) async {
        try {
          return await api!.query(sql, prm);
        } catch (_) {
          return const [];
        }
      }

      // ═══ 1. فواتير البيع ═══
      final sales = await q(
        'SELECT id, invoice_number, total, customer_id FROM sale_invoices '
        'WHERE tenant_id=? AND is_deleted=0 AND id>? '
        "AND (status IS NULL OR status NOT IN ('cancelled','merged')) "
        'ORDER BY id ASC LIMIT 40',
        [tid, marks['sale'] ?? 0],
      );
      for (final r in sales) {
        final id = asInt(r['id']);
        if (id > (marks['sale'] ?? 0)) marks['sale'] = id;
        if (firstRun) continue;
        final cust = await _name(api, 'customers', asInt(r['customer_id']));
        events.add(EvItem(
          id: 'sale_$id',
          kind: EvKind.sale,
          channel: 'sales',
          title: '🧾 فاتورة بيع جديدة',
          body: '${r['invoice_number']} · $cust · ${money(asNum(r['total']))}',
          at: now,
          refId: id,
          refType: 'invoice',
          amount: asNum(r['total']).toDouble(),
        ));
      }

      // ═══ 2. فواتير الشراء ═══
      final purch = await q(
        'SELECT id, invoice_number, total, supplier_id FROM purchase_invoices '
        "WHERE tenant_id=? AND is_deleted=0 AND id>? "
        "AND (status IS NULL OR status!='cancelled') "
        'ORDER BY id ASC LIMIT 40',
        [tid, marks['purchase'] ?? 0],
      );
      for (final r in purch) {
        final id = asInt(r['id']);
        if (id > (marks['purchase'] ?? 0)) marks['purchase'] = id;
        if (firstRun) continue;
        final sup = await _name(api, 'suppliers', asInt(r['supplier_id']));
        events.add(EvItem(
          id: 'pur_$id',
          kind: EvKind.purchase,
          channel: 'purchases',
          title: '🛒 فاتورة شراء جديدة',
          body: '${r['invoice_number']} · $sup · ${money(asNum(r['total']))}',
          at: now,
          refId: id,
          refType: 'purchase',
          amount: asNum(r['total']).toDouble(),
        ));
      }

      // ═══ 3. حركات الخزينة ═══
      final txns = await q(
        'SELECT id, transaction_type, amount, party_type, party_id, description '
        'FROM treasury_transactions WHERE tenant_id=? AND is_deleted=0 AND id>? '
        'AND ${inList('transaction_type', kCashTypes)} '
        'ORDER BY id ASC LIMIT 60',
        [tid, marks['txn'] ?? 0],
      );
      for (final r in txns) {
        final id = asInt(r['id']);
        if (id > (marks['txn'] ?? 0)) marks['txn'] = id;
        if (firstRun) continue;
        final type = (r['transaction_type'] ?? '').toString();
        final amt = asNum(r['amount']).toDouble();
        final party = await _partyName(
            api, (r['party_type'] ?? '').toString(), asInt(r['party_id']));
        final label = Txn.labels[type] ?? type;

        EvKind kind;
        String ch;
        String emoji;
        if (type == 'sale_payment' || type == 'deposit' || type == 'customer_return') {
          kind = EvKind.paymentIn; ch = 'money'; emoji = '💰';
        } else if (type == 'salary_paid' || type == 'salary_advance') {
          kind = EvKind.salary; ch = 'hr'; emoji = '👤';
        } else if (type == 'expense' || type == 'withdraw') {
          kind = EvKind.treasury; ch = 'money'; emoji = '📤';
        } else {
          kind = EvKind.paymentOut; ch = 'money'; emoji = '💸';
        }
        final desc = (r['description'] ?? '').toString();
        events.add(EvItem(
          id: 'txn_$id',
          kind: kind,
          channel: ch,
          title: '$emoji $label',
          body: '${money(amt.abs())}${party.isEmpty ? '' : ' · $party'}'
              '${desc.isEmpty ? '' : '\n$desc'}',
          at: now,
          refId: id,
          refType: 'txn',
          amount: amt,
        ));
      }

      // ═══ 4. سجلات جديدة ═══
      const specs = <List<String>>[
        ['customers', 'customer', '👥 عميل جديد', 'parties', 'name'],
        ['suppliers', 'supplier', '🚚 مورد جديد', 'parties', 'name'],
        ['products', 'product', '📦 صنف جديد', 'parties', 'name'],
        ['employees', 'employee', '🧑‍💼 موظف جديد', 'hr', 'full_name'],
      ];
      for (final sp in specs) {
        final tbl = sp[0], key = sp[1], title = sp[2], ch = sp[3], col = sp[4];
        final rows = await q(
          'SELECT id, $col nm FROM $tbl '
          'WHERE tenant_id=? AND is_deleted=0 AND id>? '
          'ORDER BY id ASC LIMIT 25',
          [tid, marks[key] ?? 0],
        );
        for (final r in rows) {
          final id = asInt(r['id']);
          if (id > (marks[key] ?? 0)) marks[key] = id;
          if (firstRun) continue;
          events.add(EvItem(
            id: '${key}_$id',
            kind: key == 'customer'
                ? EvKind.customer
                : key == 'supplier'
                    ? EvKind.supplier
                    : key == 'product'
                        ? EvKind.product
                        : EvKind.employee,
            channel: ch,
            title: title,
            body: (r['nm'] ?? '—').toString(),
            at: now,
            refId: id,
            refType: key,
          ));
        }
      }

      // ═══ 5. المخزون (state-diff) ═══
      final stock = await q(
        'SELECT id, name, quantity, min_quantity FROM products '
        'WHERE tenant_id=? AND is_deleted=0 AND is_active=1 '
        'AND quantity <= CASE WHEN min_quantity>0 THEN min_quantity ELSE 0 END '
        'LIMIT 200',
        [tid],
      );
      final outNow = <String>{};
      final lowNow = <String>{};
      for (final r in stock) {
        final id = asInt(r['id']).toString();
        if (asNum(r['quantity']) <= 0) {
          outNow.add(id);
        } else {
          lowNow.add(id);
        }
      }
      if (!firstRun) {
        final outPrev = sets['stockOut'] ?? <String>{};
        final lowPrev = sets['stockLow'] ?? <String>{};
        for (final id in outNow.difference(outPrev)) {
          final r = stock.firstWhere((e) => asInt(e['id']).toString() == id);
          events.add(EvItem(
            id: 'out_${id}_${now.millisecondsSinceEpoch}',
            kind: EvKind.stockOut,
            channel: 'stock',
            title: '⛔ صنف نفد من المخزون',
            body: '${r['name']} — الكمية صفر',
            at: now,
            refId: int.tryParse(id),
            refType: 'product',
          ));
        }
        for (final id in lowNow.difference(lowPrev)) {
          final r = stock.firstWhere((e) => asInt(e['id']).toString() == id);
          events.add(EvItem(
            id: 'low_${id}_${now.millisecondsSinceEpoch}',
            kind: EvKind.stockLow,
            channel: 'stock',
            title: '⚠️ صنف تحت الحد الأدنى',
            body: '${r['name']} — المتاح ${qty(asNum(r['quantity']))} · '
                'الحد ${qty(asNum(r['min_quantity']))}',
            at: now,
            refId: int.tryParse(id),
            refType: 'product',
          ));
        }
      }
      sets['stockOut'] = outNow;
      sets['stockLow'] = lowNow;

      // ═══ 6. الصلاحية ═══
      final today = iso(dayOnly(now));
      final soon = iso(dayOnly(now).add(const Duration(days: 30)));
      final batches = await q(
        'SELECT b.id, b.batch_number, b.expiry_date, b.quantity, '
        'p.name pname, p.id pid FROM product_batches b '
        'JOIN products p ON p.id=b.product_id '
        'WHERE b.tenant_id=? AND b.is_deleted=0 AND b.is_active=1 AND b.quantity>0 '
        'AND date(b.expiry_date)<=date(?) '
        'ORDER BY date(b.expiry_date) ASC LIMIT 100',
        [tid, soon],
      );
      final expSeen = sets['expiry'] ?? <String>{};
      for (final r in batches) {
        final bid = asInt(r['id']).toString();
        final d = daysBetween(now, asDate(r['expiry_date']) ?? now);
        final tag = d < 0 ? 'X' : (d <= 7 ? 'W' : 'M');
        final key = '$bid:$tag';
        if (expSeen.contains(key)) continue;
        expSeen.add(key);
        if (firstRun) continue;
        events.add(EvItem(
          id: 'exp_$key',
          kind: d < 0 ? EvKind.expired : EvKind.expirySoon,
          channel: 'expiry',
          title: d < 0
              ? '🚨 تشغيلة منتهية الصلاحية'
              : (d <= 7 ? '⏰ تشغيلة تنتهي خلال أسبوع' : '📅 تشغيلة قربت تنتهي'),
          body: '${r['pname']} · ${r['batch_number']}\n'
              '${d < 0 ? 'انتهت منذ ${-d} يوم' : 'باقي $d يوم'} · '
              '${qty(asNum(r['quantity']))} وحدة',
          at: now,
          refId: asInt(r['pid']),
          refType: 'product',
          days: d,
        ));
      }
      sets['expiry'] = expSeen;

      // ═══ 7. المتأخرات ═══
      final od = await q(
        'SELECT s.id, s.invoice_number, s.remaining, s.due_date, c.name cname '
        'FROM sale_invoices s LEFT JOIN customers c ON c.id=s.customer_id '
        'WHERE s.tenant_id=? AND s.is_deleted=0 AND s.remaining>0 '
        "AND (s.status IS NULL OR s.status NOT IN ('cancelled','merged')) "
        'AND s.due_date IS NOT NULL AND date(s.due_date)<date(?) '
        'ORDER BY date(s.due_date) ASC LIMIT 100',
        [tid, today],
      );
      final odSeen = sets['overdue'] ?? <String>{};
      for (final r in od) {
        final sid = asInt(r['id']).toString();
        final d = daysBetween(asDate(r['due_date']) ?? now, now);
        final bucket = d > 90 ? '90' : (d > 60 ? '60' : (d > 30 ? '30' : '0'));
        final key = '$sid:$bucket';
        if (odSeen.contains(key)) continue;
        odSeen.add(key);
        if (firstRun) continue;
        events.add(EvItem(
          id: 'od_$key',
          kind: EvKind.overdue,
          channel: 'overdue',
          title: d > 60 ? '🔴 متأخرات حرجة' : '💰 فاتورة متأخرة',
          body: '${r['cname'] ?? 'نقدي'} · ${r['invoice_number']}\n'
              'متأخر $d يوم · ${money(asNum(r['remaining']))}',
          at: now,
          refId: asInt(r['id']),
          refType: 'invoice',
          amount: asNum(r['remaining']).toDouble(),
          days: d,
        ));
      }
      sets['overdue'] = odSeen;

      // ═══ الحفظ ═══
      await p.setString(_kMarks, jsonEncode(marks));
      await p.setString(
          _kSets, jsonEncode(sets.map((k, v) => MapEntry(k, v.toList()))));
      await p.setBool(_kSeeded, true);
      await p.setInt(_kLastRun, now.millisecondsSinceEpoch);

      // ═══ الإطلاق (بدون تكرار) ═══
      if (events.isNotEmpty) {
        final existing = store?.ids ?? <String>{};
        final fresh = events.where((e) => !existing.contains(e.id)).toList();
        await NotifService.showAll(fresh);
        count = fresh.length;
      }
    } catch (e) {
      debugPrint('⚠️ Watcher error: $e');
    } finally {
      if (ownClient) api?.close();
      _running = false;
    }
    return count;
  }

  static Future<String> _name(ApiClient api, String table, int id) async {
    if (id <= 0) return 'نقدي';
    try {
      final r = await api.query('SELECT name FROM $table WHERE id=? LIMIT 1', [id]);
      return r.isEmpty ? '—' : (r.first['name'] ?? '—').toString();
    } catch (_) {
      return '—';
    }
  }

  static Future<String> _partyName(ApiClient api, String type, int id) async {
    if (id <= 0) return '';
    switch (type) {
      case 'customer':
        return _name(api, 'customers', id);
      case 'supplier':
        return _name(api, 'suppliers', id);
      case 'employee':
        try {
          final r = await api
              .query('SELECT full_name FROM employees WHERE id=? LIMIT 1', [id]);
          return r.isEmpty ? '' : (r.first['full_name'] ?? '').toString();
        } catch (_) {
          return '';
        }
      default:
        return '';
    }
  }

  static Future<DateTime?> lastRun() async {
    final p = await SharedPreferences.getInstance();
    final t = p.getInt(_kLastRun);
    return t == null ? null : DateTime.fromMillisecondsSinceEpoch(t);
  }

  static Future<void> reset() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kMarks);
    await p.remove(_kSets);
    await p.remove(_kSeeded);
  }
}