import 'package:intl/intl.dart';

const _months = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
];
const _monthsShort = [
  'ينا', 'فبر', 'مار', 'أبر', 'ماي', 'يون',
  'يول', 'أغس', 'سبت', 'أكت', 'نوف', 'ديس'
];

final _nf2 = NumberFormat('#,##0.00', 'en_US');
final _nf0 = NumberFormat('#,##0', 'en_US');

num asNum(dynamic v, [num def = 0]) {
  if (v == null) return def;
  if (v is num) return v;
  return num.tryParse(v.toString().trim()) ?? def;
}

int asInt(dynamic v, [int def = 0]) => asNum(v, def).toInt();

bool asBool(dynamic v) {
  if (v == null) return false;
  if (v is bool) return v;
  if (v is num) return v != 0;
  final s = v.toString().toLowerCase().trim();
  return s == '1' || s == 'true' || s == 'yes' || s == 'on';
}

/// يقبل DateTime أو نص SQLite ('YYYY-MM-DD HH:MM:SS') أو ISO ('...T...Z').
DateTime? asDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  var s = v.toString().trim();
  if (s.isEmpty || s == 'null') return null;
  if (s.endsWith('Z')) s = s.substring(0, s.length - 1);
  if (s.contains(' ') && !s.contains('T')) s = s.replaceFirst(' ', 'T');
  final d = DateTime.tryParse(s);
  if (d != null) return d;
  if (s.length >= 10) return DateTime.tryParse(s.substring(0, 10));
  return null;
}

String money(num v, {bool symbol = true}) =>
    '${_nf2.format(v)}${symbol ? ' ج.م' : ''}';

String money0(num v, {bool symbol = true}) =>
    '${_nf0.format(v)}${symbol ? ' ج.م' : ''}';

String compact(num v) {
  final a = v.abs();
  if (a >= 1e9) return '${(v / 1e9).toStringAsFixed(2)} مليار';
  if (a >= 1e6) return '${(v / 1e6).toStringAsFixed(2)} مليون';
  if (a >= 1e3) return '${(v / 1e3).toStringAsFixed(1)} ألف';
  return _nf0.format(v);
}

String qty(num v) {
  final d = v.toDouble();
  return d == d.roundToDouble() ? _nf0.format(d) : _nf2.format(d);
}

String iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String dateLong(DateTime? d) =>
    d == null ? '—' : '${d.day} ${_months[d.month - 1]} ${d.year}';

String dateShort(DateTime? d) =>
    d == null ? '—' : '${d.day} ${_monthsShort[d.month - 1]}';

String dateNum(DateTime? d) => d == null ? '—' : iso(d);

String timeOf(DateTime? d) => d == null
    ? ''
    : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String dateTimeShort(DateTime? d) =>
    d == null ? '—' : '${dateShort(d)} · ${timeOf(d)}';

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

int daysBetween(DateTime a, DateTime b) =>
    dayOnly(b).difference(dayOnly(a)).inDays;

/// وصف عربي لحالة الاستحقاق
String dueLabel(DateTime? due, num remaining, DateTime today) {
  if (remaining <= 0.009) return 'مسددة';
  if (due == null) return 'بدون استحقاق';
  final d = daysBetween(today, due);
  if (d < 0) return 'متأخر ${-d} يوم';
  if (d == 0) return 'مستحق اليوم';
  if (d == 1) return 'مستحق غداً';
  if (d <= 7) return 'خلال $d أيام';
  if (d <= 30) return 'خلال ${(d / 7).round()} أسبوع';
  return 'بعد ${d} يوم';
}

String plural(int n, String one, String two, String many) {
  if (n == 1) return one;
  if (n == 2) return two;
  return '$n $many';
}

String csvEscape(dynamic v) {
  final s = (v ?? '').toString();
  if (s.contains(',') || s.contains('"') || s.contains('\n')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

String toCsv(List<String> header, List<List<dynamic>> rows) {
  final b = StringBuffer();
  b.writeln(header.map(csvEscape).join(','));
  for (final r in rows) {
    b.writeln(r.map(csvEscape).join(','));
  }
  return b.toString();
}