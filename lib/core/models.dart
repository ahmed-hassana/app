import 'fmt.dart';

enum PartyKind { customer, supplier }

class ProfitTier {
  final int id;
  final String name;
  final double percent;
  final String dealing;
  ProfitTier(this.id, this.name, this.percent, this.dealing);
  factory ProfitTier.fromMap(Map<String, dynamic> m) => ProfitTier(
        asInt(m['id']),
        (m['arabic_name'] ?? m['name'] ?? 'شريحة').toString(),
        asNum(m['profit_percent']).toDouble(),
        (m['dealing_type'] ?? 'retail').toString(),
      );
}

class Invoice {
  final int id;
  final String number;
  final DateTime? date;
  final DateTime? due;
  final double total, paid, remaining, profit;
  final String status;
  final String paymentType;
  final int? customerId;
  final String customerName;
  final String customerPhone;
  final int itemCount;
  final DateTime? lastPayment;

  Invoice({
    required this.id,
    required this.number,
    this.date,
    this.due,
    this.total = 0,
    this.paid = 0,
    this.remaining = 0,
    this.profit = 0,
    this.status = 'pending',
    this.paymentType = '',
    this.customerId,
    this.customerName = 'نقدي',
    this.customerPhone = '',
    this.itemCount = 0,
    this.lastPayment,
  });

  bool get isPaid => remaining <= 0.009;
  bool get isPartial => paid > 0.009 && !isPaid;
  bool isOverdue(DateTime today) =>
      due != null && !isPaid && dayOnly(due!).isBefore(dayOnly(today));
  int overdueDays(DateTime today) =>
      due == null ? 0 : (isOverdue(today) ? daysBetween(due!, today) : 0);

  String get statusLabel {
    if (status == 'cancelled') return 'ملغاة';
    if (status == 'merged') return 'مدموجة';
    if (isPaid) return 'مدفوعة';
    if (isPartial) return 'جزئية';
    return 'معلقة';
  }

  String get paymentLabel => const {
        'cash': 'نقدي',
        'credit': 'آجل',
        'check': 'شيك',
        'transfer': 'تحويل',
      }[paymentType] ??
      (paymentType.isEmpty ? '—' : paymentType);

  factory Invoice.fromMap(Map<String, dynamic> m) => Invoice(
        id: asInt(m['id']),
        number: (m['invoice_number'] ?? '—').toString(),
        date: asDate(m['invoice_date']),
        due: asDate(m['due_date']),
        total: asNum(m['total']).toDouble(),
        paid: asNum(m['paid']).toDouble(),
        remaining: asNum(m['remaining']).toDouble(),
        profit: asNum(m['total_profit']).toDouble(),
        status: (m['status'] ?? 'pending').toString(),
        paymentType: (m['payment_type'] ?? '').toString(),
        customerId: m['customer_id'] == null ? null : asInt(m['customer_id']),
        customerName: (m['customer_name'] ?? 'نقدي').toString(),
        customerPhone: (m['customer_phone'] ?? '').toString(),
        itemCount: asInt(m['item_count']),
      );

  Invoice withLastPayment(DateTime? d) => Invoice(
        id: id, number: number, date: date, due: due,
        total: total, paid: paid, remaining: remaining, profit: profit,
        status: status, paymentType: paymentType, customerId: customerId,
        customerName: customerName, customerPhone: customerPhone,
        itemCount: itemCount, lastPayment: d,
      );
}

class InvoiceLine {
  final String name, unit;
  final double quantity, price, discount, total, cost;
  InvoiceLine({
    required this.name,
    this.unit = '',
    this.quantity = 0,
    this.price = 0,
    this.discount = 0,
    this.total = 0,
    this.cost = 0,
  });
  double get profit => total - quantity * cost;
  factory InvoiceLine.fromMap(Map<String, dynamic> m) => InvoiceLine(
        name: (m['product_name'] ?? 'منتج محذوف').toString(),
        unit: (m['unit'] ?? '').toString(),
        quantity: asNum(m['quantity']).toDouble(),
        price: asNum(m['unit_price']).toDouble(),
        discount: asNum(m['discount']).toDouble(),
        total: asNum(m['total']).toDouble(),
        cost: asNum(m['cost_price']).toDouble(),
      );
}

class Txn {
  final int id;
  final DateTime? date;
  final String type, party, description;
  final double amount;
  final String source;
  Txn({
    required this.id,
    this.date,
    this.type = '',
    this.party = '',
    this.description = '',
    this.amount = 0,
    this.source = 'treasury',
  });

  static const labels = {
    'sale_payment': 'دفعة عميل',
    'customer_return': 'مرتجع عميل',
    'purchase_payment': 'دفع مورد',
    'supplier_payment': 'دفع مورد',
    'supplier_return': 'مرتجع مورد',
    'expense': 'مصروف',
    'salary': 'راتب',
    'salary_paid': 'صرف راتب',
    'salary_advance': 'سلفة موظف',
    'salary_earned': 'استحقاق راتب',
    'deposit': 'إيداع خزينة',
    'withdraw': 'سحب من خزينة',
    'adjustment': 'تعديل',
    'bonus': 'مكافأة',
    'invoice': 'فاتورة',
    'payment': 'دفعة',
    'return': 'مرتجع',
    'overdue': 'زيادة تأخير',
  };

  String get label => labels[type] ?? type;
  bool get incoming => amount > 0;

  factory Txn.fromMap(Map<String, dynamic> m) => Txn(
        id: asInt(m['id']),
        date: asDate(m['transaction_date']),
        type: (m['transaction_type'] ?? '').toString(),
        party: (m['party_name'] ?? '').toString(),
        description: (m['description'] ?? '').toString(),
        amount: asNum(m['amount']).toDouble(),
        source: (m['src'] ?? 'treasury').toString(),
      );
}

class InvoiceDetail {
  final Invoice invoice;
  final List<InvoiceLine> lines;
  final List<Txn> payments;
  final double subtotal, discount, tax, taxRate, cost;
  final String notes;
  InvoiceDetail({
    required this.invoice,
    required this.lines,
    required this.payments,
    this.subtotal = 0,
    this.discount = 0,
    this.tax = 0,
    this.taxRate = 0,
    this.cost = 0,
    this.notes = '',
  });
}

class Party {
  final int id;
  final String code, name, phone, tier, dealing;
  final double balance, creditLimit, totalPurchases;
  final int invoiceCount, unpaidCount, overdueCount;
  final double overdueAmount;
  final DateTime? lastDate;
  final bool active;
  final PartyKind kind;

  Party({
    required this.id,
    required this.kind,
    this.code = '',
    this.name = '',
    this.phone = '',
    this.tier = '',
    this.dealing = '',
    this.balance = 0,
    this.creditLimit = 0,
    this.totalPurchases = 0,
    this.invoiceCount = 0,
    this.unpaidCount = 0,
    this.overdueCount = 0,
    this.overdueAmount = 0,
    this.lastDate,
    this.active = true,
  });

  String get dealingLabel => const {
        'retail': 'قطاعي',
        'wholesale': 'جملة',
        'contract': 'تعاقد',
      }[dealing] ??
      '—';

  factory Party.fromMap(Map<String, dynamic> m, PartyKind k) => Party(
        id: asInt(m['id']),
        kind: k,
        code: (m['code'] ?? '').toString(),
        name: (m['name'] ?? '—').toString(),
        phone: (m['phone'] ?? '').toString(),
        tier: (m['tier'] ?? '').toString(),
        dealing: (m['dealing_type'] ?? '').toString(),
        balance: asNum(m['balance']).toDouble(),
        creditLimit: asNum(m['credit_limit']).toDouble(),
        totalPurchases: asNum(m['total_purchases']).toDouble(),
        invoiceCount: asInt(m['invoice_count']),
        unpaidCount: asInt(m['unpaid_count']),
        overdueCount: asInt(m['overdue_count']),
        overdueAmount: asNum(m['overdue_amount']).toDouble(),
        lastDate: asDate(m['last_date']),
        active: asBool(m['is_active'] ?? 1),
      );
}

class PartyDetail {
  final Party party;
  final List<Invoice> invoices;
  final List<Txn> transactions;
  final double paidTotal, remainingTotal;
  PartyDetail({
    required this.party,
    required this.invoices,
    required this.transactions,
    this.paidTotal = 0,
    this.remainingTotal = 0,
  });
}

class Product {
  final int id;
  final String code, name, barcode, unit, category, supplier, location;
  final double quantity, minQty, purchasePrice, publicPrice, avgCost;
  final bool active, trackBatches;
  Product({
    required this.id,
    this.code = '',
    this.name = '',
    this.barcode = '',
    this.unit = '',
    this.category = '',
    this.supplier = '',
    this.location = '',
    this.quantity = 0,
    this.minQty = 0,
    this.purchasePrice = 0,
    this.publicPrice = 0,
    this.avgCost = 0,
    this.active = true,
    this.trackBatches = true,
  });

  bool get out => quantity <= 0;
  bool get low => !out && minQty > 0 && quantity <= minQty;
  double get stockValue => quantity * (avgCost > 0 ? avgCost : purchasePrice);
  double sellingAt(double percent) =>
      purchasePrice <= 0 ? 0 : purchasePrice * (1 + percent / 100);

  factory Product.fromMap(Map<String, dynamic> m) => Product(
        id: asInt(m['id']),
        code: (m['product_id'] ?? '').toString(),
        name: (m['name'] ?? '—').toString(),
        barcode: (m['barcode'] ?? '').toString(),
        unit: (m['unit'] ?? '').toString(),
        category: (m['category_name'] ?? '').toString(),
        supplier: (m['supplier_name'] ?? '').toString(),
        location: (m['location'] ?? '').toString(),
        quantity: asNum(m['quantity']).toDouble(),
        minQty: asNum(m['min_quantity']).toDouble(),
        purchasePrice: asNum(m['purchase_price']).toDouble(),
        publicPrice: asNum(m['price_public']).toDouble(),
        avgCost: asNum(m['avg_cost']).toDouble(),
        active: asBool(m['is_active'] ?? 1),
        trackBatches: asBool(m['track_batches'] ?? 1),
      );
}

class Batch {
  final int id, productId;
  final String number, productName;
  final DateTime? expiry;
  final double quantity, cost;
  Batch({
    required this.id,
    required this.productId,
    this.number = '',
    this.productName = '',
    this.expiry,
    this.quantity = 0,
    this.cost = 0,
  });
  int daysLeft(DateTime today) =>
      expiry == null ? 9999 : daysBetween(today, expiry!);
  bool isExpired(DateTime today) => daysLeft(today) < 0;
  double get value => quantity * cost;

  factory Batch.fromMap(Map<String, dynamic> m) => Batch(
        id: asInt(m['id']),
        productId: asInt(m['product_id']),
        number: (m['batch_number'] ?? '').toString(),
        productName: (m['product_name'] ?? '').toString(),
        expiry: asDate(m['expiry_date']),
        quantity: asNum(m['quantity']).toDouble(),
        cost: asNum(m['avg_cost'], 0) > 0
            ? asNum(m['avg_cost']).toDouble()
            : asNum(m['purchase_price']).toDouble(),
      );
}

class DayPoint {
  final DateTime day;
  final double sales, profit, incoming, outgoing, collections;
  final int count;
  DayPoint(this.day,
      {this.sales = 0,
      this.profit = 0,
      this.incoming = 0,
      this.outgoing = 0,
      this.collections = 0,
      this.count = 0});
}

class NamedValue {
  final String label;
  final double value;
  final double extra;
  final String hint;
  NamedValue(this.label, this.value, {this.extra = 0, this.hint = ''});
}

class Overview {
  final double treasury, todaySales, todayProfit, todayPaid;
  final int todayCount;
  final double monthSales, monthProfit, monthPurchases;
  final int monthCount;
  final double receivables, payables;
  final double overdueAmount, dueTodayAmount, dueWeekAmount;
  final int overdueCount, dueTodayCount;
  final int products, lowStock, outOfStock, customers, suppliers;
  final int expiringSoon, expired;
  final double stockValue;
  final List<DayPoint> trend;
  final List<NamedValue> topProducts;
  final List<NamedValue> topCustomers;
  final List<Invoice> urgent;
  final List<Txn> recent;
  final DateTime generated;

  Overview({
    this.treasury = 0,
    this.todaySales = 0,
    this.todayProfit = 0,
    this.todayPaid = 0,
    this.todayCount = 0,
    this.monthSales = 0,
    this.monthProfit = 0,
    this.monthPurchases = 0,
    this.monthCount = 0,
    this.receivables = 0,
    this.payables = 0,
    this.overdueAmount = 0,
    this.dueTodayAmount = 0,
    this.dueWeekAmount = 0,
    this.overdueCount = 0,
    this.dueTodayCount = 0,
    this.products = 0,
    this.lowStock = 0,
    this.outOfStock = 0,
    this.customers = 0,
    this.suppliers = 0,
    this.expiringSoon = 0,
    this.expired = 0,
    this.stockValue = 0,
    this.trend = const [],
    this.topProducts = const [],
    this.topCustomers = const [],
    this.urgent = const [],
    this.recent = const [],
    DateTime? generated,
  }) : generated = generated ?? DateTime.now();
}

class Page<T> {
  final List<T> items;
  final int total, page, perPage;
  final Map<String, double> sums;
  Page(this.items, this.total, this.page, this.perPage, {this.sums = const {}});
  int get pages => total <= 0 ? 1 : ((total + perPage - 1) ~/ perPage);
}

class InvoiceQuery {
  String search = '';
  String status = 'all'; // all|unpaid|paid|partial|pending
  String due = 'all'; // all|overdue|today|tomorrow|week|month|nodate
  String sort = 'date';
  bool desc = true;
  int? customerId;
  int page = 1;
  int perPage = 25;
  DateTime? from, to;

  Map<String, dynamic> toJson() => {
        'search': search, 'status': status, 'due': due, 'sort': sort,
        'desc': desc, 'customerId': customerId, 'perPage': perPage,
        'from': from?.toIso8601String(), 'to': to?.toIso8601String(),
      };

  void fromJson(Map<String, dynamic> j) {
    search = (j['search'] ?? '').toString();
    status = (j['status'] ?? 'all').toString();
    due = (j['due'] ?? 'all').toString();
    sort = (j['sort'] ?? 'date').toString();
    desc = j['desc'] != false;
    customerId = j['customerId'] == null ? null : asInt(j['customerId']);
    perPage = asInt(j['perPage'], 25);
    from = asDate(j['from']);
    to = asDate(j['to']);
    page = 1;
  }

  InvoiceQuery copy() => InvoiceQuery()..fromJson(toJson());
  bool get isFiltered =>
      search.isNotEmpty || status != 'all' || due != 'all' ||
      customerId != null || from != null || to != null;
}

class ProductQuery {
  String search = '';
  String stock = 'all'; // all|low|out|good
  String sort = 'name';
  bool desc = false;
  int page = 1;
  int perPage = 25;
}

class ReportQuery {
  String preset = 'month';
  DateTime? from, to;
  String metric = 'sales'; // sales|profit|collections|expense|purchases
  String group = 'day'; // day|week|month
  String chart = 'area'; // area|line|bars
  bool compare = true;
  bool overlayProfit = true;
  double smoothing = 0.32;
  double gridDensity = 4;
  int? customerId;

  (DateTime, DateTime) resolve() {
    final now = DateTime.now();
    final t = DateTime(now.year, now.month, now.day);
    switch (preset) {
      case 'today':
        return (t, t);
      case 'week':
        return (t.subtract(const Duration(days: 6)), t);
      case 'month':
        return (t.subtract(const Duration(days: 29)), t);
      case 'quarter':
        return (t.subtract(const Duration(days: 89)), t);
      case 'year':
        return (DateTime(t.year, 1, 1), t);
      default:
        final f = from ?? t.subtract(const Duration(days: 29));
        final e = to ?? t;
        return f.isAfter(e) ? (e, f) : (f, e);
    }
  }
}

class ReportData {
  final List<DayPoint> points;
  final List<DayPoint> previous;
  final List<NamedValue> breakdown;
  final List<NamedValue> topProducts;
  final List<NamedValue> topCustomers;
  final double total, profit, collections, expense, purchases;
  final int invoiceCount;
  final double prevTotal;
  ReportData({
    this.points = const [],
    this.previous = const [],
    this.breakdown = const [],
    this.topProducts = const [],
    this.topCustomers = const [],
    this.total = 0,
    this.profit = 0,
    this.collections = 0,
    this.expense = 0,
    this.purchases = 0,
    this.invoiceCount = 0,
    this.prevTotal = 0,
  });
}