import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/pdf_print.dart';
import '../core/report_calc.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

const _periods = [
  'اليوم',
  'أمس',
  'آخر 7 أيام',
  'آخر 30 يوماً',
  'الشهر الحالي',
  'الشهر الماضي',
  'السنة الحالية',
  'مخصص',
];

(String, String)? periodRange(String p) {
  final t = DateTime.now();
  String add(int d) => dateStr(t.add(Duration(days: d)));
  switch (p) {
    case 'اليوم':
      return (dateStr(t), dateStr(t));
    case 'أمس':
      return (add(-1), add(-1));
    case 'آخر 7 أيام':
      return (add(-6), dateStr(t));
    case 'آخر 30 يوماً':
      return (add(-29), dateStr(t));
    case 'الشهر الحالي':
      return (dateStr(DateTime(t.year, t.month, 1)), dateStr(t));
    case 'الشهر الماضي':
      return (dateStr(DateTime(t.year, t.month - 1, 1)), dateStr(DateTime(t.year, t.month, 0)));
    case 'السنة الحالية':
      return ('${t.year}-01-01', dateStr(t));
    default:
      return null;
  }
}

enum CT { text, money, qty, integer, date, pct }

class Col {
  const Col(this.key, this.label, {this.type = CT.text, this.bold = false, this.color});
  final String key;
  final String label;
  final CT type;
  final bool bold;
  final Color? Function(RMap r)? color;
  bool get numeric => type == CT.money || type == CT.qty || type == CT.integer || type == CT.pct;
}

class TabDef {
  TabDef({
    required this.id,
    required this.label,
    required this.title,
    required this.subtitle,
    required this.cols,
    required this.rows,
    required this.totals,
    this.summary,
  });
  final String id;
  final String label;
  final String title;
  final String subtitle;
  final List<Col> cols;
  final List<RMap> rows;
  final List<List<String>> Function(List<RMap> rows, bool filtered) totals;
  final List<(String, String, Color)> Function(List<RMap> rows, bool filtered)? summary;
}

String fmt(dynamic v, CT t) {
  if (v == null || (v is String && v.isEmpty)) return '—';
  switch (t) {
    case CT.money:
      return money(v);
    case CT.qty:
      return qty(v);
    case CT.integer:
      return intStr(v);
    case CT.pct:
      return '${n(v).toStringAsFixed(1)}%';
    default:
      return v.toString();
  }
}

Color payColor(dynamic p) => p == payCredit ? Tone.amber : (p == payBank ? Tone.blue : Tone.green);
Color signColor(double v) => v < 0 ? Tone.red : Tone.green;

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  String scope = '';
  String period = 'آخر 30 يوماً';
  late String from;
  late String to;
  Report? r;
  bool loading = false;
  bool _busy = false;
  String error = '';
  String status = '';
  String tab = 'allsales';
  String search = '';
  String payFilter = 'الكل';
  final Map<String, (String, int)> sorts = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    scope = '${AppScope.read(context).wid}';
    final p = periodRange(period)!;
    from = p.$1;
    to = p.$2;
    Future.microtask(load);
    // تحديث تلقائي صامت كل 15 ثانية، والفترات النسبية تتقدّم مع اليوم
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      final x = periodRange(period);
      if (x != null && (x.$1 != from || x.$2 != to)) {
        from = x.$1;
        to = x.$2;
      }
      load(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> load({bool silent = false}) async {
    if (_busy) return;
    _busy = true;
    if (!silent && mounted) setState(() => loading = true);
    try {
      final raw = asMap(await api('reportData', {'scope': scope, 'from': from, 'to': to}));
      final now = DateTime.now();
      if (mounted) {
        setState(() {
          r = Report(raw);
          error = '';
          status = 'آخر تحديث: ${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (silent) {
            status = 'تعذّر التحديث التلقائي — ستُعاد المحاولة';
          } else {
            error = e.toString();
          }
        });
      }
    } finally {
      _busy = false;
      if (mounted && !silent) setState(() => loading = false);
    }
  }

  void _choosePeriod(String p) {
    setState(() {
      period = p;
      final x = periodRange(p);
      if (x != null) {
        from = x.$1;
        to = x.$2;
      }
    });
    load();
  }

  void _editDate(int which, String v) {
    setState(() {
      period = 'مخصص';
      if (which == 0) {
        from = v;
      } else {
        to = v;
      }
    });
    load();
  }

  // ═══ التبويبات ═══
  List<TabDef> _tabs(Report R) {
    final today = todayStr();
    double sum(List<RMap> rows, String k) => rows.fold(0.0, (a, x) => a + n(x[k]));

    // 1) كل المبيعات — صف لكل منتج
    final invs = payFilter == 'الكل' ? R.allInvoices : R.allInvoices.where((i) => i['pay'] == payFilter).toList();
    final allRows = <RMap>[];
    for (final inv in invs) {
      var items = asList(inv['items']);
      if (items.isEmpty) {
        items = [
          {
            'name': '—',
            'quantity': null,
            'unit': '',
            'price': null,
            'total': 0,
            '_buy_price': 0,
            '_buy_total': 0,
            '_profit': 0,
          },
        ];
      }
      final invNet = n(inv['total']) - n(inv['discount']);
      final invRev = items.fold(0.0, (a, it) => a + n(it['quantity']) * n(it['price']));
      final double invRem = inv['pay'] == payCredit
          ? (inv['remaining'] == null ? invNet : (n(inv['remaining']) < 0 ? 0 : n(inv['remaining'])))
          : 0;
      for (final it in items) {
        final line = n(it['quantity']) * n(it['price']);
        allRows.add({
          '_inv': inv['key'],
          '_inv_net': invNet,
          '_inv_rem': invRem,
          '_inv_pay': inv['pay'],
          'net_line': line - (invRev != 0 ? n(inv['discount']) * line / invRev : n(inv['discount']) / items.length),
          'date': inv['date'],
          'invoice_no': inv['invoice_no'],
          'customer': txt(inv['customer']).isEmpty ? '—' : inv['customer'],
          'product': it['name'],
          'quantity': it['quantity'],
          'unit': it['unit'],
          'price': it['price'],
          'sell_total': line,
          'buy_price': it['_buy_price'],
          'buy_total': it['_buy_total'],
          'profit': it['_profit'],
          'pay': inv['pay'],
          'notes': txt(inv['notes']).isNotEmpty ? inv['notes'] : (inv['archived'] == true ? 'مؤرشفة' : ''),
        });
      }
    }

    /// إجماليات «كل المبيعات» — الفاتورة تُحسب مرة واحدة مهما تعددت أصنافها
    Map<String, double> salesTotals(List<RMap> rows, bool filtered) {
      final m = <dynamic, (double, double, dynamic)>{};
      for (final x in rows) {
        m[x['_inv']] = (n(x['_inv_net']), n(x['_inv_rem']), x['_inv_pay']);
      }
      final list = m.values.toList();
      final sales = sum(rows, 'net_line'), buy = sum(rows, 'buy_total'), profit = sum(rows, 'profit');
      final exp = !filtered && payFilter == 'الكل' ? R.totalExpenses : 0.0;
      final credit = list.where((i) => i.$3 == payCredit).toList();
      final cash = list.where((i) => i.$3 == payCash).fold(0.0, (a, i) => a + i.$1);
      final bank = list.where((i) => i.$3 == payBank).fold(0.0, (a, i) => a + i.$1);
      final creditPaid = credit.fold(0.0, (a, i) => a + (i.$1 - i.$2 < 0 ? 0 : i.$1 - i.$2));
      final rem = credit.fold(0.0, (a, i) => a + i.$2);
      return {
        'sales': sales,
        'buy': buy,
        'profit': profit,
        'exp': exp,
        'net': profit - exp,
        'count': list.length.toDouble(),
        'cash': cash,
        'bank': bank,
        'creditPaid': creditPaid,
        'paid': cash + bank + creditPaid,
        'rem': rem,
        'deferred': credit.fold(0.0, (a, i) => a + i.$1),
        'pending': credit.where((i) => i.$2 > 0).length.toDouble(),
      };
    }

    Map<String, double> moveTotals(List<RMap> rows) {
      double t(String k) => rows.where((x) => x['type'] == k).fold(0.0, (a, x) => a + n(x['total']));
      final cash = t(payCash), bank = t(payBank), credit = t(payCredit);
      return {
        'cash': cash,
        'bank': bank,
        'credit': credit,
        'all': cash + bank + credit,
        'customers': rows.map((x) => x['customer']).toSet().length.toDouble(),
      };
    }

    return [
      TabDef(
        id: 'allsales',
        label: 'كل المبيعات',
        title: 'كل المبيعات',
        subtitle: 'سجل الفواتير الكامل',
        cols: [
          const Col('date', 'التاريخ', type: CT.date),
          const Col('invoice_no', 'الفاتورة'),
          const Col('customer', 'العميل'),
          const Col('product', 'المنتج', bold: true),
          Col('quantity', 'الكمية', type: CT.qty, bold: true, color: (_) => Tone.blue),
          const Col('unit', 'الوحدة'),
          const Col('price', 'سعر البيع', type: CT.money),
          const Col('sell_total', 'إجمالي البيع', type: CT.money, bold: true),
          const Col('buy_price', 'سعر الشراء', type: CT.money),
          const Col('buy_total', 'إجمالي الشراء', type: CT.money),
          Col('profit', 'الربح', type: CT.money, color: (x) => signColor(n(x['profit']))),
          Col('pay', 'وسيلة الدفع', bold: true, color: (x) => payColor(x['pay'])),
          const Col('notes', 'ملاحظة'),
        ],
        rows: allRows,
        summary: (rows, f) {
          final t = salesTotals(rows, f);
          return [
            ('إجمالي المبيعات', money(t['sales']), Gold.c800),
            ('إجمالي الشراء', money(t['buy']), Tone.amber),
            ('إجمالي المصاريف', money(t['exp']), Tone.red),
            ('صافي الربح', money(t['net']), signColor(t['net']!)),
            ('إجمالي المدفوع', money(t['paid']), Tone.green),
            ('عدد الفواتير', intStr(t['count']), Tone.blue),
            ('فواتير معلقة', '${intStr(t['pending'])} (${money(t['rem'])})', Tone.amber),
          ];
        },
        totals: (rows, f) {
          final t = salesTotals(rows, f);
          return [
            ['نوع الدفع', payFilter],
            ['عدد الفواتير', intStr(t['count'])],
            ['إجمالي المبيعات', money(t['sales'])],
            ['إجمالي الشراء', money(t['buy'])],
            ['إجمالي المصاريف', money(t['exp'])],
            ['صافي الربح', money(t['net'])],
            ['مدفوع كاش', money(t['cash'])],
            ['بنكي', money(t['bank'])],
            ['سداد آجل', money(t['creditPaid'])],
            ['إجمالي المدفوع', money(t['paid'])],
            ['فواتير آجلة', money(t['deferred'])],
            ['الباقي على العملاء', money(t['rem'])],
          ];
        },
      ),
      TabDef(
        id: 'daily_report',
        label: 'التقرير اليومي الشامل',
        title: 'التقرير اليومي الشامل',
        subtitle: 'مبيعات وأرباح ومصاريف يومية',
        cols: [
          Col('date', 'التاريخ', type: CT.date, color: (x) => x['date'] == today ? Gold.c700 : null),
          const Col('sales', 'المبيعات', type: CT.money),
          const Col('count', 'الفواتير', type: CT.integer),
          const Col('profit', 'الربح', type: CT.money),
          Col('expenses', 'المصاريف', type: CT.money, color: (_) => Tone.red),
          Col('net', 'صافي اليوم', type: CT.money, bold: true, color: (x) => signColor(n(x['net']))),
        ],
        rows: R.dailyReport,
        totals: (rows, f) => [
          ['إجمالي المبيعات', money(sum(rows, 'sales'))],
          ['عدد الفواتير', intStr(sum(rows, 'count'))],
          ['الربح', money(sum(rows, 'profit'))],
          ['إجمالي المصاريف', money(sum(rows, 'expenses'))],
          ['صافي بعد المصاريف', money(sum(rows, 'net'))],
        ],
      ),
      TabDef(
        id: 'daily',
        label: 'المبيعات اليومية',
        title: 'المبيعات اليومية',
        subtitle: 'مبيعات يومية مجمّعة',
        cols: [
          Col('date', 'التاريخ', type: CT.date, color: (x) => x['date'] == today ? Gold.c700 : null),
          Col('total', 'إجمالي المبيعات', type: CT.money, color: (x) => x['date'] == today ? Gold.c700 : null),
          Col('note', 'ملاحظة', bold: true, color: (_) => Gold.c700),
        ],
        rows: [
          for (final d in R.dailySales) {...d, 'note': d['date'] == today ? 'اليوم' : ''},
        ],
        totals: (rows, f) => [
          ['إجمالي المبيعات', money(sum(rows, 'total'))],
          ['عدد الأيام', intStr(rows.length)],
        ],
      ),
      TabDef(
        id: 'customers_moves',
        label: 'حركة العملاء',
        title: 'حركة العملاء',
        subtitle: 'مجمّع حسب العميل ونوع الدفع',
        cols: [
          const Col('customer', 'اسم العميل', bold: true),
          const Col('phone', 'الجوال'),
          Col('type', 'نوع الدفع', bold: true, color: (x) => payColor(x['type'])),
          const Col('count', 'عدد العمليات', type: CT.integer),
          Col('total', 'الإجمالي', type: CT.money, bold: true, color: (x) => payColor(x['type'])),
        ],
        rows: R.custMovement,
        summary: (rows, f) {
          final t = moveTotals(rows);
          return [
            ('عدد العملاء', intStr(t['customers']), Gold.c800),
            ('مدفوع كاش', money(t['cash']), Tone.green),
            ('بنكي', money(t['bank']), Tone.blue),
            ('إجمالي المدفوع', money(t['cash']! + t['bank']!), Tone.green),
            ('آجل (متبقي)', money(t['credit']), Tone.red),
            ('الإجمالي المعروض', money(t['all']), Gold.c800),
          ];
        },
        totals: (rows, f) {
          final t = moveTotals(rows);
          return [
            ['عدد العملاء', intStr(t['customers'])],
            ['مدفوع كاش', money(t['cash'])],
            ['بنكي', money(t['bank'])],
            ['إجمالي المدفوع', money(t['cash']! + t['bank']!)],
            ['آجل (متبقي)', money(t['credit'])],
            ['الإجمالي المعروض', money(t['all'])],
          ];
        },
      ),
      TabDef(
        id: 'products',
        label: 'أكثر المنتجات مبيعاً',
        title: 'كل المنتجات المباعة',
        subtitle: 'ترتيب حسب الكمية المباعة',
        cols: [
          const Col('rank', '#', type: CT.integer),
          const Col('name', 'المنتج', bold: true),
          const Col('unit', 'الوحدة'),
          Col('qty', 'الكمية المباعة', type: CT.qty, bold: true, color: (_) => Tone.blue),
          const Col('revenue', 'الإيرادات', type: CT.money),
          Col('profit', 'الربح', type: CT.money, color: (x) => signColor(n(x['profit']))),
        ],
        rows: [
          for (var i = 0; i < R.productsSold.length; i++) {...R.productsSold[i], 'rank': i + 1},
        ],
        totals: (rows, f) => [
          ['عدد الأصناف', intStr(rows.length)],
          ['إجمالي الإيرادات', money(sum(rows, 'revenue'))],
          ['إجمالي الربح', money(sum(rows, 'profit'))],
        ],
      ),
      TabDef(
        id: 'top_customers',
        label: 'أكثر العملاء شراءً',
        title: 'أكثر العملاء شراءً',
        subtitle: 'ترتيب حسب إجمالي الشراء',
        cols: const [
          Col('name', 'العميل', bold: true),
          Col('phone', 'الجوال'),
          Col('count', 'عدد الفواتير', type: CT.integer),
          Col('total', 'إجمالي الشراء', type: CT.money, bold: true),
        ],
        rows: R.topCustomers,
        totals: (rows, f) => [
          ['عدد العملاء', intStr(rows.length)],
          ['عدد الفواتير', intStr(sum(rows, 'count'))],
          ['إجمالي الشراء', money(sum(rows, 'total'))],
        ],
      ),
      TabDef(
        id: 'expenses',
        label: 'المصاريف التشغيلية',
        title: 'المصاريف التشغيلية',
        subtitle: 'تفاصيل جميع المصروفات',
        cols: [
          const Col('date', 'التاريخ', type: CT.date),
          const Col('description', 'الوصف', bold: true),
          const Col('category', 'التصنيف'),
          Col('amount', 'المبلغ', type: CT.money, bold: true, color: (_) => Tone.red),
          const Col('payment_method', 'وسيلة الدفع'),
          const Col('warehouse', 'المستودع'),
          const Col('notes', 'ملاحظات'),
        ],
        rows: R.expenses,
        totals: (rows, f) => [
          ['عدد القيود', intStr(rows.length)],
          ['إجمالي المصاريف', money(sum(rows, 'amount'))],
          if (!f) ['إجمالي المبيعات', money(R.totalRevenue)],
          if (!f) ['صافي بعد المصاريف', money(R.netProfitAfter)],
        ],
      ),
      TabDef(
        id: 'exp_cat',
        label: 'مصاريف حسب التصنيف',
        title: 'مصاريف حسب التصنيف',
        subtitle: 'إجمالي كل تصنيف ونسبته',
        cols: [
          const Col('category', 'التصنيف', bold: true),
          Col('amount', 'إجمالي المبلغ', type: CT.money, bold: true, color: (_) => Tone.red),
          const Col('pct', 'النسبة %', type: CT.pct),
        ],
        rows: [
          for (final c in R.expensesByCat)
            {...c, 'pct': R.totalExpenses != 0 ? n(c['amount']) / R.totalExpenses * 100 : 0.0},
        ],
        totals: (rows, f) => [
          ['إجمالي المصاريف', money(sum(rows, 'amount'))],
        ],
      ),
      TabDef(
        id: 'low_stock',
        label: 'مخزون منخفض',
        title: 'مخزون منخفض',
        subtitle: 'المنتجات التي كميتها $lowStockLimit أو أقل',
        cols: [
          const Col('name', 'المنتج', bold: true),
          const Col('warehouse', 'المستودع'),
          Col(
            'quantity',
            'الكمية المتبقية',
            type: CT.qty,
            bold: true,
            color: (x) => n(x['quantity']) <= 0 ? Tone.red : Tone.amber,
          ),
          const Col('unit', 'الوحدة'),
          const Col('price', 'سعر الشراء', type: CT.money),
          Col('status', 'الحالة', bold: true, color: (x) => n(x['quantity']) <= 0 ? Tone.red : Tone.amber),
        ],
        rows: [
          for (final p in R.lowStock)
            {...p, 'status': n(p['quantity']) <= 0 ? 'نفد' : (n(p['quantity']) <= 2 ? 'منخفض جداً' : 'منخفض')},
        ],
        totals: (rows, f) => [
          ['عدد الأصناف', intStr(rows.length)],
          ['قيمة المعروض', money(rows.fold(0.0, (a, p) => a + n(p['price']) * n(p['quantity'])))],
        ],
      ),
    ];
  }

  List<RMap> _visible(TabDef t) {
    final needle = search.trim().toLowerCase();
    var rows = t.rows;
    if (needle.isNotEmpty) {
      rows = rows.where((x) => t.cols.any((c) => fmt(x[c.key], c.type).toLowerCase().contains(needle))).toList();
    }
    final s = sorts[t.id];
    if (s != null) {
      final col = t.cols.firstWhere((c) => c.key == s.$1, orElse: () => t.cols.first);
      rows = [...rows]
        ..sort((a, b) {
          final r = col.numeric ? n(a[s.$1]).compareTo(n(b[s.$1])) : txt(a[s.$1]).compareTo(txt(b[s.$1]));
          return r * s.$2;
        });
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final R = r;
    final scopeName = scope == 'ALL' ? 'كل المستودعات' : txt(app.warehouseById(int.tryParse(scope))?['name']);
    final subtitle = '$scopeName · من $from إلى $to';

    final children = <Widget>[
      PageHeader(
        title: 'التقارير',
        subtitle: status.isEmpty ? 'صافي المبيعات والربح بعد المرتجعات والمصاريف' : status,
        icon: Icons.bar_chart,
      ),
      Panel(
        child: FormRow(
          minWidth: 170,
          children: [
            Pick(
              label: 'المستودع',
              value: scope,
              items: ['ALL', for (final w in app.warehouses) '${w['id']}'],
              labels: {'ALL': 'كل المستودعات', for (final w in app.warehouses) '${w['id']}': txt(w['name'])},
              onChanged: (v) {
                setState(() => scope = v);
                load();
              },
            ),
            Pick(label: 'الفترة', value: period, items: _periods, onChanged: _choosePeriod),
            DateField(label: 'من', value: from, onChanged: (v) => _editDate(0, v)),
            DateField(label: 'إلى', value: to, onChanged: (v) => _editDate(1, v)),
            FilledButton.icon(
              onPressed: loading ? null : () => load(),
              icon: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.refresh),
              label: const Text('تحديث'),
            ),
          ],
        ),
      ),
      ErrorBox(error, onRetry: load),
    ];

    if (R == null) {
      if (error.isEmpty) children.add(const LoadingView());
      return PageBody(children: children);
    }

    children.add(
      StatGrid(
        maxColumns: 4,
        minTileWidth: 190,
        children: [
          StatCard(
            label: 'إجمالي المبيعات',
            value: money(R.totalRevenue),
            hint: 'الخصومات: ${money(R.totalDiscount)}',
            icon: Icons.payments_outlined,
          ),
          StatCard(
            label: 'ربح المبيعات',
            value: money(R.totalProfit),
            hint: 'هامش الربح: ${pct(R.totalProfit, R.totalRevenue)}',
            icon: Icons.trending_up,
            color: signColor(R.totalProfit),
          ),
          StatCard(
            label: 'إجمالي المصاريف',
            value: money(R.totalExpenses),
            hint: '${pct(R.totalExpenses, R.totalRevenue)} من المبيعات',
            icon: Icons.money_off,
            color: Tone.red,
          ),
          StatCard(
            label: 'صافي بعد المصاريف',
            value: money(R.netProfitAfter),
            hint: 'هامش صافي: ${pct(R.netProfitAfter, R.totalRevenue)}',
            icon: Icons.account_balance_outlined,
            color: R.netProfitAfter >= 0 ? Tone.violet : Tone.red,
          ),
          StatCard(
            label: 'عدد الفواتير',
            value: intStr(R.salesCount),
            hint: 'متوسط الفاتورة: ${money(R.salesCount == 0 ? 0 : R.totalRevenue / R.salesCount)}',
            icon: Icons.receipt_outlined,
            color: Tone.blue,
          ),
          StatCard(
            label: 'فواتير معلقة',
            value: money(R.pendingAmount),
            hint: '${R.pendingCount} فاتورة غير مسدَّدة',
            icon: Icons.hourglass_bottom,
            color: Tone.amber,
          ),
          StatCard(
            label: 'قيمة المخزون',
            value: money(R.stockValue),
            hint: '${R.productsCount} صنف · ${qty(R.totalItems)} قطعة',
            icon: Icons.inventory_2_outlined,
            color: Tone.cyan,
          ),
        ],
      ),
    );

    final tabs = _tabs(R);
    final current = tabs.firstWhere((t) => t.id == tab, orElse: () => tabs.first);
    final rows = _visible(current);
    final filtered = search.trim().isNotEmpty;
    final totals = current.totals(rows, filtered);
    final summary = current.summary?.call(rows, filtered);
    final sort = sorts[current.id];
    final shown = rows.length > 500 ? rows.sublist(0, 500) : rows;

    children.add(
      SizedBox(
        height: 46,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final t in tabs)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  label: Text(t.label),
                  selected: t.id == current.id,
                  selectedColor: Gold.c100,
                  onSelected: (_) => setState(() => tab = t.id),
                ),
              ),
          ],
        ),
      ),
    );
    children.add(const SizedBox(height: 10));

    children.add(
      Panel(
        title: current.title,
        actions: [
          OutlinedButton.icon(
            onPressed: rows.isEmpty
                ? null
                : () => printTable(
                    title: current.title,
                    subtitle: '$subtitle${filtered ? ' · بحث: ${search.trim()}' : ''}',
                    headers: [for (final c in current.cols) c.label],
                    rows: [
                      for (final x in rows) [for (final c in current.cols) fmt(x[c.key], c.type)],
                    ],
                    totals: totals,
                  ),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('PDF'),
          ),
          OutlinedButton.icon(
            onPressed: rows.isEmpty
                ? null
                : () => copyTable(
                    context,
                    [for (final c in current.cols) c.label],
                    [
                      for (final x in rows)
                        [for (final c in current.cols) c.numeric ? (x[c.key] ?? '') : fmt(x[c.key], c.type)],
                    ],
                  ),
            icon: const Icon(Icons.table_view_outlined),
            label: const Text('نسخ للإكسل'),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(current.subtitle, style: const TextStyle(fontSize: 12, color: Tone.muted)),
            const SizedBox(height: 10),
            FormRow(
              minWidth: 220,
              children: [
                TextField(
                  decoration: const InputDecoration(hintText: 'بحث في الجدول', prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => setState(() => search = v),
                ),
                if (current.id == 'allsales')
                  Pick(
                    label: 'نوع الدفع',
                    value: payFilter,
                    items: const ['الكل', payCash, payBank, payCredit],
                    onChanged: (v) => setState(() => payFilter = v),
                  ),
              ],
            ),
            if (summary != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in summary)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Gold.c50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Gold.c100),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(s.$1, style: const TextStyle(fontSize: 11, color: Tone.muted)),
                          Text(
                            s.$2,
                            style: TextStyle(fontWeight: FontWeight.w800, color: s.$3),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            if (rows.isEmpty)
              const EmptyView()
            else
              LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: box.maxWidth),
                    child: DataTable(
                      border: const TableBorder(horizontalInside: BorderSide(color: Ui.border)),
                      sortColumnIndex: sort == null ? null : current.cols.indexWhere((c) => c.key == sort.$1),
                      sortAscending: sort == null || sort.$2 == 1,
                      columns: [
                        for (final c in current.cols)
                          DataColumn(
                            label: Text(c.label),
                            numeric: c.numeric,
                            onSort: (i, asc) => setState(() {
                              final cur = sorts[current.id];
                              sorts[current.id] = (c.key, cur != null && cur.$1 == c.key && cur.$2 == 1 ? -1 : 1);
                            }),
                          ),
                      ],
                      rows: [
                        for (var i = 0; i < shown.length; i++)
                          DataRow(
                            cells: [
                              for (final c in current.cols)
                                DataCell(
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 260),
                                    child: Text(
                                      fmt(shown[i][c.key], c.type),
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: c.bold ? FontWeight.w700 : null,
                                        color: c.color?.call(shown[i]),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            if (rows.length > 500)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'يُعرض أول 500 صف من ${intStr(rows.length)} — الطباعة والنسخ تشمل الكل',
                  style: const TextStyle(fontSize: 12, color: Tone.amber),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in totals)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Gold.c300),
                    ),
                    child: Text(
                      '${t[0]}: ${t[1]}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );

    return PageBody(onRefresh: load, children: children);
  }
}
