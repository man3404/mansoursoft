// أدوات التنسيق والقيم المشتركة (مطابقة لـ lib/client.ts في نسخة الويب)

const payCash = 'مدفوع كاش';
const payBank = 'بنكي';
const payCredit = 'آجل';
const payOptions = [payCash, payBank, payCredit];
const payLabel = {payCash: 'كاش', payBank: 'بنكي', payCredit: 'آجل'};

/// أي قيمة → رقم (النص والقيم الفارغة تصبح 0)
double n(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final x = double.tryParse(v.toString().trim());
  return x == null || x.isNaN || x.isInfinite ? 0 : x;
}

int toInt(dynamic v) => n(v).round();

String _group(String digits) =>
    digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');

/// 1,234.50
String money(dynamic v) {
  final x = n(v);
  final parts = x.abs().toStringAsFixed(2).split('.');
  final neg = x < 0 && parts.join() != '000';
  return '${neg ? '-' : ''}${_group(parts[0])}.${parts[1]}';
}

/// كمية بحد أقصى 3 خانات عشرية: 12 / 1.5 / 0.125
String qty(dynamic v) {
  final x = n(v);
  var str = x.abs().toStringAsFixed(3);
  if (str.contains('.')) {
    str = str.replaceAll(RegExp(r'0+$'), '');
    if (str.endsWith('.')) str = str.substring(0, str.length - 1);
  }
  final parts = str.split('.');
  final out =
      parts.length > 1 ? '${_group(parts[0])}.${parts[1]}' : _group(parts[0]);
  return x < 0 && out != '0' ? '-$out' : out;
}

String intStr(dynamic v) => _group(n(v).round().toString());

String pct(double part, double whole) =>
    whole == 0 ? '—' : '${(part / whole * 100).toStringAsFixed(1)}%';

String two(int x) => x.toString().padLeft(2, '0');

String dateStr(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

String todayStr() => dateStr(DateTime.now());

String monthStart() => '${todayStr().substring(0, 8)}01';

String daysAgo(int days) =>
    dateStr(DateTime.now().subtract(Duration(days: days)));

DateTime? parseDate(String? s) {
  if (s == null || s.length < 10) return null;
  return DateTime.tryParse(s.substring(0, 10));
}

bool isCredit(dynamic m) => m == 'آجل' || m == 'اجل';

String txt(dynamic v) => v == null ? '' : v.toString();

/// وسيلة الدفع (إحدى الثلاث) كما في display_payment
String payOf(Map<String, dynamic> inv) {
  final p = txt(inv['payment_method']).trim();
  if (p == 'آجل' || p == 'اجل') return payCredit;
  if (const ['بنكي', 'بنك', 'تحويل بنكي', 'شبكة', 'فيزا', 'بطاقة'].contains(p))
    return payBank;
  if (p.isEmpty && (inv['status'] == 'معلقة' || inv['status'] == 'آجل'))
    return payCredit;
  return payCash;
}

String payTypeOf(dynamic t) {
  final p = txt(t).trim();
  if (const ['بنكي', 'بنك', 'تحويل بنكي', 'شبكة', 'فيزا', 'بطاقة'].contains(p))
    return payBank;
  return payCash;
}

const arabicMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// رقم الفاتورة كرقم فقط: INV2-000013 ← 13
String invoiceNum(dynamic v) {
  final m = RegExp(r'(\d+)\s*$').firstMatch(txt(v));
  if (m == null) return txt(v);
  return int.tryParse(m.group(1)!)?.toString() ?? m.group(1)!;
}
