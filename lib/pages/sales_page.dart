import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/pdf_print.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'invoice_view.dart';
import 'sale_editor.dart';

/// صفحة المبيعات: بطاقات، أدوات التحكم، قائمة الفواتير، جرد شهري، تصدير
class SalesPage extends StatefulWidget {
  const SalesPage({super.key});
  @override
  State<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends State<SalesPage> {
  String scope = '';
  List<Map<String, dynamic>>? sales;
  bool truncated = false;
  bool loading = false;
  String error = '';
  String search = '';
  bool dateOn = false;
  String from = daysAgo(30);
  String to = todayStr();

  bool get isAll => scope == 'ALL';

  @override
  void initState() {
    super.initState();
    scope = '${AppScope.read(context).wid}';
    Future.microtask(load);
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final r = asMap(await api('salesScope', {'scope': scope}));
      if (!mounted) return;
      setState(() {
        sales = asList(r['rows']);
        truncated = r['truncated'] == true;
        error = '';
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  List<Map<String, dynamic>> get filtered {
    final t = search.trim().toLowerCase();
    return (sales ?? []).where((s) {
      final okText =
          t.isEmpty ||
          txt(s['customer']).toLowerCase().contains(t) ||
          txt(s['phone']).toLowerCase().contains(t) ||
          txt(s['invoice_no']).toLowerCase().contains(t);
      final d = txt(s['date']);
      final okDate = !dateOn || (d.compareTo(from) >= 0 && d.compareTo(to) <= 0);
      return okText && okDate;
    }).toList();
  }

  String productsText(Map<String, dynamic> s) {
    final items = asList(s['items']);
    if (items.isEmpty) return '—';
    return items
        .map(
          (i) =>
              '${i['name']} (×${qty(i['quantity'])}${txt(i['unit']).isEmpty ? '' : ' ${i['unit']}'} @ ${money(i['price'])})',
        )
        .join('، ');
  }

  Future<Map<String, dynamic>?> _full(Map<String, dynamic> s) async {
    final r = await api('sale', {'id': s['id'], 'warehouse_id': s['warehouse_id']});
    return r == null ? null : asMap(r);
  }

  Future<void> _view(Map<String, dynamic> s) async {
    try {
      final full = await _full(s);
      if (full != null && mounted) await showInvoice(context, full);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _edit(Map<String, dynamic> s) async {
    try {
      final full = await _full(s);
      if (!mounted) return;
      if (full == null) {
        toast(context, 'الفاتورة غير موجودة', error: true);
        return;
      }
      if (n(full['returns_count']) > 0) {
        toast(context, 'على هذه الفاتورة مرتجعات — ألغِ المرتجعات أولاً ثم عدّل', error: true);
        return;
      }
      if (asList(full['items']).any((i) => i['product_id'] == null)) {
        toast(context, 'الفاتورة تحوي أصنافاً محذوفة من المنتجات ولا يمكن تعديلها', error: true);
        return;
      }
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (c) => Scaffold(
            appBar: AppBar(title: Text('تعديل الفاتورة ${full['invoice_no']}')),
            body: SaleEditor(
              initial: full,
              warehouseId: s['warehouse_id'] as int?,
              onSaved: (_) => Navigator.pop(c, true),
              onCancel: () => Navigator.pop(c),
            ),
          ),
        ),
      );
      if (saved == true) load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> s) async {
    final pw = await askPassword(
      context,
      'حذف الفاتورة ${s['invoice_no']}',
      message: 'هل أنت متأكد من حذف هذه الفاتورة؟ لا يمكن التراجع.',
    );
    if (pw == null || !mounted) return;
    final restock = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إعادة الكميات للمستودع'),
        content: const Text('هل تريد إعادة كميات أصناف هذه الفاتورة إلى المخزون؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء الحذف')),
          OutlinedButton(onPressed: () => Navigator.pop(c, false), child: const Text('حذف دون إعادة')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('نعم، أعد الكميات')),
        ],
      ),
    );
    if (restock == null) return;
    try {
      await api('deleteSale', {'id': s['id'], 'warehouse_id': s['warehouse_id'], 'password': pw, 'restock': restock});
      if (!mounted) return;
      toast(context, restock ? 'تم حذف الفاتورة وإعادة الكميات للمستودع' : 'تم حذف الفاتورة');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _inventory() async {
    final app = AppScope.read(context);
    final wid = isAll ? app.wid : int.parse(scope);
    final whName = app.warehouseById(wid)?['name'] ?? '';
    final d = DateTime.now();
    final label = await promptText(
      context,
      'الجرد الشهري — $whName',
      initial: '${arabicMonths[d.month - 1]} ${d.year}',
      label: 'اسم الجرد',
      message:
          'ستُنقل كل الفواتير المسددة بالكامل إلى الأرشيف. '
          'الفواتير غير المسددة أو التي عليها مرتجعات تبقى.',
    );
    if (label == null || !mounted) return;
    final pw = await askPassword(context, 'تأكيد الجرد الشهري');
    if (pw == null) return;
    try {
      final count = await api('archivePaid', {'label': label, 'password': pw, 'warehouse_id': wid});
      if (!mounted) return;
      toast(context, n(count) > 0 ? 'تمت أرشفة ${intStr(count)} فاتورة' : 'لا توجد فواتير مسددة للأرشفة');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Map<String, double> _paid(List<Map<String, dynamic>> rows) {
    var cash = 0.0, bank = 0.0, creditPaid = 0.0;
    for (final s in rows) {
      final net = n(s['total']) - n(s['discount']);
      if (isCredit(s['payment_method'])) {
        final x = net - n(s['remaining']);
        creditPaid += x < 0 ? 0 : x;
      } else if (s['payment_method'] == payBank) {
        bank += net;
      } else {
        cash += net;
      }
    }
    return {'cash': cash, 'bank': bank, 'credit': creditPaid, 'total': cash + bank + creditPaid};
  }

  List<String> get _cols => [
    'رقم الفاتورة',
    if (isAll) 'المستودع',
    'العميل',
    'الجوال',
    'التاريخ',
    'المنتجات',
    'الإجمالي',
    'الخصم',
    'الباقي',
    'وسيلة الدفع',
    'ملاحظة',
  ];

  List<String> _rowText(Map<String, dynamic> s) => [
    txt(s['invoice_no']),
    if (isAll) txt(s['warehouse_name']),
    txt(s['customer']),
    txt(s['phone']),
    txt(s['date']),
    productsText(s),
    money(s['total']),
    money(s['discount']),
    money(s['remaining']),
    txt(s['payment_method']),
    txt(s['notes']),
  ];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = sales ?? [];
    final rows = filtered;
    final total = all.fold(0.0, (a, s) => a + n(s['total']));
    final today = todayStr();
    final paid = _paid(rows);
    final scopeName = isAll ? 'كل المستودعات' : txt(app.warehouseById(int.tryParse(scope))?['name']);

    return PageBody(
      onRefresh: load,
      children: [
        PageHeader(
          title: 'المبيعات',
          subtitle: 'إدارة فواتير البيع وتحديث المخزون تلقائياً',
          icon: Icons.receipt_long_outlined,
          actions: [
            FilledButton.icon(
              onPressed: () => app.go(Pages.pos),
              icon: const Icon(Icons.add),
              label: const Text('فاتورة جديدة'),
            ),
            OutlinedButton.icon(
              onPressed: loading ? null : load,
              icon: const Icon(Icons.refresh),
              label: const Text('تحديث'),
            ),
          ],
        ),
        StatGrid(
          maxColumns: 6,
          minTileWidth: 160,
          children: [
            StatCard(label: 'إجمالي المبيعات', value: money(total), icon: Icons.payments_outlined),
            StatCard(label: 'عدد الفواتير', value: intStr(all.length), icon: Icons.receipt_outlined, color: Tone.blue),
            StatCard(
              label: 'فواتير معلقة',
              value: intStr(all.where((s) => isCredit(s['payment_method']) && n(s['remaining']) > 0).length),
              icon: Icons.hourglass_bottom,
              color: Tone.red,
            ),
            StatCard(
              label: 'مبيعات اليوم',
              value: money(all.where((s) => s['date'] == today).fold(0.0, (a, s) => a + n(s['total']))),
              icon: Icons.today,
              color: Tone.green,
            ),
            StatCard(
              label: 'متوسط الفاتورة',
              value: money(all.isEmpty ? 0 : total / all.length),
              icon: Icons.analytics_outlined,
              color: Tone.violet,
            ),
            StatCard(
              label: 'صافي الربح',
              value: money(all.fold(0.0, (a, s) => a + n(s['profit']))),
              icon: Icons.trending_up,
              color: Tone.green,
            ),
          ],
        ),
        Panel(
          title: 'أدوات التحكم',
          icon: Icons.tune,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FormRow(
                minWidth: 220,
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
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'بحث: عميل أو جوال أو رقم فاتورة',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setState(() => search = v),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    label: const Text('تصفية بالتاريخ'),
                    selected: dateOn,
                    onSelected: (v) => setState(() => dateOn = v),
                  ),
                  if (dateOn)
                    SizedBox(
                      width: 170,
                      child: DateField(label: 'من', value: from, onChanged: (v) => setState(() => from = v)),
                    ),
                  if (dateOn)
                    SizedBox(
                      width: 170,
                      child: DateField(label: 'إلى', value: to, onChanged: (v) => setState(() => to = v)),
                    ),
                  OutlinedButton.icon(
                    onPressed: rows.isEmpty
                        ? null
                        : () => printTable(
                            title: 'تقرير المبيعات - $scopeName',
                            subtitle: search.trim().isEmpty ? '' : 'بحث: ${search.trim()}',
                            headers: _cols,
                            rows: [for (final s in rows) _rowText(s)],
                            totals: [
                              ['عدد الفواتير', intStr(rows.length)],
                              ['الإجمالي', money(rows.fold(0.0, (a, s) => a + n(s['total'])))],
                              ['المدفوع', money(paid['total'])],
                            ],
                          ),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('تقرير PDF'),
                  ),
                  OutlinedButton.icon(
                    onPressed: rows.isEmpty
                        ? null
                        : () => copyTable(context, _cols, [for (final s in rows) _rowText(s)]),
                    icon: const Icon(Icons.table_view_outlined),
                    label: const Text('نسخ للإكسل'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _inventory,
                    icon: const Icon(Icons.inventory_outlined),
                    label: const Text('الجرد الشهري'),
                  ),
                ],
              ),
            ],
          ),
        ),
        ErrorBox(error, onRetry: load),
        Panel(
          title: 'قائمة الفواتير',
          icon: Icons.list_alt,
          padding: EdgeInsets.zero,
          actions: [
            Text(
              'المعروض ${intStr(rows.length)} · ${money(rows.fold(0.0, (a, s) => a + n(s['total'])))} · '
              'كاش ${money(paid['cash'])} · بنكي ${money(paid['bank'])} · سداد آجل ${money(paid['credit'])}',
              style: const TextStyle(fontSize: 12, color: Tone.muted),
            ),
          ],
          child: sales == null
              ? (error.isEmpty ? const LoadingView() : const SizedBox.shrink())
              : rows.isEmpty
              ? const EmptyView('لا توجد فواتير')
              : isPhone(context)
              ? Column(children: [for (final s in rows) _card(s)])
              : DataGrid(
                  columns: [
                    'رقم الفاتورة',
                    if (isAll) 'المستودع',
                    'العميل',
                    'التاريخ',
                    'المنتجات',
                    'الإجمالي',
                    'الباقي',
                    'الدفع',
                    '',
                  ],
                  numeric: const {},
                  rows: [
                    for (final s in rows)
                      [
                        cell(s['invoice_no'], bold: true),
                        if (isAll) cell(s['warehouse_name']),
                        cell(s['customer'], width: 140),
                        cell(s['date']),
                        cell(productsText(s), width: 300),
                        cell(money(n(s['total']) - n(s['discount'])), bold: true),
                        cell(
                          money(s['remaining']),
                          color: isCredit(s['payment_method']) && n(s['remaining']) > 0 ? Tone.red : Tone.muted,
                        ),
                        PayBadge(method: s['payment_method'], status: s['status']),
                        _actions(s),
                      ],
                  ],
                ),
        ),
        if (truncated)
          const Text(
            'يُعرض أحدث 2000 فاتورة فقط — استخدم التقارير للفترات الأقدم',
            textAlign: TextAlign.center,
            style: TextStyle(color: Tone.amber, fontSize: 12),
          ),
      ],
    );
  }

  Widget _actions(Map<String, dynamic> s) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      RowAction(icon: Icons.visibility_outlined, tooltip: 'عرض الفاتورة', color: Tone.blue, onPressed: () => _view(s)),
      RowAction(icon: Icons.edit_outlined, tooltip: 'تعديل الفاتورة', color: Tone.amber, onPressed: () => _edit(s)),
      RowAction(icon: Icons.delete_outline, tooltip: 'حذف الفاتورة', color: Tone.red, onPressed: () => _delete(s)),
    ],
  );

  Widget _card(Map<String, dynamic> s) {
    return InkWell(
      onTap: () => _view(s),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Ui.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${s['invoice_no']}  ·  ${txt(s['customer'])}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(money(n(s['total']) - n(s['discount'])), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              productsText(s),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Tone.muted),
            ),
            Row(
              children: [
                Text(txt(s['date']), style: const TextStyle(fontSize: 12, color: Tone.muted)),
                const SizedBox(width: 8),
                PayBadge(method: s['payment_method'], status: s['status']),
                if (isAll) ...[const SizedBox(width: 8), Badge2(txt(s['warehouse_name']))],
                const Spacer(),
                _actions(s),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
