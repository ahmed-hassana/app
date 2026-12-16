import 'dart:math';
import 'api.dart';
import 'fmt.dart';
import 'models.dart';

const kCashTypes = [
  'sale_payment', 'purchase_payment', 'expense', 'salary_paid',
  'salary_advance', 'deposit', 'withdraw', 'customer_return', 'supplier_return',
];

String ph(int n) => List.filled(n, '?').join(',');
String inList(String col, List<Object?> vals) => '$col IN (${ph(vals.length)})';

abstract class TalvoRepo {
  String get sourceLabel;
  bool get readOnly => true;
  Future<Overview> overview();
  Future<Page<Invoice>> invoices(InvoiceQuery q);
  Future<InvoiceDetail> invoice(int id);
  Future<List<Party>> parties(PartyKind kind,
      {String search, String sort, bool desc, String filter});
  Future<PartyDetail> party(PartyKind kind, int id);
  Future<Page<Product>> products(ProductQuery q);
  Future<List<Batch>> batches({String mode, int limit});
  Future<ReportData> report(ReportQuery q);
  Future<List<Txn>> transactions({String type, int limit});
  Future<List<ProfitTier>> tiers();
  Future<List<NamedValue>> searchAll(String term);
}

// ══════════════════════════════════════════════════════════
//  المصدر الحقيقي — نفس استعلامات الكنترولرات في سطح المكتب
// ══════════════════════════════════════════════════════════
class LiveRepo implements TalvoRepo {
  final ApiClient api;
  final int tenantId;
  LiveRepo(this.api, this.tenantId);

  @override
  String get sourceLabel => 'الماستر · مباشر';
  @override
  bool get readOnly => true;

  String get _cash => inList('transaction_type', kCashTypes);
  static const _live = "(status IS NULL OR status NOT IN ('cancelled','merged'))";

  Future<double> _scalar(String sql, List<Object?> p) async {
    final r = await api.query(sql, p);
    if (r.isEmpty) return 0;
    return asNum(r.first.values.first).toDouble();
  }

  @override
  Future<Overview> overview() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(today.year, today.month, 1);
    final t = tenantId;

    final treasury = await _scalar(
      'SELECT COALESCE(SUM(amount),0) FROM treasury_transactions '
      'WHERE tenant_id=? AND is_deleted=0 AND $_cash',
      [t, ...kCashTypes]);

    final todayRow = (await api.query(
      'SELECT COUNT(*) c, COALESCE(SUM(total),0) t, COALESCE(SUM(paid),0) p, '
      'COALESCE(SUM(total_profit),0) pr FROM sale_invoices '
      'WHERE tenant_id=? AND is_deleted=0 AND $_live AND date(invoice_date)=date(?)',
      [t, iso(today)])).first;

    final monthRow = (await api.query(
      'SELECT COUNT(*) c, COALESCE(SUM(total),0) t, COALESCE(SUM(total_profit),0) pr '
      'FROM sale_invoices WHERE tenant_id=? AND is_deleted=0 AND $_live '
      'AND date(invoice_date)>=date(?)', [t, iso(monthStart)])).first;

    final purchases = await _scalar(
      'SELECT COALESCE(SUM(total),0) FROM purchase_invoices '
      'WHERE tenant_id=? AND is_deleted=0 AND (status IS NULL OR status!=\'cancelled\') '
      'AND date(invoice_date)>=date(?)', [t, iso(monthStart)]);

    final recv = await _scalar(
      'SELECT COALESCE(SUM(balance),0) FROM customers '
      'WHERE tenant_id=? AND is_deleted=0 AND balance>0', [t]);
    final pay = await _scalar(
      'SELECT COALESCE(SUM(balance),0) FROM suppliers '
      'WHERE tenant_id=? AND is_deleted=0 AND balance>0', [t]);

    final dueRows = await api.query(
      'SELECT COALESCE(SUM(CASE WHEN date(due_date)<date(?) THEN remaining ELSE 0 END),0) od,'
      ' COALESCE(SUM(CASE WHEN date(due_date)=date(?) THEN remaining ELSE 0 END),0) td,'
      ' COALESCE(SUM(CASE WHEN date(due_date)>date(?) AND date(due_date)<=date(?) '
      '   THEN remaining ELSE 0 END),0) wk,'
      ' SUM(CASE WHEN date(due_date)<date(?) THEN 1 ELSE 0 END) odc,'
      ' SUM(CASE WHEN date(due_date)=date(?) THEN 1 ELSE 0 END) tdc '
      'FROM sale_invoices WHERE tenant_id=? AND is_deleted=0 AND $_live '
      'AND remaining>0 AND due_date IS NOT NULL',
      [iso(today), iso(today), iso(today), iso(today.add(const Duration(days: 7))),
       iso(today), iso(today), t]);
    final dr = dueRows.isEmpty ? <String, dynamic>{} : dueRows.first;

    final stockRow = (await api.query(
      'SELECT COUNT(*) n,'
      ' SUM(CASE WHEN quantity<=0 THEN 1 ELSE 0 END) o,'
      ' SUM(CASE WHEN quantity>0 AND min_quantity>0 AND quantity<=min_quantity '
      '   THEN 1 ELSE 0 END) l,'
      ' COALESCE(SUM(quantity * CASE WHEN avg_cost>0 THEN avg_cost ELSE purchase_price END),0) v '
      'FROM products WHERE tenant_id=? AND is_deleted=0 AND is_active=1', [t])).first;

    final expRow = (await api.query(
      'SELECT SUM(CASE WHEN date(expiry_date)<date(?) THEN 1 ELSE 0 END) e,'
      ' SUM(CASE WHEN date(expiry_date)>=date(?) AND date(expiry_date)<=date(?) '
      '   THEN 1 ELSE 0 END) s '
      'FROM product_batches WHERE tenant_id=? AND is_deleted=0 AND is_active=1 AND quantity>0',
      [iso(today), iso(today), iso(today.add(const Duration(days: 30))), t])).first;

    final counts = await api.query(
      'SELECT (SELECT COUNT(*) FROM customers WHERE tenant_id=? AND is_deleted=0 AND is_active=1) cu,'
      ' (SELECT COUNT(*) FROM suppliers WHERE tenant_id=? AND is_deleted=0 AND is_active=1) su',
      [t, t]);

    final since = today.subtract(const Duration(days: 29));
    final salesSeries = await api.query(
      'SELECT date(invoice_date) d, COUNT(*) c, COALESCE(SUM(total),0) t,'
      ' COALESCE(SUM(total_profit),0) p FROM sale_invoices '
      'WHERE tenant_id=? AND is_deleted=0 AND $_live AND date(invoice_date)>=date(?) '
      'GROUP BY date(invoice_date) ORDER BY d', [t, iso(since)]);

    final cashSeries = await api.query(
      'SELECT date(transaction_date) d,'
      ' COALESCE(SUM(CASE WHEN amount>0 THEN amount ELSE 0 END),0) i,'
      ' COALESCE(SUM(CASE WHEN amount<0 THEN -amount ELSE 0 END),0) o '
      'FROM treasury_transactions WHERE tenant_id=? AND is_deleted=0 AND $_cash '
      'AND date(transaction_date)>=date(?) GROUP BY date(transaction_date) ORDER BY d',
      [t, ...kCashTypes, iso(since)]);

    final sm = {for (final r in salesSeries) r['d'].toString().substring(0, 10): r};
    final cm = {for (final r in cashSeries) r['d'].toString().substring(0, 10): r};
    final trend = <DayPoint>[];
    for (var i = 0; i < 30; i++) {
      final d = since.add(Duration(days: i));
      final k = iso(d);
      final s = sm[k];
      final c = cm[k];
      trend.add(DayPoint(d,
        sales: asNum(s?['t']).toDouble(),
        profit: asNum(s?['p']).toDouble(),
        count: asInt(s?['c']),
        incoming: asNum(c?['i']).toDouble(),
        outgoing: asNum(c?['o']).toDouble(),
        collections: asNum(c?['i']).toDouble(),
      ));
    }

    final topP = await api.query(
      'SELECT p.name label, COALESCE(SUM(i.total),0) v, COALESCE(SUM(i.quantity),0) q '
      'FROM sale_invoice_items i JOIN sale_invoices s ON s.id=i.invoice_id '
      'JOIN products p ON p.id=i.product_id '
      'WHERE s.tenant_id=? AND s.is_deleted=0 AND $_live AND date(s.invoice_date)>=date(?) '
      'GROUP BY p.id ORDER BY v DESC LIMIT 6', [t, iso(monthStart)]);

    final topC = await api.query(
      'SELECT c.name label, COALESCE(SUM(s.total),0) v, COUNT(*) n '
      'FROM sale_invoices s JOIN customers c ON c.id=s.customer_id '
      'WHERE s.tenant_id=? AND s.is_deleted=0 AND $_live AND date(s.invoice_date)>=date(?) '
      'GROUP BY c.id ORDER BY v DESC LIMIT 6', [t, iso(monthStart)]);

    final urgent = await api.query(
      'SELECT s.*, c.name customer_name, c.phone customer_phone,'
      ' (SELECT COUNT(*) FROM sale_invoice_items i WHERE i.invoice_id=s.id) item_count '
      'FROM sale_invoices s LEFT JOIN customers c ON c.id=s.customer_id '
      'WHERE s.tenant_id=? AND s.is_deleted=0 AND $_live AND s.remaining>0 '
      'AND s.due_date IS NOT NULL AND date(s.due_date)<=date(?) '
      'ORDER BY date(s.due_date) ASC LIMIT 6',
      [t, iso(today.add(const Duration(days: 1)))]);

    final recent = await api.query(
      'SELECT tt.*, CASE tt.party_type '
      " WHEN 'customer' THEN (SELECT name FROM customers WHERE id=tt.party_id) "
      " WHEN 'supplier' THEN (SELECT name FROM suppliers WHERE id=tt.party_id) "
      " WHEN 'employee' THEN (SELECT full_name FROM employees WHERE id=tt.party_id) "
      " ELSE 'عام' END party_name "
      'FROM treasury_transactions tt WHERE tt.tenant_id=? AND tt.is_deleted=0 AND '
      '${inList('tt.transaction_type', kCashTypes)} '
      'ORDER BY tt.transaction_date DESC LIMIT 8',
      [t, ...kCashTypes]);

    return Overview(
      treasury: treasury,
      todaySales: asNum(todayRow['t']).toDouble(),
      todayPaid: asNum(todayRow['p']).toDouble(),
      todayCount: asInt(todayRow['c']),
      todayProfit: asNum(todayRow['pr']).toDouble(),
      monthSales: asNum(monthRow['t']).toDouble(),
      monthCount: asInt(monthRow['c']),
      monthProfit: asNum(monthRow['pr']).toDouble(),
      monthPurchases: purchases,
      receivables: recv,
      payables: pay,
      overdueAmount: asNum(dr['od']).toDouble(),
      dueTodayAmount: asNum(dr['td']).toDouble(),
      dueWeekAmount: asNum(dr['wk']).toDouble(),
      overdueCount: asInt(dr['odc']),
      dueTodayCount: asInt(dr['tdc']),
      products: asInt(stockRow['n']),
      outOfStock: asInt(stockRow['o']),
      lowStock: asInt(stockRow['l']),
      stockValue: asNum(stockRow['v']).toDouble(),
      expired: asInt(expRow['e']),
      expiringSoon: asInt(expRow['s']),
      customers: asInt(counts.first['cu']),
      suppliers: asInt(counts.first['su']),
      trend: trend,
      topProducts: topP
          .map((e) => NamedValue(e['label'].toString(), asNum(e['v']).toDouble(),
              extra: asNum(e['q']).toDouble(), hint: 'وحدة'))
          .toList(),
      topCustomers: topC
          .map((e) => NamedValue(e['label'].toString(), asNum(e['v']).toDouble(),
              extra: asNum(e['n']).toDouble(), hint: 'فاتورة'))
          .toList(),
      urgent: urgent.map(Invoice.fromMap).toList(),
      recent: recent.map(Txn.fromMap).toList(),
    );
  }

  (List<String>, List<Object?>) _invoiceWhere(InvoiceQuery q) {
    final w = <String>['s.tenant_id=?', 's.is_deleted=0', _live];
    final p = <Object?>[tenantId];
    final today = dayOnly(DateTime.now());

    if (q.search.trim().isNotEmpty) {
      final s = '%${q.search.trim()}%';
      w.add('(s.invoice_number LIKE ? OR c.name LIKE ? OR c.phone LIKE ?)');
      p.addAll([s, s, s]);
    }
    switch (q.status) {
      case 'unpaid': w.add('s.remaining>0'); break;
      case 'paid': w.add('s.remaining<=0.009'); break;
      case 'partial': w.add('s.paid>0.009 AND s.remaining>0.009'); break;
      case 'pending': w.add("s.status='pending'"); break;
    }
    switch (q.due) {
      case 'overdue':
        w.add('s.due_date IS NOT NULL AND date(s.due_date)<date(?) AND s.remaining>0');
        p.add(iso(today)); break;
      case 'today':
        w.add('date(s.due_date)=date(?)'); p.add(iso(today)); break;
      case 'tomorrow':
        w.add('date(s.due_date)=date(?)');
        p.add(iso(today.add(const Duration(days: 1)))); break;
      case 'week':
        w.add('date(s.due_date) BETWEEN date(?) AND date(?)');
        p.addAll([iso(today), iso(today.add(const Duration(days: 7)))]); break;
      case 'month':
        w.add('date(s.due_date) BETWEEN date(?) AND date(?)');
        p.addAll([iso(today), iso(today.add(const Duration(days: 30)))]); break;
      case 'nodate': w.add('s.due_date IS NULL'); break;
    }
    if (q.customerId != null) { w.add('s.customer_id=?'); p.add(q.customerId); }
    if (q.from != null) { w.add('date(s.invoice_date)>=date(?)'); p.add(iso(q.from!)); }
    if (q.to != null) { w.add('date(s.invoice_date)<=date(?)'); p.add(iso(q.to!)); }
    return (w, p);
  }

  static const _sortCols = {
    'date': 's.invoice_date', 'total': 's.total', 'remaining': 's.remaining',
    'due': 's.due_date', 'number': 's.invoice_number', 'customer': 'c.name',
    'profit': 's.total_profit',
  };

  @override
  Future<Page<Invoice>> invoices(InvoiceQuery q) async {
    final (w, p) = _invoiceWhere(q);
    final where = w.join(' AND ');
    const join = 'FROM sale_invoices s LEFT JOIN customers c ON c.id=s.customer_id';

    final agg = (await api.query(
      'SELECT COUNT(*) n, COALESCE(SUM(s.total),0) t, COALESCE(SUM(s.paid),0) pd,'
      ' COALESCE(SUM(s.remaining),0) rm, COALESCE(SUM(s.total_profit),0) pr '
      '$join WHERE $where', p)).first;

    final col = _sortCols[q.sort] ?? 's.invoice_date';
    final rows = await api.query(
      'SELECT s.*, c.name customer_name, c.phone customer_phone,'
      ' (SELECT COUNT(*) FROM sale_invoice_items i WHERE i.invoice_id=s.id) item_count '
      '$join WHERE $where ORDER BY $col ${q.desc ? 'DESC' : 'ASC'}, s.id DESC '
      'LIMIT ? OFFSET ?',
      [...p, q.perPage, (q.page - 1) * q.perPage]);

    var items = rows.map(Invoice.fromMap).toList();
    items = await _attachPayments(items);

    return Page(items, asInt(agg['n']), q.page, q.perPage, sums: {
      'total': asNum(agg['t']).toDouble(),
      'paid': asNum(agg['pd']).toDouble(),
      'remaining': asNum(agg['rm']).toDouble(),
      'profit': asNum(agg['pr']).toDouble(),
    });
  }

  Future<List<Invoice>> _attachPayments(List<Invoice> items) async {
    final ids = items.map((e) => e.id).toList();
    if (ids.isEmpty) return items;
    final rows = await api.query(
      'SELECT reference_id rid, MAX(transaction_date) mx FROM customer_transactions '
      'WHERE tenant_id=? AND reference_type=\'sale_invoice\' AND transaction_type=\'payment\' '
      'AND ${inList('reference_id', ids)} GROUP BY reference_id',
      [tenantId, ...ids]);
    final m = {for (final r in rows) asInt(r['rid']): asDate(r['mx'])};
    return items.map((e) => e.withLastPayment(m[e.id])).toList();
  }

  @override
  Future<InvoiceDetail> invoice(int id) async {
    final rows = await api.query(
      'SELECT s.*, c.name customer_name, c.phone customer_phone,'
      ' (SELECT COUNT(*) FROM sale_invoice_items i WHERE i.invoice_id=s.id) item_count '
      'FROM sale_invoices s LEFT JOIN customers c ON c.id=s.customer_id '
      'WHERE s.id=? AND s.tenant_id=?', [id, tenantId]);
    if (rows.isEmpty) throw ApiException('الفاتورة غير موجودة');
    final inv = Invoice.fromMap(rows.first);

    final lines = await api.query(
      'SELECT i.*, p.name product_name, p.unit FROM sale_invoice_items i '
      'LEFT JOIN products p ON p.id=i.product_id '
      'WHERE i.invoice_id=? AND i.tenant_id=? ORDER BY i.id', [id, tenantId]);

    final pays = await api.query(
      "SELECT id, transaction_date, transaction_type, amount, description, 'customer' src "
      'FROM customer_transactions WHERE tenant_id=? AND reference_type=\'sale_invoice\' '
      'AND reference_id=? ORDER BY transaction_date DESC LIMIT 40', [tenantId, id]);

    final m = rows.first;
    return InvoiceDetail(
      invoice: inv,
      lines: lines.map(InvoiceLine.fromMap).toList(),
      payments: pays.map(Txn.fromMap).toList(),
      subtotal: asNum(m['subtotal']).toDouble(),
      discount: asNum(m['discount']).toDouble(),
      tax: asNum(m['tax']).toDouble(),
      taxRate: asNum(m['tax_rate']).toDouble(),
      cost: asNum(m['total_cost']).toDouble(),
      notes: (m['notes'] ?? '').toString(),
    );
  }

  @override
  Future<List<Party>> parties(PartyKind kind,
      {String search = '', String sort = 'balance', bool desc = true,
       String filter = 'all'}) async {
    final isC = kind == PartyKind.customer;
    final tbl = isC ? 'customers' : 'suppliers';
    final codeCol = isC ? 'customer_id' : 'supplier_id';
    final invTbl = isC ? 'sale_invoices' : 'purchase_invoices';
    final fk = isC ? 'customer_id' : 'supplier_id';

    final w = <String>['p.tenant_id=?', 'p.is_deleted=0'];
    final p = <Object?>[tenantId];
    if (search.trim().isNotEmpty) {
      final s = '%${search.trim()}%';
      w.add('(p.name LIKE ? OR p.$codeCol LIKE ? OR p.phone LIKE ?)');
      p.addAll([s, s, s]);
    }
    switch (filter) {
      case 'debit': w.add('p.balance>0.009'); break;
      case 'credit': w.add('p.balance<-0.009'); break;
      case 'zero': w.add('ABS(p.balance)<=0.009'); break;
      case 'inactive': w.add('p.is_active=0'); break;
      case 'active': w.add('p.is_active=1'); break;
    }
    final cols = {
      'balance': 'p.balance', 'name': 'p.name',
      'purchases': 'p.total_purchases', 'invoices': 'invoice_count',
      'overdue': 'overdue_amount',
    };
    final order = cols[sort] ?? 'p.balance';
    final today = iso(dayOnly(DateTime.now()));

    final rows = await api.query(
      'SELECT p.id, p.$codeCol code, p.name, p.phone, p.balance, p.is_active,'
      ' p.total_purchases, p.tier, p.dealing_type,'
      ' ${isC ? 'p.credit_limit' : '0'} credit_limit,'
      ' (SELECT MAX(invoice_date) FROM $invTbl WHERE $fk=p.id AND tenant_id=p.tenant_id) last_date,'
      ' (SELECT COUNT(*) FROM $invTbl WHERE $fk=p.id AND tenant_id=p.tenant_id '
      "   AND is_deleted=0 AND (status IS NULL OR status NOT IN ('cancelled','merged'))) invoice_count,"
      ' (SELECT COUNT(*) FROM $invTbl WHERE $fk=p.id AND tenant_id=p.tenant_id '
      "   AND is_deleted=0 AND remaining>0 AND (status IS NULL OR status NOT IN ('cancelled','merged'))) unpaid_count,"
      ' (SELECT COUNT(*) FROM $invTbl WHERE $fk=p.id AND tenant_id=p.tenant_id '
      "   AND is_deleted=0 AND remaining>0 AND due_date IS NOT NULL AND date(due_date)<date(?) "
      "   AND (status IS NULL OR status NOT IN ('cancelled','merged'))) overdue_count,"
      ' (SELECT COALESCE(SUM(remaining),0) FROM $invTbl WHERE $fk=p.id AND tenant_id=p.tenant_id '
      "   AND is_deleted=0 AND remaining>0 AND due_date IS NOT NULL AND date(due_date)<date(?) "
      "   AND (status IS NULL OR status NOT IN ('cancelled','merged'))) overdue_amount "
      'FROM $tbl p WHERE ${w.join(' AND ')} '
      'ORDER BY $order ${desc ? 'DESC' : 'ASC'} LIMIT 300',
      [today, today, ...p]);

    return rows.map((e) => Party.fromMap(e, kind)).toList();
  }

  @override
  Future<PartyDetail> party(PartyKind kind, int id) async {
    final list = await parties(kind, filter: 'all');
    final base = list.where((e) => e.id == id).toList();
    final isC = kind == PartyKind.customer;
    final tbl = isC ? 'customers' : 'suppliers';
    final codeCol = isC ? 'customer_id' : 'supplier_id';
    Party party;
    if (base.isNotEmpty) {
      party = base.first;
    } else {
      final r = await api.query(
        'SELECT id, $codeCol code, name, phone, balance, is_active, total_purchases,'
        ' tier, dealing_type, ${isC ? 'credit_limit' : '0'} credit_limit '
        'FROM $tbl WHERE id=? AND tenant_id=?', [id, tenantId]);
      if (r.isEmpty) throw ApiException('غير موجود');
      party = Party.fromMap(r.first, kind);
    }

    final q = InvoiceQuery()
      ..perPage = 60
      ..customerId = isC ? id : null;
    Page<Invoice> page;
    if (isC) {
      page = await invoices(q);
    } else {
      final rows = await api.query(
        'SELECT s.*, sup.name customer_name, sup.phone customer_phone,'
        ' (SELECT COUNT(*) FROM purchase_invoice_items i WHERE i.invoice_id=s.id) item_count '
        'FROM purchase_invoices s LEFT JOIN suppliers sup ON sup.id=s.supplier_id '
        'WHERE s.tenant_id=? AND s.is_deleted=0 AND s.supplier_id=? '
        'ORDER BY s.invoice_date DESC LIMIT 60', [tenantId, id]);
      final items = rows.map(Invoice.fromMap).toList();
      page = Page(items, items.length, 1, 60);
    }

    final txns = isC
        ? await api.query(
            "SELECT id, transaction_date, transaction_type, amount, description,'customer' src "
            'FROM customer_transactions WHERE tenant_id=? AND customer_id=? '
            'ORDER BY transaction_date DESC LIMIT 40', [tenantId, id])
        : await api.query(
            "SELECT id, transaction_date, transaction_type, amount, description,'treasury' src "
            "FROM treasury_transactions WHERE tenant_id=? AND party_type='supplier' "
            'AND party_id=? AND is_deleted=0 ORDER BY transaction_date DESC LIMIT 40',
            [tenantId, id]);

    return PartyDetail(
      party: party,
      invoices: page.items,
      transactions: txns.map(Txn.fromMap).toList(),
      paidTotal: page.items.fold(0.0, (a, b) => a + b.paid),
      remainingTotal: page.items.fold(0.0, (a, b) => a + b.remaining),
    );
  }

  @override
  Future<Page<Product>> products(ProductQuery q) async {
    final w = <String>['p.tenant_id=?', 'p.is_deleted=0'];
    final p = <Object?>[tenantId];
    if (q.search.trim().isNotEmpty) {
      final s = '%${q.search.trim()}%';
      w.add('(p.name LIKE ? OR p.product_id LIKE ? OR p.barcode LIKE ? OR p.location LIKE ?)');
      p.addAll([s, s, s, s]);
    }
    switch (q.stock) {
      case 'low': w.add('p.quantity>0 AND p.min_quantity>0 AND p.quantity<=p.min_quantity'); break;
      case 'out': w.add('p.quantity<=0'); break;
      case 'good': w.add('p.quantity>0 AND (p.min_quantity<=0 OR p.quantity>p.min_quantity)'); break;
    }
    final where = w.join(' AND ');
    final n = asInt((await api.query(
      'SELECT COUNT(*) n FROM products p WHERE $where', p)).first['n']);
    final cols = {
      'name': 'p.name', 'qty': 'p.quantity', 'value': 'stock_value',
      'price': 'p.purchase_price', 'code': 'p.product_id',
    };
    final order = cols[q.sort] ?? 'p.name';
    final rows = await api.query(
      'SELECT p.*, cat.name category_name, sup.name supplier_name,'
      ' (p.quantity * CASE WHEN p.avg_cost>0 THEN p.avg_cost ELSE p.purchase_price END) stock_value '
      'FROM products p LEFT JOIN categories cat ON cat.id=p.category_id '
      'LEFT JOIN suppliers sup ON sup.id=p.supplier_id '
      'WHERE $where ORDER BY $order ${q.desc ? 'DESC' : 'ASC'} LIMIT ? OFFSET ?',
      [...p, q.perPage, (q.page - 1) * q.perPage]);
    return Page(rows.map(Product.fromMap).toList(), n, q.page, q.perPage);
  }

  @override
  Future<List<Batch>> batches({String mode = 'soon', int limit = 120}) async {
    final today = dayOnly(DateTime.now());
    final w = <String>['b.tenant_id=?', 'b.is_deleted=0', 'b.is_active=1', 'b.quantity>0'];
    final p = <Object?>[tenantId];
    switch (mode) {
      case 'expired': w.add('date(b.expiry_date)<date(?)'); p.add(iso(today)); break;
      case 'soon':
        w.add('date(b.expiry_date) BETWEEN date(?) AND date(?)');
        p.addAll([iso(today), iso(today.add(const Duration(days: 60)))]); break;
      case 'good':
        w.add('date(b.expiry_date)>date(?)');
        p.add(iso(today.add(const Duration(days: 60)))); break;
    }
    final rows = await api.query(
      'SELECT b.*, p.name product_name FROM product_batches b '
      'JOIN products p ON p.id=b.product_id '
      'WHERE ${w.join(' AND ')} ORDER BY date(b.expiry_date) ASC LIMIT ?',
      [...p, limit]);
    return rows.map(Batch.fromMap).toList();
  }

  @override
  Future<List<ProfitTier>> tiers() async {
    final rows = await api.query(
      'SELECT id, name, arabic_name, profit_percent, dealing_type FROM profit_tiers '
      'WHERE tenant_id=? AND is_active=1 AND is_deleted=0 ORDER BY profit_percent ASC',
      [tenantId]);
    return rows.map(ProfitTier.fromMap).toList();
  }

  @override
  Future<List<Txn>> transactions({String type = 'all', int limit = 80}) async {
    final w = <String>['tt.tenant_id=?', 'tt.is_deleted=0'];
    final p = <Object?>[tenantId];

    if (type == 'all') {
      w.add(inList('tt.transaction_type', kCashTypes));
      p.addAll(kCashTypes);
    } else if (type == 'in') {
      w.add(inList('tt.transaction_type', kCashTypes));
      w.add('tt.amount>0');
      p.addAll(kCashTypes);
    } else if (type == 'out') {
      w.add(inList('tt.transaction_type', kCashTypes));
      w.add('tt.amount<0');
      p.addAll(kCashTypes);
    } else {
      w.add('tt.transaction_type=?');
      p.add(type);
    }

    final rows = await api.query(
      'SELECT tt.*, CASE tt.party_type '
      " WHEN 'customer' THEN (SELECT name FROM customers WHERE id=tt.party_id) "
      " WHEN 'supplier' THEN (SELECT name FROM suppliers WHERE id=tt.party_id) "
      " WHEN 'employee' THEN (SELECT full_name FROM employees WHERE id=tt.party_id) "
      " ELSE 'عام' END party_name "
      'FROM treasury_transactions tt WHERE ${w.join(' AND ')} '
      'ORDER BY tt.transaction_date DESC LIMIT ?',
      [...p, limit],
    );

    return rows.map(Txn.fromMap).toList();
  }

  @override
  Future<ReportData> report(ReportQuery q) async {
    final (f, e) = q.resolve();
    final span = daysBetween(f, e) + 1;
    final pf = f.subtract(Duration(days: span));
    final pe = f.subtract(const Duration(days: 1));
    final t = tenantId;
    final cFilter = q.customerId != null ? ' AND s.customer_id=?' : '';
    final cP = q.customerId != null ? [q.customerId] : <Object?>[];

    final sales = await api.query(
      'SELECT date(s.invoice_date) d, COUNT(*) c, COALESCE(SUM(s.total),0) t,'
      ' COALESCE(SUM(s.total_profit),0) p, COALESCE(SUM(s.paid),0) pd '
      'FROM sale_invoices s WHERE s.tenant_id=? AND s.is_deleted=0 AND $_live '
      'AND date(s.invoice_date) BETWEEN date(?) AND date(?)$cFilter '
      'GROUP BY date(s.invoice_date) ORDER BY d',
      [t, iso(f), iso(e), ...cP]);

    final prev = await api.query(
      'SELECT date(s.invoice_date) d, COUNT(*) c, COALESCE(SUM(s.total),0) t,'
      ' COALESCE(SUM(s.total_profit),0) p FROM sale_invoices s '
      'WHERE s.tenant_id=? AND s.is_deleted=0 AND $_live '
      'AND date(s.invoice_date) BETWEEN date(?) AND date(?)$cFilter '
      'GROUP BY date(s.invoice_date) ORDER BY d',
      [t, iso(pf), iso(pe), ...cP]);

    final cash = await api.query(
      'SELECT date(transaction_date) d,'
      ' COALESCE(SUM(CASE WHEN amount>0 THEN amount ELSE 0 END),0) i,'
      ' COALESCE(SUM(CASE WHEN amount<0 THEN -amount ELSE 0 END),0) o,'
      " COALESCE(SUM(CASE WHEN transaction_type='expense' THEN -amount ELSE 0 END),0) ex,"
      " COALESCE(SUM(CASE WHEN transaction_type='sale_payment' AND amount>0 "
      '   THEN amount ELSE 0 END),0) col '
      'FROM treasury_transactions WHERE tenant_id=? AND is_deleted=0 AND '
      '${inList('transaction_type', kCashTypes)} '
      'AND date(transaction_date) BETWEEN date(?) AND date(?) '
      'GROUP BY date(transaction_date) ORDER BY d',
      [t, ...kCashTypes, iso(f), iso(e)]);

    final purch = await api.query(
      'SELECT date(invoice_date) d, COALESCE(SUM(total),0) t FROM purchase_invoices '
      'WHERE tenant_id=? AND is_deleted=0 AND (status IS NULL OR status!=\'cancelled\') '
      'AND date(invoice_date) BETWEEN date(?) AND date(?) '
      'GROUP BY date(invoice_date) ORDER BY d', [t, iso(f), iso(e)]);

    final sm = {for (final r in sales) r['d'].toString().substring(0, 10): r};
    final cm = {for (final r in cash) r['d'].toString().substring(0, 10): r};
    final pm = {for (final r in purch) r['d'].toString().substring(0, 10): r};

    final points = <DayPoint>[];
    for (var i = 0; i < span; i++) {
      final d = f.add(Duration(days: i));
      final k = iso(d);
      final s = sm[k]; final c = cm[k]; final pu = pm[k];
      points.add(DayPoint(d,
        sales: asNum(s?['t']).toDouble(),
        profit: asNum(s?['p']).toDouble(),
        count: asInt(s?['c']),
        incoming: asNum(c?['i']).toDouble(),
        outgoing: asNum(c?['o']).toDouble(),
        collections: asNum(c?['col']).toDouble(),
      ));
      // مشتريات تُخزَّن في extra عبر حقل منفصل
      if (pu != null) {
        points[points.length - 1] = DayPoint(d,
          sales: asNum(s?['t']).toDouble(),
          profit: asNum(s?['p']).toDouble(),
          count: asInt(s?['c']),
          incoming: asNum(c?['i']).toDouble(),
          outgoing: asNum(c?['o']).toDouble(),
          collections: asNum(pu['t']).toDouble() > 0
              ? asNum(c?['col']).toDouble()
              : asNum(c?['col']).toDouble(),
        );
      }
    }

    final previous = <DayPoint>[];
    final pmap = {for (final r in prev) r['d'].toString().substring(0, 10): r};
    for (var i = 0; i < span; i++) {
      final d = pf.add(Duration(days: i));
      final r = pmap[iso(d)];
      previous.add(DayPoint(d,
        sales: asNum(r?['t']).toDouble(),
        profit: asNum(r?['p']).toDouble(),
        count: asInt(r?['c'])));
    }

    final byType = await api.query(
      'SELECT transaction_type k, COALESCE(SUM(ABS(amount)),0) v, COUNT(*) n '
      'FROM treasury_transactions WHERE tenant_id=? AND is_deleted=0 AND '
      '${inList('transaction_type', kCashTypes)} '
      'AND date(transaction_date) BETWEEN date(?) AND date(?) '
      'GROUP BY transaction_type ORDER BY v DESC',
      [t, ...kCashTypes, iso(f), iso(e)]);

    final topP = await api.query(
      'SELECT p.name label, COALESCE(SUM(i.total),0) v, COALESCE(SUM(i.quantity),0) q '
      'FROM sale_invoice_items i JOIN sale_invoices s ON s.id=i.invoice_id '
      'JOIN products p ON p.id=i.product_id '
      'WHERE s.tenant_id=? AND s.is_deleted=0 AND $_live '
      'AND date(s.invoice_date) BETWEEN date(?) AND date(?)$cFilter '
      'GROUP BY p.id ORDER BY v DESC LIMIT 8', [t, iso(f), iso(e), ...cP]);

    final topC = await api.query(
      'SELECT c.name label, COALESCE(SUM(s.total),0) v, COUNT(*) n '
      'FROM sale_invoices s JOIN customers c ON c.id=s.customer_id '
      'WHERE s.tenant_id=? AND s.is_deleted=0 AND $_live '
      'AND date(s.invoice_date) BETWEEN date(?) AND date(?)$cFilter '
      'GROUP BY c.id ORDER BY v DESC LIMIT 8', [t, iso(f), iso(e), ...cP]);

    return ReportData(
      points: points,
      previous: previous,
      breakdown: byType
          .map((r) => NamedValue(
              Txn.labels[r['label'].toString()] ?? r['label'].toString(),
              asNum(r['v']).toDouble(),
              extra: asNum(r['n']).toDouble(), hint: 'حركة'))
          .toList(),
      topProducts: topP
          .map((r) => NamedValue(r['label'].toString(), asNum(r['v']).toDouble(),
              extra: asNum(r['q']).toDouble(), hint: 'وحدة'))
          .toList(),
      topCustomers: topC
          .map((r) => NamedValue(r['label'].toString(), asNum(r['v']).toDouble(),
              extra: asNum(r['n']).toDouble(), hint: 'فاتورة'))
          .toList(),
      total: points.fold(0.0, (a, b) => a + b.sales),
      profit: points.fold(0.0, (a, b) => a + b.profit),
      collections: points.fold(0.0, (a, b) => a + b.collections),
      expense: cash.fold(0.0, (a, b) => a + asNum(b['ex']).toDouble()),
      purchases: purch.fold(0.0, (a, b) => a + asNum(b['t']).toDouble()),
      invoiceCount: points.fold(0, (a, b) => a + b.count),
      prevTotal: previous.fold(0.0, (a, b) => a + b.sales),
    );
  }

  @override
  Future<List<NamedValue>> searchAll(String term) async {
    final s = '%${term.trim()}%';
    final t = tenantId;
    final out = <NamedValue>[];
    final inv = await api.query(
      'SELECT s.invoice_number label, s.total v, c.name h FROM sale_invoices s '
      'LEFT JOIN customers c ON c.id=s.customer_id '
      'WHERE s.tenant_id=? AND s.is_deleted=0 AND s.invoice_number LIKE ? LIMIT 6', [t, s]);
    for (final r in inv) {
      out.add(NamedValue('فاتورة ${r['label']}', asNum(r['v']).toDouble(),
          hint: (r['h'] ?? 'نقدي').toString()));
    }
    final cu = await api.query(
      'SELECT name label, balance v, phone h FROM customers '
      'WHERE tenant_id=? AND is_deleted=0 AND (name LIKE ? OR phone LIKE ?) LIMIT 6', [t, s, s]);
    for (final r in cu) {
      out.add(NamedValue('عميل · ${r['label']}', asNum(r['v']).toDouble(),
          hint: (r['h'] ?? '').toString()));
    }
    final pr = await api.query(
      'SELECT name label, quantity v, product_id h FROM products '
      'WHERE tenant_id=? AND is_deleted=0 AND (name LIKE ? OR barcode LIKE ?) LIMIT 6', [t, s, s]);
    for (final r in pr) {
      out.add(NamedValue('منتج · ${r['label']}', asNum(r['v']).toDouble(),
          hint: (r['h'] ?? '').toString()));
    }
    return out;
  }
}

// ══════════════════════════════════════════════════════════
//  وضع تجريبي — بيانات مستلزمات طبية مُولّدة بشكل ثابت
// ══════════════════════════════════════════════════════════
class DemoRepo implements TalvoRepo {
  final List<Product> _products = [];
  final List<Party> _customers = [];
  final List<Party> _suppliers = [];
  final List<Invoice> _invoices = [];
  final Map<int, List<InvoiceLine>> _lines = {};
  final Map<int, List<Txn>> _pays = {};
  final List<Batch> _batches = [];
  final List<Txn> _txns = [];
  final List<ProfitTier> _tiers = [];
  final DateTime today = dayOnly(DateTime.now());
  late final double _treasury;

  DemoRepo() {
    final r = Random(20261216);
    _tiers.addAll([
      ProfitTier(1, 'جملة', 12, 'wholesale'),
      ProfitTier(2, 'نصف جملة', 18, 'half_wholesale'),
      ProfitTier(3, 'قطاعي', 25, 'retail'),
      ProfitTier(4, 'تعاقد', 9, 'contract'),
    ]);

    const names = [
      ['بانادول إكسترا 500مج', 'علبة', 42.0, 60.0],
      ['أموكسيل 500مج كبسول', 'علبة', 55.0, 78.0],
      ['شاش طبي معقم 10×10', 'عبوة', 18.5, 28.0],
      ['سرنجة 5 سم', 'قطعة', 3.2, 5.0],
      ['كحول طبي 70% 250مل', 'زجاجة', 22.0, 34.0],
      ['بيتادين محلول 120مل', 'زجاجة', 38.0, 55.0],
      ['قطن طبي 100جم', 'عبوة', 14.0, 22.0],
      ['جوانتي لاتكس مقاس M', 'علبة', 95.0, 135.0],
      ['كمامة طبية 3 طبقات', 'علبة', 26.0, 40.0],
      ['ترمومتر ديجيتال', 'قطعة', 110.0, 165.0],
      ['جهاز ضغط زئبقي', 'قطعة', 480.0, 690.0],
      ['محلول ملح 0.9% 500مل', 'كيس', 16.0, 25.0],
      ['جلوكوز 5% 500مل', 'كيس', 19.0, 29.0],
      ['لصقات جروح مقاومة للماء', 'علبة', 12.5, 20.0],
      ['فيتامين سي 1000مج فوار', 'أنبوب', 34.0, 50.0],
      ['أوجمنتين 1جم', 'علبة', 128.0, 175.0],
      ['كونجستال أقراص', 'علبة', 30.0, 45.0],
      ['مطهر أرضيات 1 لتر', 'زجاجة', 45.0, 68.0],
      ['ميزان حرارة بالأشعة', 'قطعة', 320.0, 470.0],
      ['قسطرة وريدية 22G', 'قطعة', 8.5, 14.0],
      ['ضماد ضاغط 10سم', 'لفة', 15.0, 24.0],
      ['محلول عدسات 360مل', 'زجاجة', 88.0, 125.0],
      ['شرائط سكر 50 شريط', 'علبة', 145.0, 210.0],
      ['جهاز سكر منزلي', 'قطعة', 395.0, 560.0],
    ];
    const cats = ['مسكنات', 'مضادات حيوية', 'مستلزمات', 'محاليل', 'أجهزة', 'مطهرات'];
    const supNames = [
      'شركة الدواء المتحدة', 'موزع الجملة — القاهرة', 'شركة المستلزمات الطبية',
      'مخازن الشفاء الكبرى', 'شركة النيل فارما',
    ];
    for (var i = 0; i < supNames.length; i++) {
      _suppliers.add(Party(
        id: i + 1, kind: PartyKind.supplier, code: 'SUP-${(i + 1).toString().padLeft(3, '0')}',
        name: supNames[i], phone: '010${(10000000 + r.nextInt(8999999))}',
        balance: (r.nextInt(40) * 750).toDouble(), totalPurchases: 0,
        tier: i == 0 ? 'ماسي' : 'فضي', dealing: 'wholesale',
        invoiceCount: 6 + r.nextInt(9),
      ));
    }
    for (var i = 0; i < names.length; i++) {
      final n = names[i];
      final q = (r.nextInt(240) - 25).toDouble();
      _products.add(Product(
        id: i + 1, code: 'PRD-${(i + 1).toString().padLeft(3, '0')}',
        name: n[0] as String, unit: n[1] as String,
        barcode: '622${1000000 + r.nextInt(8999999)}',
        category: cats[i % cats.length],
        supplier: _suppliers[i % _suppliers.length].name,
        location: 'رف ${1 + i % 8} · ممر ${1 + i % 3}',
        quantity: q < 0 ? 0 : q,
        minQty: (5 + r.nextInt(25)).toDouble(),
        purchasePrice: (n[2] as num).toDouble(),
        publicPrice: (n[3] as num).toDouble(),
        avgCost: (n[2] as num).toDouble() * (0.95 + r.nextDouble() * 0.1),
      ));
      final nb = 1 + r.nextInt(2);
      for (var b = 0; b < nb; b++) {
        _batches.add(Batch(
          id: _batches.length + 1, productId: i + 1,
          number: 'BATCH-2026${(i + 1).toString().padLeft(3, '0')}-${b + 1}',
          productName: n[0] as String,
          expiry: today.add(Duration(days: -40 + r.nextInt(700))),
          quantity: 10 + r.nextInt(120).toDouble(),
          cost: (n[2] as num).toDouble(),
        ));
      }
    }

    const cuNames = [
      'صيدلية النور', 'صيدلية الشفاء', 'مستشفى الحياةSpecial', 'عيادة د. أحمد سمير',
      'صيدلية الأمل', 'مركز الرحمة الطبي', 'صيدلية الواحة', 'مستوصف السلام',
      'صيدلية المدينة', 'عيادة د. منى فؤاد', 'مجمع الشفاء الطبي', 'صيدلية الفجر',
      'مستشفى النيل التخصصي', 'صيدلية الزهور',
    ];
    for (var i = 0; i < cuNames.length; i++) {
      _customers.add(Party(
        id: i + 1, kind: PartyKind.customer,
        code: 'CUS-${(i + 1).toString().padLeft(3, '0')}',
        name: cuNames[i].replaceAll('Special', ' التخصصي'),
        phone: '011${10000000 + r.nextInt(89999999)}',
        tier: ['ماسي', 'بلاتيني', 'ذهبي', 'فضي'][i % 4],
        dealing: ['wholesale', 'retail', 'contract'][i % 3],
        creditLimit: (i % 3 == 0 ? 40000 : 15000).toDouble(),
        invoiceCount: 0, unpaidCount: 0, totalPurchases: 0,
      ));
    }

    var seq = 1;
    for (var d = 119; d >= 0; d--) {
      final day = today.subtract(Duration(days: d));
      final n = day.weekday == 5 ? 1 + r.nextInt(2) : 1 + r.nextInt(4);
      for (var k = 0; k < n; k++) {
        final cu = _customers[r.nextInt(_customers.length)];
        final tier = _tiers[r.nextInt(_tiers.length)];
        final lines = <InvoiceLine>[];
        final nl = 1 + r.nextInt(5);
        var sub = 0.0, cost = 0.0;
        for (var j = 0; j < nl; j++) {
          final p = _products[r.nextInt(_products.length)];
          final q = (1 + r.nextInt(12)).toDouble();
          final price = double.parse(p.sellingAt(tier.percent).toStringAsFixed(2));
          final disc = r.nextInt(7) == 0 ? price * 0.05 : 0.0;
          final tot = double.parse((q * price - disc).toStringAsFixed(2));
          sub += tot; cost += q * p.purchasePrice;
          lines.add(InvoiceLine(
            name: p.name, unit: p.unit, quantity: q,
            price: price, discount: double.parse(disc.toStringAsFixed(2)),
            total: tot, cost: p.purchasePrice));
        }
        final gd = r.nextInt(9) == 0 ? sub * 0.03 : 0.0;
        final total = double.parse((sub - gd).toStringAsFixed(2));
        final terms = [0, 7, 15, 30][r.nextInt(4)];
        final roll = r.nextInt(100);
        double paid;
        if (roll < 52) {
          paid = total;
        } else if (roll < 78) {
          paid = double.parse((total * (0.25 + r.nextDouble() * 0.5)).toStringAsFixed(2));
        } else {
          paid = 0;
        }
        final rem = double.parse((total - paid).toStringAsFixed(2));
        final id = seq;
        final num = 'INV-${day.year}${day.month.toString().padLeft(2, '0')}'
            '${day.day.toString().padLeft(2, '0')}-${seq.toString().padLeft(3, '0')}';
        final created = DateTime(day.year, day.month, day.day, 9 + r.nextInt(11), r.nextInt(60));
        var inv = Invoice(
          id: id, number: num, date: day,
          due: terms == 0 ? null : day.add(Duration(days: terms)),
          total: total, paid: paid, remaining: rem,
          profit: double.parse((total - cost).toStringAsFixed(2)),
          status: rem <= 0.009 ? 'paid' : (paid > 0 ? 'partially_paid' : 'pending'),
          paymentType: rem <= 0.009 ? 'cash' : 'credit',
          customerId: cu.id, customerName: cu.name, customerPhone: cu.phone,
          itemCount: lines.length,
        );
        _lines[id] = lines;
        final pays = <Txn>[];
        if (paid > 0) {
          final pd = created.add(Duration(days: rem <= 0.009 ? 0 : 2 + r.nextInt(9)));
          pays.add(Txn(id: id * 10, date: pd, type: 'payment', amount: -paid,
              description: 'دفعة على فاتورة $num', source: 'customer'));
          _txns.add(Txn(id: 100000 + id, date: pd, type: 'sale_payment',
              amount: paid, party: cu.name, description: 'دفعة على فاتورة $num'));
          inv = inv.withLastPayment(pd);
        }
        _pays[id] = pays;
        _invoices.add(inv);
        seq++;
      }
      if (r.nextInt(3) == 0) {
        final ex = 120 + r.nextInt(1400).toDouble();
        _txns.add(Txn(id: 200000 + d, date: day.add(const Duration(hours: 13)),
            type: 'expense', amount: -ex, party: 'عام',
            description: ['بنزين وتوصيل', 'صيانة أجهزة', 'كهرباء ومياه', 'مستلزمات مكتبية',
                          'ضيافة وشاي', 'صيانة كاميرات'][r.nextInt(6)]));
      }
      if (day.day == 1) {
        _txns.add(Txn(id: 300000 + d, date: day.add(const Duration(hours: 11)),
            type: 'salary_paid', amount: -(9000 + r.nextInt(6000)).toDouble(),
            party: 'رواتب الموظفين', description: 'صرف رواتب الشهر'));
      }
      if (r.nextInt(6) == 0) {
        final s = _suppliers[r.nextInt(_suppliers.length)];
        _txns.add(Txn(id: 400000 + d, date: day.add(const Duration(hours: 15)),
            type: 'purchase_payment', amount: -(1500 + r.nextInt(9000)).toDouble(),
            party: s.name, description: 'دفعة لمورد على فواتير شراء'));
      }
    }
    _txns.add(Txn(id: 999999, date: today.subtract(const Duration(days: 120)),
        type: 'deposit', amount: 250000, party: 'عام', description: 'رصيد افتتاحي للخزينة'));
    _txns.sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));

    for (final c in _customers) {
      final mine = _invoices.where((e) => e.customerId == c.id).toList();
      _customers[_customers.indexOf(c)] = Party(
        id: c.id, kind: c.kind, code: c.code, name: c.name, phone: c.phone,
        tier: c.tier, dealing: c.dealing, creditLimit: c.creditLimit,
        balance: mine.fold(0.0, (a, b) => a + b.remaining),
        totalPurchases: mine.fold(0.0, (a, b) => a + b.total),
        invoiceCount: mine.length,
        unpaidCount: mine.where((e) => !e.isPaid).length,
        overdueCount: mine.where((e) => e.isOverdue(today)).length,
        overdueAmount: mine.where((e) => e.isOverdue(today))
            .fold(0.0, (a, b) => a + b.remaining),
        lastDate: mine.isEmpty ? null
            : mine.map((e) => e.date!).reduce((a, b) => a.isAfter(b) ? a : b),
      );
    }
    _treasury = _txns.fold(0.0, (a, b) => a + b.amount);
  }

  @override
  String get sourceLabel => 'وضع تجريبي';
  
  @override
  bool get readOnly => true;

  @override
  Future<Overview> overview() async {
    await Future.delayed(const Duration(milliseconds: 240));
    final ms = DateTime(today.year, today.month, 1);
    final td = _invoices.where((e) => e.date == today).toList();
    final mo = _invoices.where((e) => !e.date!.isBefore(ms)).toList();
    final unpaid = _invoices.where((e) => !e.isPaid).toList();
    final od = unpaid.where((e) => e.isOverdue(today)).toList();
    final dt = unpaid.where((e) => e.due == today).toList();
    final wk = unpaid.where((e) =>
        e.due != null && !e.due!.isBefore(today) &&
        !e.due!.isAfter(today.add(const Duration(days: 7)))).toList();
    final since = today.subtract(const Duration(days: 29));
    final trend = <DayPoint>[];
    for (var i = 0; i < 30; i++) {
      final d = since.add(Duration(days: i));
      final s = _invoices.where((e) => e.date == d).toList();
      final c = _txns.where((e) => dayOnly(e.date ?? d) == d).toList();
      trend.add(DayPoint(d,
        sales: s.fold(0.0, (a, b) => a + b.total),
        profit: s.fold(0.0, (a, b) => a + b.profit),
        count: s.length,
        incoming: c.where((e) => e.amount > 0).fold(0.0, (a, b) => a + b.amount),
        outgoing: c.where((e) => e.amount < 0).fold(0.0, (a, b) => a - b.amount),
        collections: c.where((e) => e.type == 'sale_payment')
            .fold(0.0, (a, b) => a + b.amount)));
    }
    Map<String, double> agg(Iterable<Invoice> src, String Function(Invoice) key,
        double Function(Invoice) val) {
      final m = <String, double>{};
      for (final e in src) { m[key(e)] = (m[key(e)] ?? 0) + val(e); }
      return m;
    }
    final tp = <String, double>{};
    final tq = <String, double>{};
    for (final inv in mo) {
      for (final l in _lines[inv.id] ?? const <InvoiceLine>[]) {
        tp[l.name] = (tp[l.name] ?? 0) + l.total;
        tq[l.name] = (tq[l.name] ?? 0) + l.quantity;
      }
    }
    final topP = tp.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final tc = agg(mo, (e) => e.customerName, (e) => e.total).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final urgent = [...unpaid.where((e) => e.due != null)]
      ..sort((a, b) => a.due!.compareTo(b.due!));

    return Overview(
      treasury: _treasury,
      todaySales: td.fold(0.0, (a, b) => a + b.total),
      todayPaid: td.fold(0.0, (a, b) => a + b.paid),
      todayCount: td.length,
      todayProfit: td.fold(0.0, (a, b) => a + b.profit),
      monthSales: mo.fold(0.0, (a, b) => a + b.total),
      monthCount: mo.length,
      monthProfit: mo.fold(0.0, (a, b) => a + b.profit),
      monthPurchases: 148500,
      receivables: _customers.where((e) => e.balance > 0)
          .fold(0.0, (a, b) => a + b.balance),
      payables: _suppliers.fold(0.0, (a, b) => a + b.balance),
      overdueAmount: od.fold(0.0, (a, b) => a + b.remaining),
      dueTodayAmount: dt.fold(0.0, (a, b) => a + b.remaining),
      dueWeekAmount: wk.fold(0.0, (a, b) => a + b.remaining),
      overdueCount: od.length, dueTodayCount: dt.length,
      products: _products.length,
      lowStock: _products.where((e) => e.low).length,
      outOfStock: _products.where((e) => e.out).length,
      stockValue: _products.fold(0.0, (a, b) => a + b.stockValue),
      customers: _customers.length, suppliers: _suppliers.length,
      expired: _batches.where((e) => e.isExpired(today)).length,
      expiringSoon: _batches.where((e) =>
          !e.isExpired(today) && e.daysLeft(today) <= 30).length,
      trend: trend,
      topProducts: topP.take(6)
          .map((e) => NamedValue(e.key, e.value, extra: tq[e.key] ?? 0, hint: 'وحدة'))
          .toList(),
      topCustomers: tc.take(6)
          .map((e) => NamedValue(e.key, e.value, hint: 'فاتورة')).toList(),
      urgent: urgent.take(6).toList(),
      recent: _txns.take(8).toList(),
    );
  }

  List<Invoice> _filter(InvoiceQuery q) {
    var l = _invoices.where((e) => e.status != 'cancelled' && e.status != 'merged').toList();
    if (q.search.trim().isNotEmpty) {
      final s = q.search.trim().toLowerCase();
      l = l.where((e) =>
          e.number.toLowerCase().contains(s) ||
          e.customerName.toLowerCase().contains(s) ||
          e.customerPhone.contains(s)).toList();
    }
    switch (q.status) {
      case 'unpaid': l = l.where((e) => !e.isPaid).toList(); break;
      case 'paid': l = l.where((e) => e.isPaid).toList(); break;
      case 'partial': l = l.where((e) => e.isPartial).toList(); break;
      case 'pending': l = l.where((e) => e.paid <= 0.009 && !e.isPaid).toList(); break;
    }
    switch (q.due) {
      case 'overdue': l = l.where((e) => e.isOverdue(today)).toList(); break;
      case 'today': l = l.where((e) => e.due == today).toList(); break;
      case 'tomorrow':
        l = l.where((e) => e.due == today.add(const Duration(days: 1))).toList(); break;
      case 'week':
        l = l.where((e) => e.due != null && !e.due!.isBefore(today) &&
            !e.due!.isAfter(today.add(const Duration(days: 7)))).toList(); break;
      case 'month':
        l = l.where((e) => e.due != null && !e.due!.isBefore(today) &&
            !e.due!.isAfter(today.add(const Duration(days: 30)))).toList(); break;
      case 'nodate': l = l.where((e) => e.due == null).toList(); break;
    }
    if (q.customerId != null) l = l.where((e) => e.customerId == q.customerId).toList();
    if (q.from != null) l = l.where((e) => !e.date!.isBefore(dayOnly(q.from!))).toList();
    if (q.to != null) l = l.where((e) => !e.date!.isAfter(dayOnly(q.to!))).toList();
    int cmp(Invoice a, Invoice b) {
      switch (q.sort) {
        case 'total': return a.total.compareTo(b.total);
        case 'remaining': return a.remaining.compareTo(b.remaining);
        case 'profit': return a.profit.compareTo(b.profit);
        case 'number': return a.number.compareTo(b.number);
        case 'customer': return a.customerName.compareTo(b.customerName);
        case 'due':
          return (a.due ?? DateTime(2100)).compareTo(b.due ?? DateTime(2100));
        default: return a.date!.compareTo(b.date!);
      }
    }
    l.sort((a, b) => q.desc ? cmp(b, a) : cmp(a, b));
    return l;
  }

  @override
  Future<Page<Invoice>> invoices(InvoiceQuery q) async {
    await Future.delayed(const Duration(milliseconds: 170));
    final l = _filter(q);
    final start = (q.page - 1) * q.perPage;
    final items = start >= l.length
        ? <Invoice>[]
        : l.sublist(start, (start + q.perPage).clamp(0, l.length));
    return Page(items, l.length, q.page, q.perPage, sums: {
      'total': l.fold(0.0, (a, b) => a + b.total),
      'paid': l.fold(0.0, (a, b) => a + b.paid),
      'remaining': l.fold(0.0, (a, b) => a + b.remaining),
      'profit': l.fold(0.0, (a, b) => a + b.profit),
    });
  }

  @override
  Future<InvoiceDetail> invoice(int id) async {
    await Future.delayed(const Duration(milliseconds: 140));
    final inv = _invoices.firstWhere((e) => e.id == id);
    final lines = _lines[id] ?? const [];
    return InvoiceDetail(
      invoice: inv,
      lines: lines,
      payments: _pays[id] ?? const [],
      subtotal: lines.fold(0.0, (a, b) => a + b.total),
      discount: lines.fold(0.0, (a, b) => a + b.discount),
      tax: 0, taxRate: 0,
      cost: lines.fold(0.0, (a, b) => a + b.quantity * b.cost),
      notes: '',
    );
  }

  @override
  Future<List<Party>> parties(PartyKind kind,
      {String search = '', String sort = 'balance', bool desc = true,
       String filter = 'all'}) async {
    await Future.delayed(const Duration(milliseconds: 150));
    var l = kind == PartyKind.customer ? [..._customers] : [..._suppliers];
    if (search.trim().isNotEmpty) {
      final s = search.trim().toLowerCase();
      l = l.where((e) =>
          e.name.toLowerCase().contains(s) ||
          e.code.toLowerCase().contains(s) || e.phone.contains(s)).toList();
    }
    switch (filter) {
      case 'debit': l = l.where((e) => e.balance > 0.009).toList(); break;
      case 'credit': l = l.where((e) => e.balance < -0.009).toList(); break;
      case 'zero': l = l.where((e) => e.balance.abs() <= 0.009).toList(); break;
    }
    int cmp(Party a, Party b) {
      switch (sort) {
        case 'name': return a.name.compareTo(b.name);
        case 'purchases': return a.totalPurchases.compareTo(b.totalPurchases);
        case 'invoices': return a.invoiceCount.compareTo(b.invoiceCount);
        case 'overdue': return a.overdueAmount.compareTo(b.overdueAmount);
        default: return a.balance.compareTo(b.balance);
      }
    }
    l.sort((a, b) => desc ? cmp(b, a) : cmp(a, b));
    return l;
  }

  @override
  Future<PartyDetail> party(PartyKind kind, int id) async {
    final all = await parties(kind);
    final p = all.firstWhere((e) => e.id == id);
    final invs = kind == PartyKind.customer
        ? _invoices.where((e) => e.customerId == id).toList()
        : <Invoice>[];
    invs.sort((a, b) => b.date!.compareTo(a.date!));
    final tx = kind == PartyKind.customer
        ? invs.expand((e) => _pays[e.id] ?? const <Txn>[]).toList()
        : _txns.where((e) => e.party == p.name).toList();
    tx.sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
    return PartyDetail(
      party: p, invoices: invs.take(60).toList(), transactions: tx.take(40).toList(),
      paidTotal: invs.fold(0.0, (a, b) => a + b.paid),
      remainingTotal: invs.fold(0.0, (a, b) => a + b.remaining),
    );
  }

  @override
  Future<Page<Product>> products(ProductQuery q) async {
    await Future.delayed(const Duration(milliseconds: 150));
    var l = [..._products];
    if (q.search.trim().isNotEmpty) {
      final s = q.search.trim().toLowerCase();
      l = l.where((e) =>
          e.name.toLowerCase().contains(s) || e.code.toLowerCase().contains(s) ||
          e.barcode.contains(s) || e.location.toLowerCase().contains(s)).toList();
    }
    switch (q.stock) {
      case 'low': l = l.where((e) => e.low).toList(); break;
      case 'out': l = l.where((e) => e.out).toList(); break;
      case 'good': l = l.where((e) => !e.low && !e.out).toList(); break;
    }
    int cmp(Product a, Product b) {
      switch (q.sort) {
        case 'qty': return a.quantity.compareTo(b.quantity);
        case 'value': return a.stockValue.compareTo(b.stockValue);
        case 'price': return a.purchasePrice.compareTo(b.purchasePrice);
        case 'code': return a.code.compareTo(b.code);
        default: return a.name.compareTo(b.name);
      }
    }
    l.sort((a, b) => q.desc ? cmp(b, a) : cmp(a, b));
    final st = (q.page - 1) * q.perPage;
    return Page(
      st >= l.length ? [] : l.sublist(st, (st + q.perPage).clamp(0, l.length)),
      l.length, q.page, q.perPage);
  }

  @override
  Future<List<Batch>> batches({String mode = 'soon', int limit = 120}) async {
    await Future.delayed(const Duration(milliseconds: 140));
    var l = [..._batches];
    switch (mode) {
      case 'expired': l = l.where((e) => e.isExpired(today)).toList(); break;
      case 'soon':
        l = l.where((e) => !e.isExpired(today) && e.daysLeft(today) <= 60).toList(); break;
      case 'good': l = l.where((e) => e.daysLeft(today) > 60).toList(); break;
    }
    l.sort((a, b) => (a.expiry ?? DateTime(2100)).compareTo(b.expiry ?? DateTime(2100)));
    return l.take(limit).toList();
  }

  @override
  Future<List<ProfitTier>> tiers() async => _tiers;

  @override
  Future<List<Txn>> transactions({String type = 'all', int limit = 80}) async {
    await Future.delayed(const Duration(milliseconds: 130));
    var l = [..._txns];
    if (type == 'in') l = l.where((e) => e.amount > 0).toList();
    if (type == 'out') l = l.where((e) => e.amount < 0).toList();
    if (type != 'all' && type != 'in' && type != 'out') {
      l = l.where((e) => e.type == type).toList();
    }
    return l.take(limit).toList();
  }

  @override
  Future<ReportData> report(ReportQuery q) async {
    await Future.delayed(const Duration(milliseconds: 220));
    final (f, e) = q.resolve();
    final span = daysBetween(f, e) + 1;
    List<DayPoint> build(DateTime start) {
      final out = <DayPoint>[];
      for (var i = 0; i < span; i++) {
        final d = start.add(Duration(days: i));
        final s = _invoices.where((x) => x.date == d &&
            (q.customerId == null || x.customerId == q.customerId)).toList();
        final c = _txns.where((x) => dayOnly(x.date ?? d) == d).toList();
        out.add(DayPoint(d,
          sales: s.fold(0.0, (a, b) => a + b.total),
          profit: s.fold(0.0, (a, b) => a + b.profit),
          count: s.length,
          incoming: c.where((x) => x.amount > 0).fold(0.0, (a, b) => a + b.amount),
          outgoing: c.where((x) => x.amount < 0).fold(0.0, (a, b) => a - b.amount),
          collections: c.where((x) => x.type == 'sale_payment')
              .fold(0.0, (a, b) => a + b.amount)));
      }
      return out;
    }
    final pts = build(f);
    final prev = build(f.subtract(Duration(days: span)));
    final inRange = _invoices.where((x) =>
        !x.date!.isBefore(f) && !x.date!.isAfter(e) &&
        (q.customerId == null || x.customerId == q.customerId)).toList();
    final tp = <String, double>{}; final tq = <String, double>{};
    for (final inv in inRange) {
      for (final l in _lines[inv.id] ?? const <InvoiceLine>[]) {
        tp[l.name] = (tp[l.name] ?? 0) + l.total;
        tq[l.name] = (tq[l.name] ?? 0) + l.quantity;
      }
    }
    final topP = tp.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final tcMap = <String, double>{}; final tcN = <String, int>{};
    for (final x in inRange) {
      tcMap[x.customerName] = (tcMap[x.customerName] ?? 0) + x.total;
      tcN[x.customerName] = (tcN[x.customerName] ?? 0) + 1;
    }
    final topC = tcMap.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final tx = _txns.where((x) =>
        x.date != null && !dayOnly(x.date!).isBefore(f) && !dayOnly(x.date!).isAfter(e));
    final bt = <String, double>{}; final bn = <String, int>{};
    for (final x in tx) {
      bt[x.label] = (bt[x.label] ?? 0) + x.amount.abs();
      bn[x.label] = (bn[x.label] ?? 0) + 1;
    }
    final btL = bt.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return ReportData(
      points: pts, previous: prev,
      breakdown: btL.map((x) => NamedValue(x.key, x.value,
          extra: (bn[x.key] ?? 0).toDouble(), hint: 'حركة')).toList(),
      topProducts: topP.take(8).map((x) => NamedValue(x.key, x.value,
          extra: tq[x.key] ?? 0, hint: 'وحدة')).toList(),
      topCustomers: topC.take(8).map((x) => NamedValue(x.key, x.value,
          extra: (tcN[x.key] ?? 0).toDouble(), hint: 'فاتورة')).toList(),
      total: pts.fold(0.0, (a, b) => a + b.sales),
      profit: pts.fold(0.0, (a, b) => a + b.profit),
      collections: pts.fold(0.0, (a, b) => a + b.collections),
      expense: tx.where((x) => x.type == 'expense').fold(0.0, (a, b) => a - b.amount),
      purchases: 148500 * span / 30,
      invoiceCount: pts.fold(0, (a, b) => a + b.count),
      prevTotal: prev.fold(0.0, (a, b) => a + b.sales),
    );
  }

  @override
  Future<List<NamedValue>> searchAll(String term) async {
    final s = term.trim().toLowerCase();
    if (s.isEmpty) return [];
    final out = <NamedValue>[];
    for (final i in _invoices.where((e) => e.number.toLowerCase().contains(s)).take(5)) {
      out.add(NamedValue('فاتورة ${i.number}', i.total, hint: i.customerName));
    }
    for (final c in _customers.where((e) =>
        e.name.toLowerCase().contains(s) || e.phone.contains(s)).take(5)) {
      out.add(NamedValue('عميل · ${c.name}', c.balance, hint: c.phone));
    }
    for (final p in _products.where((e) =>
        e.name.toLowerCase().contains(s) || e.barcode.contains(s)).take(5)) {
      out.add(NamedValue('منتج · ${p.name}', p.quantity, hint: p.code));
    }
    return out;
  }
}