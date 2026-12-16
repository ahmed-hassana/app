import 'dart:math';
import 'api.dart';
import 'fmt.dart';
import 'models.dart';
import 'ops_models.dart';
import 'repo.dart' show kCashTypes, ph, inList;

abstract class OpsRepo {
  String get label;
  Future<DayBook> dayBook(DateTime day, {String partyType, String type});
  Future<MonthBook> monthBook(int year, int month);
  Future<Page<Purchase>> purchases(PurchaseQuery q);
  Future<PurchaseDetail> purchase(int id);
  Future<List<Employee>> employees({String search, String filter});
  Future<EmployeeDetail> employee(int id);
  Future<List<AlertItem>> alerts();
  Future<List<NamedValue>> tableCounts();
}

// ══════════════════════════ LIVE ══════════════════════════
class LiveOpsRepo implements OpsRepo {
  final ApiClient api;
  final int tenantId;
  LiveOpsRepo(this.api, this.tenantId);

  @override
  String get label => 'الماستر · مباشر';

  String get _cash => inList('transaction_type', kCashTypes);
  static const _liveSale = "(status IS NULL OR status NOT IN ('cancelled','merged'))";

  String get _partyName => 'CASE tt.party_type '
      " WHEN 'customer' THEN (SELECT name FROM customers WHERE id=tt.party_id) "
      " WHEN 'supplier' THEN (SELECT name FROM suppliers WHERE id=tt.party_id) "
      " WHEN 'employee' THEN (SELECT full_name FROM employees WHERE id=tt.party_id) "
      " ELSE 'عام' END";

  Future<double> _sum(String sql, List<Object?> p) async {
    final r = await api.query(sql, p);
    if (r.isEmpty) return 0;
    return asNum(r.first.values.first).toDouble();
  }

  List<String> _filters(String partyType, String type) {
    final w = <String>['tt.tenant_id=?', 'tt.is_deleted=0'];
    if (type == 'all' || type.isEmpty) {
      w.add(inList('tt.transaction_type', kCashTypes));
    } else if (type == 'in') {
      w.add(inList('tt.transaction_type', kCashTypes)); w.add('tt.amount>0');
    } else if (type == 'out') {
      w.add(inList('tt.transaction_type', kCashTypes)); w.add('tt.amount<0');
    } else {
      w.add('tt.transaction_type=?');
    }
    if (partyType != 'all' && partyType.isNotEmpty) w.add('tt.party_type=?');
    return w;
  }

  List<Object?> _params(String partyType, String type) {
    final p = <Object?>[tenantId];

    if (type == 'all' || type.isEmpty || type == 'in' || type == 'out') {
      p.addAll(kCashTypes);
    } else {
      p.add(type);
    }

    if (partyType != 'all' && partyType.isNotEmpty) {
      p.add(partyType);
    }

    return p;
  }
  @override
  Future<DayBook> dayBook(DateTime day,
      {String partyType = 'all', String type = 'all'}) async {
    final d = iso(dayOnly(day));
    final t = tenantId;

    final opening = await _sum(
      'SELECT COALESCE(SUM(amount),0) FROM treasury_transactions '
      'WHERE tenant_id=? AND is_deleted=0 AND $_cash '
      'AND date(transaction_date) < date(?)',
      [t, ...kCashTypes, d]);

    final w = _filters(partyType, type);
    final p = _params(partyType, type);
    final where = '${w.join(' AND ')} AND date(tt.transaction_date)=date(?)';

    final agg = (await api.query(
      'SELECT COALESCE(SUM(CASE WHEN tt.amount>0 THEN tt.amount ELSE 0 END),0) inc,'
      ' COALESCE(SUM(CASE WHEN tt.amount<0 THEN -tt.amount ELSE 0 END),0) outg,'
      ' COUNT(*) n FROM treasury_transactions tt WHERE $where', [...p, d])).first;

    final rows = await api.query(
      'SELECT tt.*, $_partyName party_name,'
      ' (SELECT full_name FROM users WHERE id=tt.user_id) user_name '
      'FROM treasury_transactions tt WHERE $where '
      'ORDER BY tt.transaction_date ASC', [...p, d]);

    final byPartyRows = await api.query(
      'SELECT tt.party_type k, COALESCE(SUM(tt.amount),0) v '
      'FROM treasury_transactions tt WHERE $where GROUP BY tt.party_type',
      [...p, d]);

    final byTypeRows = await api.query(
      'SELECT tt.transaction_type k, COALESCE(SUM(ABS(tt.amount)),0) v, COUNT(*) n '
      'FROM treasury_transactions tt WHERE $where '
      'GROUP BY tt.transaction_type ORDER BY v DESC', [...p, d]);

    final sale = (await api.query(
      'SELECT COUNT(*) c, COALESCE(SUM(total),0) t FROM sale_invoices '
      'WHERE tenant_id=? AND is_deleted=0 AND $_liveSale '
      'AND date(invoice_date)=date(?)', [t, d])).first;

    final purch = (await api.query(
      'SELECT COUNT(*) c, COALESCE(SUM(total),0) t FROM purchase_invoices '
      'WHERE tenant_id=? AND is_deleted=0 AND (status IS NULL OR status!=\'cancelled\') '
      'AND date(invoice_date)=date(?)', [t, d])).first;

    final rets = await _sum(
      'SELECT COALESCE(SUM(total_amount),0) FROM sales_returns '
      'WHERE tenant_id=? AND is_deleted=0 AND date(return_date)=date(?)',
      [t, iso(dayOnly(DateTime.now()))]);

    final collect = await _sum(
      'SELECT COALESCE(SUM(amount),0) FROM treasury_transactions '
      'WHERE tenant_id=? AND is_deleted=0 AND transaction_type=\'sale_payment\' '
      'AND amount>0 AND date(transaction_date)=date(?)', [t, d]);

    final expense = await _sum(
      'SELECT COALESCE(SUM(-amount),0) FROM treasury_transactions '
      'WHERE tenant_id=? AND is_deleted=0 AND transaction_type=\'expense\' '
      'AND amount<0 AND date(transaction_date)=date(?)', [t, d]);

    final inc = asNum(agg['inc']).toDouble();
    final outg = asNum(agg['outg']).toDouble();

    return DayBook(
      day: dayOnly(day),
      opening: opening, incoming: inc, outgoing: outg,
      closing: opening + inc - outg,
      salesTotal: asNum(sale['t']).toDouble(),
      salesCount: asInt(sale['c']),
      purchasesTotal: asNum(purch['t']).toDouble(),
      purchasesCount: asInt(purch['c']),
      collectionsTotal: collect, expensesTotal: expense, returnsTotal: rets,
      txns: rows.map(CashTxn.fromMap).toList(),
      byParty: {
        for (final r in byPartyRows) r['k'].toString(): asNum(r['v']).toDouble()
      },
      byType: byTypeRows
          .map((r) => NamedValue(
              Txn.labels[r['k'].toString()] ?? r['k'].toString(),
              asNum(r['v']).toDouble(),
              extra: asNum(r['n']).toDouble(), hint: 'حركة'))
          .toList(),
    );
  }

  @override
  Future<MonthBook> monthBook(int year, int month) async {
    final t = tenantId;
    final start = DateTime(year, month, 1);
    final end = month == 12 ? DateTime(year + 1, 1, 1) : DateTime(year, month + 1, 1);
    final prevStart = month == 1 ? DateTime(year - 1, 12, 1) : DateTime(year, month - 1, 1);
    final s = iso(start), e = iso(end), ps = iso(prevStart);

    final opening = await _sum(
      'SELECT COALESCE(SUM(amount),0) FROM treasury_transactions '
      'WHERE tenant_id=? AND is_deleted=0 AND $_cash AND date(transaction_date)<date(?)',
      [t, ...kCashTypes, s]);

    final agg = (await api.query(
      'SELECT COALESCE(SUM(CASE WHEN amount>0 THEN amount ELSE 0 END),0) inc,'
      ' COALESCE(SUM(CASE WHEN amount<0 THEN -amount ELSE 0 END),0) outg, COUNT(*) n '
      'FROM treasury_transactions WHERE tenant_id=? AND is_deleted=0 AND $_cash '
      'AND date(transaction_date)>=date(?) AND date(transaction_date)<date(?)',
      [t, ...kCashTypes, s, e])).first;

    final prev = (await api.query(
      'SELECT COALESCE(SUM(CASE WHEN amount>0 THEN amount ELSE 0 END),0) inc,'
      ' COALESCE(SUM(CASE WHEN amount<0 THEN -amount ELSE 0 END),0) outg '
      'FROM treasury_transactions WHERE tenant_id=? AND is_deleted=0 AND $_cash '
      'AND date(transaction_date)>=date(?) AND date(transaction_date)<date(?)',
      [t, ...kCashTypes, ps, s])).first;

    final daily = await api.query(
      'SELECT date(transaction_date) d,'
      ' COALESCE(SUM(CASE WHEN amount>0 THEN amount ELSE 0 END),0) i,'
      ' COALESCE(SUM(CASE WHEN amount<0 THEN -amount ELSE 0 END),0) o,'
      " COALESCE(SUM(CASE WHEN transaction_type='sale_payment' AND amount>0 "
      '   THEN amount ELSE 0 END),0) col '
      'FROM treasury_transactions WHERE tenant_id=? AND is_deleted=0 AND $_cash '
      'AND date(transaction_date)>=date(?) AND date(transaction_date)<date(?) '
      'GROUP BY date(transaction_date) ORDER BY d',
      [t, ...kCashTypes, s, e]);

    final salesDaily = await api.query(
      'SELECT date(invoice_date) d, COUNT(*) c, COALESCE(SUM(total),0) t '
      'FROM sale_invoices WHERE tenant_id=? AND is_deleted=0 AND $_liveSale '
      'AND date(invoice_date)>=date(?) AND date(invoice_date)<date(?) '
      'GROUP BY date(invoice_date)', [t, s, e]);

    final dm = {for (final r in daily) r['d'].toString().substring(0, 10): r};
    final sm = {for (final r in salesDaily) r['d'].toString().substring(0, 10): r};
    final days = <DayPoint>[];
    final nDays = end.difference(start).inDays;
    for (var i = 0; i < nDays; i++) {
      final d = start.add(Duration(days: i));
      final k = iso(d);
      final r = dm[k]; final sr = sm[k];
      days.add(DayPoint(d,
        sales: asNum(sr?['t']).toDouble(),
        count: asInt(sr?['c']),
        incoming: asNum(r?['i']).toDouble(),
        outgoing: asNum(r?['o']).toDouble(),
        collections: asNum(r?['col']).toDouble()));
    }

    final byType = await api.query(
      'SELECT transaction_type k, COALESCE(SUM(ABS(amount)),0) v, COUNT(*) n '
      'FROM treasury_transactions WHERE tenant_id=? AND is_deleted=0 AND $_cash '
      'AND date(transaction_date)>=date(?) AND date(transaction_date)<date(?) '
      'GROUP BY transaction_type ORDER BY v DESC',
      [t, ...kCashTypes, s, e]);

    final byParty = await api.query(
      'SELECT party_type k, COALESCE(SUM(amount),0) v FROM treasury_transactions '
      'WHERE tenant_id=? AND is_deleted=0 AND $_cash '
      'AND date(transaction_date)>=date(?) AND date(transaction_date)<date(?) '
      'GROUP BY party_type',
      [t, ...kCashTypes, s, e]);

    final txns = await api.query(
      'SELECT tt.*, $_partyName party_name,'
      ' (SELECT full_name FROM users WHERE id=tt.user_id) user_name '
      'FROM treasury_transactions tt WHERE tt.tenant_id=? AND tt.is_deleted=0 '
      'AND ${inList('tt.transaction_type', kCashTypes)} '
      'AND date(tt.transaction_date)>=date(?) AND date(tt.transaction_date)<date(?) '
      'ORDER BY tt.transaction_date DESC LIMIT 300',
      [t, ...kCashTypes, s, e]);

    final purchTotal = await _sum(
      'SELECT COALESCE(SUM(total),0) FROM purchase_invoices '
      'WHERE tenant_id=? AND is_deleted=0 AND (status IS NULL OR status!=\'cancelled\') '
      'AND date(invoice_date)>=date(?) AND date(invoice_date)<date(?)', [t, s, e]);

    final expense = await _sum(
      'SELECT COALESCE(SUM(-amount),0) FROM treasury_transactions '
      'WHERE tenant_id=? AND is_deleted=0 AND transaction_type=\'expense\' AND amount<0 '
      'AND date(transaction_date)>=date(?) AND date(transaction_date)<date(?)', [t, s, e]);

    final inc = asNum(agg['inc']).toDouble();
    final outg = asNum(agg['outg']).toDouble();

    return MonthBook(
      year: year, month: month,
      opening: opening, incoming: inc, outgoing: outg, closing: opening + inc - outg,
      prevIncoming: asNum(prev['inc']).toDouble(),
      prevOutgoing: asNum(prev['outg']).toDouble(),
      salesTotal: days.fold(0.0, (a, b) => a + b.sales),
      salesCount: days.fold(0, (a, b) => a + b.count),
      purchasesTotal: purchTotal, expensesTotal: expense,
      collectionsTotal: days.fold(0.0, (a, b) => a + b.collections),
      txnCount: asInt(agg['n']),
      days: days,
      byType: byType.map((r) => NamedValue(
          Txn.labels[r['k'].toString()] ?? r['k'].toString(),
          asNum(r['v']).toDouble(),
          extra: asNum(r['n']).toDouble(), hint: 'حركة')).toList(),
      byParty: {for (final r in byParty) r['k'].toString(): asNum(r['v']).toDouble()},
      txns: txns.map(CashTxn.fromMap).toList(),
    );
  }

  @override
  Future<Page<Purchase>> purchases(PurchaseQuery q) async {
    final w = <String>['p.tenant_id=?', 'p.is_deleted=0', '(p.is_return IS NULL OR p.is_return=0)'];
    final p = <Object?>[tenantId];
    if (q.search.trim().isNotEmpty) {
      final s = '%${q.search.trim()}%';
      w.add('(p.invoice_number LIKE ? OR p.po_number LIKE ? OR sup.name LIKE ?)');
      p.addAll([s, s, s]);
    }
    switch (q.status) {
      case 'pending': w.add("p.status='pending'"); break;
      case 'partial': w.add("p.status='partially_received'"); break;
      case 'completed': w.add("(p.status='completed' OR p.is_received=1)"); break;
      case 'unpaid': w.add('p.remaining>0.009'); break;
      case 'paid': w.add('p.remaining<=0.009'); break;
      case 'cancelled': w.add("p.status='cancelled'"); break;
      default: w.add("(p.status IS NULL OR p.status!='cancelled')");
    }
    if (q.supplierId != null) { w.add('p.supplier_id=?'); p.add(q.supplierId); }

    const join = 'FROM purchase_invoices p LEFT JOIN suppliers sup ON sup.id=p.supplier_id';
    final where = w.join(' AND ');

    final agg = (await api.query(
      'SELECT COUNT(*) n, COALESCE(SUM(p.total),0) t, COALESCE(SUM(p.paid),0) pd,'
      ' COALESCE(SUM(p.remaining),0) rm $join WHERE $where', p)).first;

    const cols = {
      'date': 'p.invoice_date', 'total': 'p.total',
      'remaining': 'p.remaining', 'number': 'p.invoice_number',
      'supplier': 'sup.name',
    };
    final order = cols[q.sort] ?? 'p.invoice_date';

    final rows = await api.query(
      'SELECT p.*, sup.name supplier_name, sup.phone supplier_phone,'
      ' (SELECT COUNT(*) FROM purchase_invoice_items i WHERE i.invoice_id=p.id) item_count,'
      ' (SELECT COALESCE(SUM(i.quantity),0) FROM purchase_invoice_items i WHERE i.invoice_id=p.id) ordered_qty,'
      ' (SELECT COALESCE(SUM(i.received_quantity),0) FROM purchase_invoice_items i WHERE i.invoice_id=p.id) received_qty '
      '$join WHERE $where ORDER BY $order ${q.desc ? 'DESC' : 'ASC'}, p.id DESC LIMIT ? OFFSET ?',
      [...p, q.perPage, (q.page - 1) * q.perPage]);

    return Page(rows.map(Purchase.fromMap).toList(), asInt(agg['n']), q.page, q.perPage,
      sums: {
        'total': asNum(agg['t']).toDouble(),
        'paid': asNum(agg['pd']).toDouble(),
        'remaining': asNum(agg['rm']).toDouble(),
      });
  }

  @override
  Future<PurchaseDetail> purchase(int id) async {
    final rows = await api.query(
      'SELECT p.*, sup.name supplier_name, sup.phone supplier_phone,'
      ' (SELECT COUNT(*) FROM purchase_invoice_items i WHERE i.invoice_id=p.id) item_count,'
      ' (SELECT COALESCE(SUM(i.quantity),0) FROM purchase_invoice_items i WHERE i.invoice_id=p.id) ordered_qty,'
      ' (SELECT COALESCE(SUM(i.received_quantity),0) FROM purchase_invoice_items i WHERE i.invoice_id=p.id) received_qty '
      'FROM purchase_invoices p LEFT JOIN suppliers sup ON sup.id=p.supplier_id '
      'WHERE p.id=? AND p.tenant_id=?', [id, tenantId]);
    if (rows.isEmpty) throw ApiException('فاتورة الشراء غير موجودة');
    final pu = Purchase.fromMap(rows.first);

    final lines = await api.query(
      'SELECT i.*, pr.name product_name, pr.unit FROM purchase_invoice_items i '
      'LEFT JOIN products pr ON pr.id=i.product_id '
      'WHERE i.invoice_id=? AND i.tenant_id=? ORDER BY i.id', [id, tenantId]);

    final pays = await api.query(
      'SELECT tt.*, $_partyName party_name FROM treasury_transactions tt '
      'WHERE tt.tenant_id=? AND tt.reference_type=\'purchase_invoice\' '
      'AND tt.reference_id=? AND tt.is_deleted=0 '
      'ORDER BY tt.transaction_date DESC LIMIT 40', [tenantId, id]);

    final m = rows.first;
    return PurchaseDetail(
      purchase: pu,
      lines: lines.map(PurchaseLine.fromMap).toList(),
      payments: pays.map(CashTxn.fromMap).toList(),
      subtotal: asNum(m['subtotal']).toDouble(),
      discount: asNum(m['discount']).toDouble(),
      tax: asNum(m['tax']).toDouble(),
      taxRate: asNum(m['tax_rate']).toDouble(),
      notes: (m['notes'] ?? '').toString(),
    );
  }

  @override
  Future<List<Employee>> employees({String search = '', String filter = 'all'}) async {
    final w = <String>['e.tenant_id=?', 'e.is_deleted=0'];
    final p = <Object?>[tenantId];
    if (search.trim().isNotEmpty) {
      final s = '%${search.trim()}%';
      w.add('(e.full_name LIKE ? OR e.employee_id LIKE ? OR e.phone LIKE ? OR e.position LIKE ?)');
      p.addAll([s, s, s, s]);
    }
    switch (filter) {
      case 'active': w.add('e.is_active=1'); break;
      case 'inactive': w.add('e.is_active=0'); break;
    }
    final rows = await api.query(
      'SELECT e.*,'
      ' (SELECT COALESCE(SUM(t.amount),0) FROM treasury_transactions t '
      '   WHERE t.party_type=\'employee\' AND t.party_id=e.id AND t.tenant_id=e.tenant_id '
      '   AND t.is_deleted=0) balance,'
      ' (SELECT COALESCE(SUM(-t.amount),0) FROM treasury_transactions t '
      '   WHERE t.party_type=\'employee\' AND t.party_id=e.id AND t.tenant_id=e.tenant_id '
      "   AND t.is_deleted=0 AND t.transaction_type IN ('salary_advance','advance')) advances,"
      ' (SELECT COALESCE(SUM(t.amount),0) FROM treasury_transactions t '
      '   WHERE t.party_type=\'employee\' AND t.party_id=e.id AND t.tenant_id=e.tenant_id '
      "   AND t.is_deleted=0 AND t.transaction_type='salary_earned') earned,"
      ' (SELECT COALESCE(SUM(-t.amount),0) FROM treasury_transactions t '
      '   WHERE t.party_type=\'employee\' AND t.party_id=e.id AND t.tenant_id=e.tenant_id '
      "   AND t.is_deleted=0 AND t.transaction_type IN ('salary_paid','salary')) paid_out,"
      ' (COALESCE(e.total_bonus,0)+COALESCE(e.total_allowance,0)+COALESCE(e.total_commission,0)'
      '  +COALESCE(e.total_grant,0)+COALESCE(e.total_compensation,0)) extras '
      'FROM employees e WHERE ${w.join(' AND ')} ORDER BY e.full_name ASC LIMIT 300', p);

    var list = rows.map(Employee.fromMap).toList();
    if (filter == 'due') list = list.where((e) => e.balance > 0.009).toList();
    if (filter == 'debt') list = list.where((e) => e.balance < -0.009).toList();
    return list;
  }

  @override
  Future<EmployeeDetail> employee(int id) async {
    final list = await employees();
    final e = list.firstWhere((x) => x.id == id,
        orElse: () => Employee(id: id, name: 'موظف'));
    final rows = await api.query(
      'SELECT tt.*, $_partyName party_name,'
      ' (SELECT full_name FROM users WHERE id=tt.user_id) user_name '
      'FROM treasury_transactions tt WHERE tt.tenant_id=? '
      "AND tt.party_type='employee' AND tt.party_id=? AND tt.is_deleted=0 "
      'ORDER BY tt.transaction_date DESC LIMIT 120', [tenantId, id]);
    return EmployeeDetail(employee: e, txns: rows.map(CashTxn.fromMap).toList());
  }

  @override
  Future<List<AlertItem>> alerts() async {
    final t = tenantId;
    final today = iso(dayOnly(DateTime.now()));
    final out = <AlertItem>[];

    final exp = await api.query(
      'SELECT b.id, b.batch_number, b.expiry_date, b.quantity, b.avg_cost, b.purchase_price,'
      ' p.name product_name, p.id pid FROM product_batches b '
      'JOIN products p ON p.id=b.product_id '
      'WHERE b.tenant_id=? AND b.is_deleted=0 AND b.is_active=1 AND b.quantity>0 '
      'AND date(b.expiry_date)<=date(?) ORDER BY date(b.expiry_date) ASC LIMIT 60',
      [t, iso(dayOnly(DateTime.now()).add(const Duration(days: 30)))]);
    for (final r in exp) {
      final d = daysBetween(DateTime.now(), asDate(r['expiry_date']) ?? DateTime.now());
      out.add(AlertItem(
        kind: AlertKind.expiry,
        title: (r['product_name'] ?? '').toString(),
        subtitle: '${r['batch_number']} · ${qty(asNum(r['quantity']))} وحدة · ${dateNum(asDate(r['expiry_date']))}',
        refType: 'product', refId: asInt(r['pid']),
        value: asNum(r['quantity']).toDouble() *
            (asNum(r['avg_cost']) > 0 ? asNum(r['avg_cost']).toDouble() : asNum(r['purchase_price']).toDouble()),
        days: d, severity: d < 0 ? 2 : (d <= 30 ? 2 : 1),
      ));
    }

    final stock = await api.query(
      'SELECT id, name, product_id, quantity, min_quantity FROM products '
      'WHERE tenant_id=? AND is_deleted=0 AND is_active=1 '
      'AND quantity<=CASE WHEN min_quantity>0 THEN min_quantity ELSE 0 END '
      'ORDER BY quantity ASC LIMIT 60', [t]);
    for (final r in stock) {
      final q = asNum(r['quantity']).toDouble();
      out.add(AlertItem(
        kind: AlertKind.stock,
        title: (r['name'] ?? '').toString(),
        subtitle: '${r['product_id']} · المتاح ${qty(q)} · الحد ${qty(asNum(r['min_quantity']))}',
        refType: 'product', refId: asInt(r['id']),
        value: q, days: 0, severity: q <= 0 ? 2 : 1,
      ));
    }

    final od = await api.query(
      'SELECT s.id, s.invoice_number, s.due_date, s.remaining, c.name cname '
      'FROM sale_invoices s LEFT JOIN customers c ON c.id=s.customer_id '
      'WHERE s.tenant_id=? AND s.is_deleted=0 AND $_liveSale AND s.remaining>0 '
      'AND s.due_date IS NOT NULL AND date(s.due_date)<date(?) '
      'ORDER BY date(s.due_date) ASC LIMIT 60', [t, today]);
    for (final r in od) {
      final d = daysBetween(asDate(r['due_date']) ?? DateTime.now(), DateTime.now());
      out.add(AlertItem(
        kind: AlertKind.overdue,
        title: (r['cname'] ?? 'نقدي').toString(),
        subtitle: '${r['invoice_number']} · متأخر $d يوم',
        refType: 'invoice', refId: asInt(r['id']),
        value: asNum(r['remaining']).toDouble(), days: d,
        severity: d > 60 ? 2 : 1,
      ));
    }

    final cr = await api.query(
      'SELECT id, name, customer_id, balance, credit_limit FROM customers '
      'WHERE tenant_id=? AND is_deleted=0 AND credit_limit>0 AND balance>credit_limit '
      'ORDER BY (balance-credit_limit) DESC LIMIT 40', [t]);
    for (final r in cr) {
      out.add(AlertItem(
        kind: AlertKind.credit,
        title: (r['name'] ?? '').toString(),
        subtitle: '${r['customer_id']} · تجاوز ${money(asNum(r['balance']) - asNum(r['credit_limit']))}',
        refType: 'customer', refId: asInt(r['id']),
        value: asNum(r['balance']).toDouble(), days: 0, severity: 2,
      ));
    }

    out.sort((a, b) => b.severity.compareTo(a.severity));
    return out;
  }

  @override
  Future<List<NamedValue>> tableCounts() async {
    const tables = [
      ('products', 'المنتجات'), ('product_batches', 'التشغيلات'),
      ('customers', 'العملاء'), ('suppliers', 'الموردون'),
      ('sale_invoices', 'فواتير البيع'), ('purchase_invoices', 'فواتير الشراء'),
      ('treasury_transactions', 'حركات الخزينة'),
      ('customer_transactions', 'حركات العملاء'),
      ('employees', 'الموظفون'), ('inventory_movements', 'حركات المخزون'),
    ];
    final out = <NamedValue>[];
    for (final (tbl, ar) in tables) {
      try {
        final n = await _sum('SELECT COUNT(*) FROM "$tbl" WHERE tenant_id=?', [tenantId]);
        out.add(NamedValue(ar, n));
      } catch (_) {
        out.add(NamedValue(ar, 0, hint: 'غير متاح'));
      }
    }
    return out;
  }
}

// ══════════════════════════ DEMO ══════════════════════════
class DemoOpsRepo implements OpsRepo {
  final DateTime today = dayOnly(DateTime.now());
  final List<CashTxn> _txns = [];
  final List<Purchase> _purchases = [];
  final Map<int, List<PurchaseLine>> _plines = {};
  final Map<int, List<CashTxn>> _ppays = {};
  final List<Employee> _emps = [];
  final Map<int, List<CashTxn>> _etxns = {};
  final List<AlertItem> _alerts = [];
  final List<NamedValue> _counts = [];
  double _run = 0;

  DemoOpsRepo() {
    final r = Random(77031);
    const sups = [
      'شركة الدواء المتحدة', 'موزع الجملة — القاهرة', 'شركة المستلزمات الطبية',
      'مخازن الشفاء الكبرى', 'شركة النيل فارما',
    ];
    const prods = [
      ['بانادول إكسترا 500مج', 'علبة', 42.0],
      ['أموكسيل 500مج كبسول', 'علبة', 55.0],
      ['شاش طبي معقم 10×10', 'عبوة', 18.5],
      ['سرنجة 5 سم', 'قطعة', 3.2],
      ['كحول طبي 70% 250مل', 'زجاجة', 22.0],
      ['بيتادين محلول 120مل', 'زجاجة', 38.0],
      ['جوانتي لاتكس مقاس M', 'علبة', 95.0],
      ['محلول ملح 0.9% 500مل', 'كيس', 16.0],
      ['أوجمنتين 1جم', 'علبة', 128.0],
      ['شرائط سكر 50 شريط', 'علبة', 145.0],
    ];
    const empNames = [
      ['محمود عبد الرحمن', 'مندوب مبيعات', 'المبيعات', 6500.0],
      ['سارة إبراهيم', 'محاسبة', 'الحسابات', 9000.0],
      ['أحمد فتحي', 'أمين مخزن', 'المخازن', 5500.0],
      ['منى صلاح', 'صيدلانية', 'الفرع الرئيسي', 11000.0],
      ['كريم عادل', 'مندوب مبيعات', 'المبيعات', 6000.0],
      ['هالة مصطفى', 'خدمة عملاء', 'الدعم', 5000.0],
      ['ياسر الحسيني', 'مدير فرع', 'الإدارة', 15000.0],
      ['نورهان سمير', 'مساعدة صيدلي', 'الفرع الرئيسي', 4800.0],
    ];

    void add(DateTime d, String type, String pt, String party, double amt, String desc) {
      _run += amt;
      _txns.add(CashTxn(
        id: _txns.length + 1, date: d, type: type, partyType: pt,
        partyName: party, amount: amt, balanceAfter: _run,
        description: desc, userName: 'النظام',
      ));
    }

    add(today.subtract(const Duration(days: 120)).add(const Duration(hours: 9)),
        'deposit', 'general', 'عام', 250000, 'رصيد افتتاحي للخزينة');

    // موظفون + رواتب
    for (var i = 0; i < empNames.length; i++) {
      final e = empNames[i];
      final id = i + 1;
      final salary = e[3] as double;
      final list = <CashTxn>[];
      var bal = 0.0;
      void eAdd(DateTime d, String type, double amt, String desc) {
        bal += amt;
        final t = CashTxn(
          id: 900000 + list.length + id * 100, date: d, type: type,
          partyType: 'employee', partyName: e[0] as String, amount: amt,
          balanceAfter: bal, partyBalanceAfter: bal, description: desc,
        );
        list.add(t);
        if (type == 'salary_paid' || type == 'salary_advance') {
          add(d, type, 'employee', e[0] as String, amt, desc);
        }
      }
      for (var m = 4; m >= 0; m--) {
        final due = DateTime(today.year, today.month - m, 1).add(const Duration(hours: 10));
        if (due.isAfter(today)) continue;
        eAdd(due, 'salary_earned', salary, 'استحقاق راتب ${due.month}/${due.year}');
        if (r.nextInt(4) == 0) {
          eAdd(due.add(Duration(days: 5 + r.nextInt(6), hours: 13)),
              'salary_advance', -(300 + r.nextInt(1200)).toDouble(), 'سلفة موظف');
        }
        if (m > 0 || r.nextInt(3) != 0) {
          eAdd(due.add(Duration(days: 27, hours: 15)), 'salary_paid',
              -(salary - (r.nextInt(3) == 0 ? 500 : 0)), 'صرف راتب ${due.month}/${due.year}');
        }
        if (r.nextInt(3) == 0) {
          eAdd(due.add(Duration(days: 12, hours: 12)), 'bonus',
              (250 + r.nextInt(900)).toDouble(), 'مكافأة أداء');
        }
      }
      list.sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
      _etxns[id] = list;
      _emps.add(Employee(
        id: id, code: 'EMP-${id.toString().padLeft(3, '0')}',
        name: e[0] as String, position: e[1] as String, department: e[2] as String,
        phone: '010${10000000 + r.nextInt(89999999)}',
        salary: salary,
        advances: list.where((t) => t.type == 'salary_advance')
            .fold(0.0, (a, b) => a - b.amount),
        earned: list.where((t) => t.type == 'salary_earned')
            .fold(0.0, (a, b) => a + b.amount),
        paidOut: list.where((t) => t.type == 'salary_paid')
            .fold(0.0, (a, b) => a - b.amount),
        balance: bal,
        extras: list.where((t) => t.type == 'bonus').fold(0.0, (a, b) => a + b.amount),
        hireDate: today.subtract(Duration(days: 200 + r.nextInt(1400))),
        lastPaid: list.where((t) => t.type == 'salary_paid').isNotEmpty
            ? list.firstWhere((t) => t.type == 'salary_paid').date : null,
        active: i != 5,
      ));
    }

    // مشتريات
    var seq = 1;
    for (var d = 115; d >= 0; d -= 2) {
      if (r.nextInt(3) == 0) continue;
      final day = today.subtract(Duration(days: d));
      final si = r.nextInt(sups.length);
      final lines = <PurchaseLine>[];
      var sub = 0.0, oq = 0.0, rq = 0.0;
      final n = 2 + r.nextInt(4);
      for (var j = 0; j < n; j++) {
        final p = prods[r.nextInt(prods.length)];
        final q = (10 + r.nextInt(90)).toDouble();
        final price = (p[2] as double) * (0.92 + r.nextDouble() * 0.16);
        final rec = r.nextInt(5) == 0 ? (q * (0.3 + r.nextDouble() * 0.5)).roundToDouble() : q;
        lines.add(PurchaseLine(
          name: p[0] as String, unit: p[1] as String,
          ordered: q, received: rec,
          price: double.parse(price.toStringAsFixed(2)),
          total: double.parse((q * price).toStringAsFixed(2)),
        ));
        sub += q * price; oq += q; rq += rec;
      }
      final total = double.parse(sub.toStringAsFixed(2));
      final roll = r.nextInt(100);
      final paid = roll < 45 ? total
          : (roll < 75 ? double.parse((total * 0.4).toStringAsFixed(2)) : 0.0);
      final id = seq++;
      final num = 'PUR-${day.year}${day.month.toString().padLeft(2, '0')}'
          '${day.day.toString().padLeft(2, '0')}-${id.toString().padLeft(3, '0')}';
      final fullyReceived = rq >= oq - 0.001;
      final st = fullyReceived ? (paid >= total - 0.01 ? 'completed' : 'completed')
          : (rq > 0 ? 'partially_received' : 'pending');
      _purchases.add(Purchase(
        id: id, number: num, poNumber: 'PO-${day.year}${day.month.toString().padLeft(2, '0')}-${id.toString().padLeft(3, '0')}',
        status: st, paymentType: paid >= total - 0.01 ? 'cash' : 'credit',
        date: day, due: day.add(const Duration(days: 30)),
        supplierId: si + 1, supplierName: sups[si],
        supplierPhone: '010${10000000 + r.nextInt(89999999)}',
        total: total, paid: paid, remaining: double.parse((total - paid).toStringAsFixed(2)),
        itemCount: lines.length, orderedQty: oq, receivedQty: rq,
        received: fullyReceived,
      ));
      _plines[id] = lines;
      final pays = <CashTxn>[];
      if (paid > 0) {
        final pd = DateTime(day.year, day.month, day.day, 16, r.nextInt(60));
        add(pd, 'purchase_payment', 'supplier', sups[si], -paid, 'دفعة على فاتورة $num');
        pays.add(CashTxn(
          id: 700000 + id, date: pd, type: 'purchase_payment',
          partyType: 'supplier', partyName: sups[si], amount: -paid,
          description: 'دفعة على فاتورة $num',
        ));
      }
      _ppays[id] = pays;
    }

    // تحصيلات ومصروفات
    for (var d = 118; d >= 0; d--) {
      final day = today.subtract(Duration(days: d));
      final n = 1 + r.nextInt(4);
      for (var k = 0; k < n; k++) {
        add(DateTime(day.year, day.month, day.day, 10 + r.nextInt(9), r.nextInt(60)),
            'sale_payment', 'customer',
            ['صيدلية النور', 'صيدلية الشفاء', 'مستشفى الحياة التخصصي', 'صيدلية الأمل',
             'مركز الرحمة الطبي', 'صيدلية المدينة'][r.nextInt(6)],
            (400 + r.nextInt(6500)).toDouble(), 'دفعة من عميل');
      }
      if (r.nextInt(3) == 0) {
        add(DateTime(day.year, day.month, day.day, 13, r.nextInt(60)),
            'expense', 'general', 'عام',
            -(120 + r.nextInt(1400)).toDouble(),
            ['بنزين وتوصيل', 'صيانة أجهزة', 'كهرباء ومياه', 'مستلزمات مكتبية',
             'ضيافة وشاي', 'صيانة كاميرات'][r.nextInt(6)]);
      }
      if (r.nextInt(11) == 0) {
        add(DateTime(day.year, day.month, day.day, 12, 30), 'customer_return',
            'customer', 'صيدلية النور', -(200 + r.nextInt(900)).toDouble(), 'استرداد نقدي لمرتجع');
      }
    }
    _txns.sort((a, b) => (a.date ?? DateTime(0)).compareTo(b.date ?? DateTime(0)));
    var run = 0.0;
    for (var i = 0; i < _txns.length; i++) {
      run += _txns[i].amount;
      final o = _txns[i];
      _txns[i] = CashTxn(
        id: o.id, date: o.date, partyType: o.partyType, type: o.type,
        partyName: o.partyName, description: o.description, amount: o.amount,
        balanceAfter: run, userName: o.userName,
      );
    }

    // تنبيهات
    for (var i = 0; i < prods.length; i++) {
      final p = prods[i];
      if (i % 3 == 0) {
        final d = -12 + i * 9;
        _alerts.add(AlertItem(
          kind: AlertKind.expiry, title: p[0] as String,
          subtitle: 'BATCH-2026${(i + 1).toString().padLeft(3, '0')}-1 · '
              '${20 + i * 7} وحدة · ${dateNum(today.add(Duration(days: d)))}',
          refType: 'product', refId: i + 1,
          value: (20 + i * 7) * (p[2] as double), days: d,
          severity: d < 0 ? 2 : (d <= 30 ? 2 : 1),
        ));
      }
      if (i % 4 == 1) {
        _alerts.add(AlertItem(
          kind: AlertKind.stock, title: p[0] as String,
          subtitle: 'PRD-${(i + 1).toString().padLeft(3, '0')} · المتاح ${i % 2 == 0 ? 0 : 4} · الحد 15',
          refType: 'product', refId: i + 1, value: (i % 2 == 0 ? 0 : 4).toDouble(),
          severity: i % 2 == 0 ? 2 : 1,
        ));
      }
    }
    for (var i = 0; i < 8; i++) {
      _alerts.add(AlertItem(
        kind: AlertKind.overdue,
        title: ['صيدلية النور', 'صيدلية الشفاء', 'مستشفى الحياة التخصصي',
                'صيدلية الأمل', 'مركز الرحمة الطبي'][i % 5],
        subtitle: 'INV-2026${(1000 + i)} · متأخر ${8 + i * 11} يوم',
        refType: 'invoice', refId: i + 1,
        value: (1200 + i * 850).toDouble(), days: 8 + i * 11,
        severity: (8 + i * 11) > 60 ? 2 : 1,
      ));
    }
    _alerts.add(AlertItem(
      kind: AlertKind.credit, title: 'صيدلية الواحة',
      subtitle: 'CUS-007 · تجاوز 8,400.00 ج.م',
      refType: 'customer', refId: 7, value: 28400, severity: 2,
    ));
    _alerts.sort((a, b) => b.severity.compareTo(a.severity));

    _counts.addAll([
      NamedValue('المنتجات', 24), NamedValue('التشغيلات', 38),
      NamedValue('العملاء', 14), NamedValue('الموردون', 5),
      NamedValue('فواتير البيع', 268), NamedValue('فواتير الشراء', _purchases.length.toDouble()),
      NamedValue('حركات الخزينة', _txns.length.toDouble()),
      NamedValue('حركات العملاء', 612),
      NamedValue('الموظفون', _emps.length.toDouble()),
      NamedValue('حركات المخزون', 940),
    ]);
  }

  @override
  String get label => 'وضع تجريبي';

  List<CashTxn> _between(DateTime a, DateTime b) => _txns
      .where((t) => t.date != null &&
          !dayOnly(t.date!).isBefore(a) && dayOnly(t.date!).isBefore(b))
      .toList();

  double _before(DateTime a) => _txns
      .where((t) => t.date != null && dayOnly(t.date!).isBefore(a))
      .fold(0.0, (s, t) => s + t.amount);

  @override
  Future<DayBook> dayBook(DateTime day,
      {String partyType = 'all', String type = 'all'}) async {
    await Future.delayed(const Duration(milliseconds: 180));
    final d = dayOnly(day);
    var list = _between(d, d.add(const Duration(days: 1)));
    if (partyType != 'all') list = list.where((t) => t.partyType == partyType).toList();
    if (type == 'in') list = list.where((t) => t.amount > 0).toList();
    if (type == 'out') list = list.where((t) => t.amount < 0).toList();
    if (type != 'all' && type != 'in' && type != 'out') {
      list = list.where((t) => t.type == type).toList();
    }
    final opening = _before(d);
    final inc = list.where((t) => t.amount > 0).fold(0.0, (a, b) => a + b.amount);
    final outg = list.where((t) => t.amount < 0).fold(0.0, (a, b) => a - b.amount);
    final pu = _purchases.where((p) => p.date == d).toList();
    final bt = <String, double>{}; final bn = <String, int>{};
    for (final t in list) {
      bt[t.label] = (bt[t.label] ?? 0) + t.amount.abs();
      bn[t.label] = (bn[t.label] ?? 0) + 1;
    }
    final bl = bt.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final bp = <String, double>{};
    for (final t in list) { bp[t.partyType] = (bp[t.partyType] ?? 0) + t.amount; }
    return DayBook(
      day: d, opening: opening, incoming: inc, outgoing: outg,
      closing: opening + inc - outg,
      salesTotal: list.where((t) => t.type == 'sale_payment').fold(0.0, (a, b) => a + b.amount) * 1.35,
      salesCount: (list.where((t) => t.type == 'sale_payment').length * 1.2).round(),
      purchasesTotal: pu.fold(0.0, (a, b) => a + b.total),
      purchasesCount: pu.length,
      collectionsTotal: list.where((t) => t.type == 'sale_payment').fold(0.0, (a, b) => a + b.amount),
      expensesTotal: list.where((t) => t.type == 'expense').fold(0.0, (a, b) => a - b.amount),
      returnsTotal: list.where((t) => t.type == 'customer_return').fold(0.0, (a, b) => a - b.amount),
      txns: list,
      byParty: bp,
      byType: bl.map((e) => NamedValue(e.key, e.value,
          extra: (bn[e.key] ?? 0).toDouble(), hint: 'حركة')).toList(),
    );
  }

  @override
  Future<MonthBook> monthBook(int year, int month) async {
    await Future.delayed(const Duration(milliseconds: 220));
    final start = DateTime(year, month, 1);
    final end = month == 12 ? DateTime(year + 1, 1, 1) : DateTime(year, month + 1, 1);
    final prevStart = month == 1 ? DateTime(year - 1, 12, 1) : DateTime(year, month - 1, 1);
    final list = _between(start, end);
    final prev = _between(prevStart, start);
    final days = <DayPoint>[];
    final n = end.difference(start).inDays;
    for (var i = 0; i < n; i++) {
      final d = start.add(Duration(days: i));
      final dl = list.where((t) => dayOnly(t.date!) == d).toList();
      days.add(DayPoint(d,
        incoming: dl.where((t) => t.amount > 0).fold(0.0, (a, b) => a + b.amount),
        outgoing: dl.where((t) => t.amount < 0).fold(0.0, (a, b) => a - b.amount),
        collections: dl.where((t) => t.type == 'sale_payment').fold(0.0, (a, b) => a + b.amount),
        sales: dl.where((t) => t.type == 'sale_payment').fold(0.0, (a, b) => a + b.amount) * 1.35,
        count: dl.length));
    }
    final bt = <String, double>{}; final bn = <String, int>{};
    for (final t in list) {
      bt[t.label] = (bt[t.label] ?? 0) + t.amount.abs();
      bn[t.label] = (bn[t.label] ?? 0) + 1;
    }
    final bl = bt.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final bp = <String, double>{};
    for (final t in list) { bp[t.partyType] = (bp[t.partyType] ?? 0) + t.amount; }
    final opening = _before(start);
    final inc = list.where((t) => t.amount > 0).fold(0.0, (a, b) => a + b.amount);
    final outg = list.where((t) => t.amount < 0).fold(0.0, (a, b) => a - b.amount);
    final pu = _purchases.where((p) =>
        p.date != null && !p.date!.isBefore(start) && p.date!.isBefore(end)).toList();
    return MonthBook(
      year: year, month: month, opening: opening,
      incoming: inc, outgoing: outg, closing: opening + inc - outg,
      prevIncoming: prev.where((t) => t.amount > 0).fold(0.0, (a, b) => a + b.amount),
      prevOutgoing: prev.where((t) => t.amount < 0).fold(0.0, (a, b) => a - b.amount),
      salesTotal: days.fold(0.0, (a, b) => a + b.sales),
      salesCount: days.fold(0, (a, b) => a + b.count),
      purchasesTotal: pu.fold(0.0, (a, b) => a + b.total),
      expensesTotal: list.where((t) => t.type == 'expense').fold(0.0, (a, b) => a - b.amount),
      collectionsTotal: days.fold(0.0, (a, b) => a + b.collections),
      txnCount: list.length, days: days,
      byType: bl.map((e) => NamedValue(e.key, e.value,
          extra: (bn[e.key] ?? 0).toDouble(), hint: 'حركة')).toList(),
      byParty: bp,
      txns: list.reversed.toList(),
    );
  }

  @override
  Future<Page<Purchase>> purchases(PurchaseQuery q) async {
    await Future.delayed(const Duration(milliseconds: 170));
    var l = [..._purchases];
    if (q.search.trim().isNotEmpty) {
      final s = q.search.trim().toLowerCase();
      l = l.where((p) =>
          p.number.toLowerCase().contains(s) ||
          p.poNumber.toLowerCase().contains(s) ||
          p.supplierName.toLowerCase().contains(s)).toList();
    }
    switch (q.status) {
      case 'pending': l = l.where((p) => p.status == 'pending').toList(); break;
      case 'partial': l = l.where((p) => p.status == 'partially_received').toList(); break;
      case 'completed': l = l.where((p) => p.received).toList(); break;
      case 'unpaid': l = l.where((p) => !p.isPaid).toList(); break;
      case 'paid': l = l.where((p) => p.isPaid).toList(); break;
    }
    if (q.supplierId != null) l = l.where((p) => p.supplierId == q.supplierId).toList();
    int cmp(Purchase a, Purchase b) {
      switch (q.sort) {
        case 'total': return a.total.compareTo(b.total);
        case 'remaining': return a.remaining.compareTo(b.remaining);
        case 'supplier': return a.supplierName.compareTo(b.supplierName);
        case 'number': return a.number.compareTo(b.number);
        default: return a.date!.compareTo(b.date!);
      }
    }
    l.sort((a, b) => q.desc ? cmp(b, a) : cmp(a, b));
    final st = (q.page - 1) * q.perPage;
    return Page(
      st >= l.length ? [] : l.sublist(st, (st + q.perPage).clamp(0, l.length)),
      l.length, q.page, q.perPage,
      sums: {
        'total': l.fold(0.0, (a, b) => a + b.total),
        'paid': l.fold(0.0, (a, b) => a + b.paid),
        'remaining': l.fold(0.0, (a, b) => a + b.remaining),
      });
  }

  @override
  Future<PurchaseDetail> purchase(int id) async {
    await Future.delayed(const Duration(milliseconds: 140));
    final p = _purchases.firstWhere((e) => e.id == id);
    final lines = _plines[id] ?? const [];
    return PurchaseDetail(
      purchase: p, lines: lines, payments: _ppays[id] ?? const [],
      subtotal: lines.fold(0.0, (a, b) => a + b.total),
      discount: 0, tax: 0, taxRate: 0, notes: '',
    );
  }

  @override
  Future<List<Employee>> employees({String search = '', String filter = 'all'}) async {
    await Future.delayed(const Duration(milliseconds: 150));
    var l = [..._emps];
    if (search.trim().isNotEmpty) {
      final s = search.trim().toLowerCase();
      l = l.where((e) =>
          e.name.toLowerCase().contains(s) || e.code.toLowerCase().contains(s) ||
          e.position.toLowerCase().contains(s) || e.phone.contains(s)).toList();
    }
    switch (filter) {
      case 'active': l = l.where((e) => e.active).toList(); break;
      case 'inactive': l = l.where((e) => !e.active).toList(); break;
      case 'due': l = l.where((e) => e.balance > 0.009).toList(); break;
      case 'debt': l = l.where((e) => e.balance < -0.009).toList(); break;
    }
    return l;
  }

  @override
  Future<EmployeeDetail> employee(int id) async {
    await Future.delayed(const Duration(milliseconds: 130));
    return EmployeeDetail(
      employee: _emps.firstWhere((e) => e.id == id),
      txns: _etxns[id] ?? const [],
    );
  }

  @override
  Future<List<AlertItem>> alerts() async {
    await Future.delayed(const Duration(milliseconds: 160));
    return _alerts;
  }

  @override
  Future<List<NamedValue>> tableCounts() async => _counts;
}