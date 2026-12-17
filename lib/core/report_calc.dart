// حسابات التقارير — منقولة من lib/reportCalc.ts (ReportLoader._build في reports_page.py)
// الخادم يعيد البيانات الخام للفترة، وهنا تُحسب البطاقات والتبويبات بنفس القواعد.
import 'api.dart';
import 'format.dart';

const lowStockLimit = 5;

typedef RMap = Map<String, dynamic>;

class Report {
  Report(Map<String, dynamic> raw) {
    sales = asList(raw['invoices']);
    expenses = asList(raw['expenses']);
    final payments = asList(raw['payments']);
    final products = asList(raw['products']);

    // سعر الشراء: المحفوظ على البند ← سعر المنتج الحالي ← تقدير قديم (السعر ÷ 1.05)
    for (final p in products) {
      if (txt(p['name']).isNotEmpty) _costMap[txt(p['name']).trim()] = n(p['price']);
    }

    // ── إحصاءات المبيعات ──
    for (final s in sales) {
      totalRevenue += _net(s);
      totalDiscount += n(s['discount']);
      pendingAmount += _remaining(s);
      if (_remaining(s) > 0) pendingCount++;
      totalProfit += saleProfit(s);
      if (_isCredit(s)) totalDeferred += _net(s);
    }
    totalPaid = totalRevenue - pendingAmount < 0 ? 0 : totalRevenue - pendingAmount;
    salesCount = sales.length;

    // ── يومي ──
    final day = <String, Map<String, double>>{};
    Map<String, double> dget(String d) =>
        day.putIfAbsent(d, () => {'sales': 0, 'profit': 0, 'count': 0, 'expenses': 0});
    for (final s in sales) {
      final r = dget(txt(s['date']));
      r['sales'] = r['sales']! + _net(s);
      r['profit'] = r['profit']! + saleProfit(s);
      r['count'] = r['count']! + 1;
    }
    dailySales = [
      for (final e in day.entries)
        if (e.value['count']! > 0) {'date': e.key, 'total': e.value['sales']},
    ]..sort((a, b) => txt(b['date']).compareTo(txt(a['date'])));

    // ── المنتجات المباعة ──
    final prod = <String, RMap>{};
    for (final s in sales) {
      final pr = itemProfits(s);
      final items = asList(s['items']);
      for (var i = 0; i < items.length; i++) {
        final it = items[i];
        final k = txt(it['name']).isEmpty ? '—' : txt(it['name']);
        final r = prod.putIfAbsent(
          k,
          () => {'name': k, 'qty': 0.0, 'revenue': 0.0, 'profit': 0.0, 'unit': txt(it['unit'])},
        );
        r['qty'] = n(r['qty']) + n(it['quantity']);
        final t = n(it['total']);
        r['revenue'] = n(r['revenue']) + (t != 0 ? t : n(it['price']) * n(it['quantity']));
        r['profit'] = n(r['profit']) + (i < pr.length ? pr[i] : 0);
        if (txt(r['unit']).isEmpty && txt(it['unit']).isNotEmpty) r['unit'] = txt(it['unit']);
      }
    }
    productsSold = prod.values.toList()..sort((a, b) => n(b['qty']).compareTo(n(a['qty'])));

    // ── أكثر العملاء شراءً ──
    final cust = <String, RMap>{};
    for (final s in sales) {
      final k = txt(s['customer']).isEmpty ? '—' : txt(s['customer']);
      final r = cust.putIfAbsent(k, () => {'name': k, 'count': 0.0, 'total': 0.0, 'phone': ''});
      r['count'] = n(r['count']) + 1;
      r['total'] = n(r['total']) + _net(s);
      if (txt(s['phone']).isNotEmpty) r['phone'] = txt(s['phone']);
    }
    topCustomers = (cust.values.toList()..sort((a, b) => n(b['total']).compareTo(n(a['total'])))).take(10).toList();

    // ── كل الفواتير مع ربح وسعر شراء كل بند ──
    final sorted = [...sales]
      ..sort((a, b) {
        final c = txt(b['date']).compareTo(txt(a['date']));
        return c != 0 ? c : txt(b['invoice_no']).compareTo(txt(a['invoice_no']));
      });
    allInvoices = [
      for (final s in sorted)
        () {
          final pr = itemProfits(s);
          final items = asList(s['items']);
          return <String, dynamic>{
            ...s,
            'pay': payOf(s),
            '_profit': pr.isNotEmpty ? pr.fold(0.0, (a, b) => a + b) : saleProfit(s),
            'items': [
              for (var i = 0; i < items.length; i++)
                () {
                  final buy = itemCost(items[i]);
                  return <String, dynamic>{
                    ...items[i],
                    '_buy_price': buy,
                    '_buy_total': buy * n(items[i]['quantity']),
                    '_profit': i < pr.length ? pr[i] : 0.0,
                  };
                }(),
            ],
          };
        }(),
    ];

    // ── المصاريف ──
    for (final e in expenses) {
      totalExpenses += n(e['amount']);
      final r = dget(txt(e['date']));
      r['expenses'] = r['expenses']! + n(e['amount']);
    }
    dailyReport = [
      for (final e in day.entries)
        {
          'date': e.key,
          'sales': e.value['sales'],
          'profit': e.value['profit'],
          'count': e.value['count'],
          'expenses': e.value['expenses'],
          'net': e.value['profit']! - e.value['expenses']!,
        },
    ]..sort((a, b) => txt(b['date']).compareTo(txt(a['date'])));
    final cat = <String, double>{};
    for (final e in expenses) {
      final k = txt(e['category']).isEmpty ? 'أخرى' : txt(e['category']);
      cat[k] = (cat[k] ?? 0) + n(e['amount']);
    }
    expensesByCat = [
      for (final e in cat.entries) {'category': e.key, 'amount': e.value},
    ]..sort((a, b) => n(b['amount']).compareTo(n(a['amount'])));

    // ── المخزون (لقطة حالية) ──
    lowStock = products.where((p) => n(p['quantity']) <= lowStockLimit).toList()
      ..sort((a, b) => n(a['quantity']).compareTo(n(b['quantity'])));
    for (final p in products) {
      stockValue += n(p['price']) * n(p['quantity']);
      totalItems += n(p['quantity']);
    }
    productsCount = products.length;

    // ── حركة العملاء: مجمّعة حسب (العميل + نوع الدفع) ──
    final agg = <String, RMap>{};
    void add(dynamic customer, dynamic phone, String type, double amount) {
      if (amount <= 0) return;
      final c = txt(customer).isEmpty ? '—' : txt(customer);
      final r = agg.putIfAbsent(
        '$c|$type',
        () => {'customer': c, 'phone': txt(phone), 'type': type, 'count': 0.0, 'total': 0.0},
      );
      r['count'] = n(r['count']) + 1;
      r['total'] = n(r['total']) + amount;
      if (txt(phone).isNotEmpty && txt(r['phone']).isEmpty) r['phone'] = txt(phone);
    }

    for (final s in sales) {
      final m = payOf(s);
      if (m == payCredit) {
        add(s['customer'], s['phone'], payCredit, _remaining(s));
      } else {
        add(s['customer'], s['phone'], m, _net(s));
      }
    }
    for (final p in payments) {
      add(p['customer'], p['phone'], payTypeOf(p['payment_type']), n(p['amount']));
    }
    custMovement = agg.values.toList()
      ..sort((a, b) {
        final c = n(b['total']).compareTo(n(a['total']));
        return c != 0 ? c : txt(a['customer']).compareTo(txt(b['customer']));
      });
  }

  late final List<RMap> sales;
  late final List<RMap> expenses;
  final Map<String, double> _costMap = {};
  final Map<String, List<double>> _profitCache = {};

  double totalRevenue = 0, totalDiscount = 0, pendingAmount = 0, totalProfit = 0, totalDeferred = 0;
  double totalPaid = 0, totalExpenses = 0, stockValue = 0, totalItems = 0;
  int pendingCount = 0, salesCount = 0, productsCount = 0;

  late final List<RMap> dailySales;
  late final List<RMap> dailyReport;
  late final List<RMap> productsSold;
  late final List<RMap> topCustomers;
  late final List<RMap> allInvoices;
  late final List<RMap> expensesByCat;
  late final List<RMap> lowStock;
  late final List<RMap> custMovement;

  double get netProfitAfter => totalProfit - totalExpenses;

  double _net(RMap s) => n(s['total']) - n(s['discount']);
  bool _isCredit(RMap s) => payOf(s) == payCredit;
  double _remaining(RMap s) {
    if (!_isCredit(s)) return 0;
    if (s['remaining'] == null) return _net(s);
    final r = n(s['remaining']);
    return r < 0 ? 0 : r;
  }

  double itemCost(RMap it) {
    if (it['cost'] != null) return n(it['cost']);
    final c = _costMap[txt(it['name']).trim()];
    if (c != null && c != 0) return c;
    return n(it['price']) != 0 ? n(it['price']) / 1.05 : 0;
  }

  /// ربح كل بند — الخصم موزَّع على البنود بنسبة إيرادها، فيبقى مجموعها = ربح الفاتورة
  List<double> itemProfits(RMap s) {
    final key = txt(s['key']);
    final hit = _profitCache[key];
    if (hit != null) return hit;
    final items = asList(s['items']);
    if (items.isEmpty) return _profitCache[key] = const [];
    final revenues = [for (final it in items) n(it['price']) * n(it['quantity'])];
    final rawP = [for (final it in items) (n(it['price']) - itemCost(it)) * n(it['quantity'])];
    final revSum = revenues.fold(0.0, (a, b) => a + b);
    final disc = n(s['discount']);
    final count = items.length;
    var profits = [
      for (var i = 0; i < count; i++) rawP[i] - (revSum != 0 ? disc * revenues[i] / revSum : disc / count),
    ];
    // بنود بلا تكلفة محفوظة وربح مخزَّن على الفاتورة: نعتمد المخزَّن ونوزّعه
    if (s['profit'] != null && !items.every((it) => it['cost'] != null)) {
      final stored = n(s['profit']);
      if ((profits.fold(0.0, (a, b) => a + b) - stored).abs() > 0.009) {
        profits = [for (final r in revenues) stored * (revSum != 0 ? r / revSum : 1 / count)];
      }
    }
    return _profitCache[key] = profits;
  }

  double saleProfit(RMap s) {
    final p = itemProfits(s);
    if (p.isNotEmpty) return p.fold(0.0, (a, b) => a + b);
    return s['profit'] != null ? n(s['profit']) : 0;
  }
}
