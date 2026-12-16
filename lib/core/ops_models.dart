import 'fmt.dart';
import 'models.dart';

class CashTxn {
  final int id;
  final DateTime? date;
  final String partyType, type, partyName, description, refType;
  final int? refId;
  final double amount, balanceAfter, partyBalanceAfter;
  final String userName;

  CashTxn({
    required this.id, this.date, this.partyType = 'general', this.type = '',
    this.partyName = '', this.description = '', this.refType = '', this.refId,
    this.amount = 0, this.balanceAfter = 0, this.partyBalanceAfter = 0,
    this.userName = '',
  });

  bool get incoming => amount > 0;
  String get label => Txn.labels[type] ?? type;
  String get partyLabel => const {
        'customer': 'عميل', 'supplier': 'مورد',
        'employee': 'موظف', 'general': 'عام',
      }[partyType] ?? partyType;

  factory CashTxn.fromMap(Map<String, dynamic> m) => CashTxn(
        id: asInt(m['id']),
        date: asDate(m['transaction_date']),
        partyType: (m['party_type'] ?? 'general').toString(),
        type: (m['transaction_type'] ?? '').toString(),
        partyName: (m['party_name'] ?? 'عام').toString(),
        description: (m['description'] ?? '').toString(),
        refType: (m['reference_type'] ?? '').toString(),
        refId: m['reference_id'] == null ? null : asInt(m['reference_id']),
        amount: asNum(m['amount']).toDouble(),
        balanceAfter: asNum(m['treasury_balance_after']).toDouble(),
        partyBalanceAfter: asNum(m['party_balance_after']).toDouble(),
        userName: (m['user_name'] ?? '').toString(),
      );
}

class DayBook {
  final DateTime day;
  final double opening, incoming, outgoing, closing;
  final double salesTotal, collectionsTotal, purchasesTotal, expensesTotal, returnsTotal;
  final int salesCount, purchasesCount;
  final List<CashTxn> txns;
  final Map<String, double> byParty;
  final List<NamedValue> byType;
  DayBook({
    required this.day, this.opening = 0, this.incoming = 0, this.outgoing = 0,
    this.closing = 0, this.salesTotal = 0, this.collectionsTotal = 0,
    this.purchasesTotal = 0, this.expensesTotal = 0, this.returnsTotal = 0,
    this.salesCount = 0, this.purchasesCount = 0,
    this.txns = const [], this.byParty = const {}, this.byType = const [],
  });
  double get net => incoming - outgoing;
}

class MonthBook {
  final int year, month;
  final double opening, incoming, outgoing, closing;
  final double prevIncoming, prevOutgoing;
  final double salesTotal, purchasesTotal, expensesTotal, collectionsTotal;
  final int salesCount, txnCount;
  final List<DayPoint> days;
  final List<NamedValue> byType;
  final Map<String, double> byParty;
  final List<CashTxn> txns;
  MonthBook({
    required this.year, required this.month,
    this.opening = 0, this.incoming = 0, this.outgoing = 0, this.closing = 0,
    this.prevIncoming = 0, this.prevOutgoing = 0,
    this.salesTotal = 0, this.purchasesTotal = 0,
    this.expensesTotal = 0, this.collectionsTotal = 0,
    this.salesCount = 0, this.txnCount = 0,
    this.days = const [], this.byType = const [],
    this.byParty = const {}, this.txns = const [],
  });
  double get net => incoming - outgoing;
  double get prevNet => prevIncoming - prevOutgoing;
  double get delta => prevNet.abs() < 0.01
      ? (net > 0 ? 100 : 0)
      : (net - prevNet) / prevNet.abs() * 100;
}

class Purchase {
  final int id;
  final String number, poNumber, status, paymentType;
  final DateTime? date, due;
  final int? supplierId;
  final String supplierName, supplierPhone;
  final double total, paid, remaining;
  final int itemCount;
  final double orderedQty, receivedQty;
  final bool received;

  Purchase({
    required this.id, this.number = '', this.poNumber = '',
    this.status = 'pending', this.paymentType = '', this.date, this.due,
    this.supplierId, this.supplierName = '—', this.supplierPhone = '',
    this.total = 0, this.paid = 0, this.remaining = 0, this.itemCount = 0,
    this.orderedQty = 0, this.receivedQty = 0, this.received = false,
  });

  double get receiveRatio =>
      orderedQty <= 0 ? 0 : (receivedQty / orderedQty).clamp(0.0, 1.0);
  bool get isPaid => remaining <= 0.009;
  bool get isCancelled => status == 'cancelled';

  String get statusLabel => const {
        'pending': '⏳ بانتظار الاستلام',
        'partially_received': '🟡 مستلمة جزئياً',
        'completed': '✅ مكتملة',
        'paid': '💰 مدفوعة',
        'cancelled': '❌ ملغاة',
        'draft': '📝 مسودة',
      }[status] ?? status;

  factory Purchase.fromMap(Map<String, dynamic> m) => Purchase(
        id: asInt(m['id']),
        number: (m['invoice_number'] ?? '—').toString(),
        poNumber: (m['po_number'] ?? '').toString(),
        status: (m['status'] ?? 'pending').toString(),
        paymentType: (m['payment_type'] ?? '').toString(),
        date: asDate(m['invoice_date']),
        due: asDate(m['due_date']),
        supplierId: m['supplier_id'] == null ? null : asInt(m['supplier_id']),
        supplierName: (m['supplier_name'] ?? '—').toString(),
        supplierPhone: (m['supplier_phone'] ?? '').toString(),
        total: asNum(m['total']).toDouble(),
        paid: asNum(m['paid']).toDouble(),
        remaining: asNum(m['remaining']).toDouble(),
        itemCount: asInt(m['item_count']),
        orderedQty: asNum(m['ordered_qty']).toDouble(),
        receivedQty: asNum(m['received_qty']).toDouble(),
        received: asBool(m['is_received']),
      );
}

class PurchaseLine {
  final String name, unit;
  final double ordered, received, price, total;
  PurchaseLine({
    this.name = '', this.unit = '', this.ordered = 0,
    this.received = 0, this.price = 0, this.total = 0,
  });
  double get pending => (ordered - received).clamp(0.0, double.infinity);
  factory PurchaseLine.fromMap(Map<String, dynamic> m) => PurchaseLine(
        name: (m['product_name'] ?? 'منتج محذوف').toString(),
        unit: (m['unit'] ?? '').toString(),
        ordered: asNum(m['quantity']).toDouble(),
        received: asNum(m['received_quantity']).toDouble(),
        price: asNum(m['unit_price']).toDouble(),
        total: asNum(m['total']).toDouble(),
      );
}

class PurchaseDetail {
  final Purchase purchase;
  final List<PurchaseLine> lines;
  final List<CashTxn> payments;
  final double subtotal, discount, tax, taxRate;
  final String notes;
  PurchaseDetail({
    required this.purchase, this.lines = const [], this.payments = const [],
    this.subtotal = 0, this.discount = 0, this.tax = 0, this.taxRate = 0,
    this.notes = '',
  });
}

class PurchaseQuery {
  String search = '';
  String status = 'all';
  String sort = 'date';
  bool desc = true;
  int? supplierId;
  int page = 1;
  int perPage = 25;
  bool get isFiltered => search.isNotEmpty || status != 'all' || supplierId != null;
}

class Employee {
  final int id;
  final String code, name, position, department, phone;
  final double salary, advances, earned, paidOut, balance, extras;
  final DateTime? hireDate, lastPaid;
  final bool active;
  Employee({
    required this.id, this.code = '', this.name = '', this.position = '',
    this.department = '', this.phone = '', this.salary = 0, this.advances = 0,
    this.earned = 0, this.paidOut = 0, this.balance = 0, this.extras = 0,
    this.hireDate, this.lastPaid, this.active = true,
  });
  double get netDue => balance;
  factory Employee.fromMap(Map<String, dynamic> m) => Employee(
        id: asInt(m['id']),
        code: (m['employee_id'] ?? '').toString(),
        name: (m['full_name'] ?? '—').toString(),
        position: (m['position'] ?? '').toString(),
        department: (m['department'] ?? '').toString(),
        phone: (m['phone'] ?? '').toString(),
        salary: asNum(m['salary']).toDouble(),
        advances: asNum(m['advances']).toDouble(),
        earned: asNum(m['earned']).toDouble(),
        paidOut: asNum(m['paid_out']).toDouble(),
        balance: asNum(m['balance']).toDouble(),
        extras: asNum(m['extras']).toDouble(),
        hireDate: asDate(m['hire_date']),
        lastPaid: asDate(m['last_salary_paid_date']),
        active: asBool(m['is_active'] ?? 1),
      );
}

class EmployeeDetail {
  final Employee employee;
  final List<CashTxn> txns;
  EmployeeDetail({required this.employee, this.txns = const []});
}

enum AlertKind { expiry, stock, overdue, credit }

class AlertItem {
  final AlertKind kind;
  final String title, subtitle, refType;
  final int? refId;
  final double value;
  final int days;
  final int severity; // 0info 1warn 2danger
  AlertItem({
    required this.kind, required this.title, this.subtitle = '',
    this.refType = '', this.refId, this.value = 0, this.days = 0,
    this.severity = 1,
  });
  String get kindLabel => const {
        AlertKind.expiry: 'صلاحية',
        AlertKind.stock: 'مخزون',
        AlertKind.overdue: 'متأخرات',
        AlertKind.credit: 'ائتمان',
      }[kind]!;
}