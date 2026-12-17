import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/pdf_print.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class PurchasesPage extends StatefulWidget {
  const PurchasesPage({super.key});
  @override
  State<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends State<PurchasesPage> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        const PageHeader(title: 'المشتريات والموردون', icon: Icons.local_shipping_outlined),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('فواتير الشراء'), icon: Icon(Icons.receipt_outlined)),
              ButtonSegment(value: 1, label: Text('حسابات الموردين'), icon: Icon(Icons.account_balance_outlined)),
            ],
            selected: {tab},
            onSelectionChanged: (s) => setState(() => tab = s.first),
          ),
        ),
        if (tab == 0) const _Invoices() else const _Suppliers(),
      ],
    );
  }
}

// ═══════════ فواتير الشراء ═══════════
class _Invoices extends StatefulWidget {
  const _Invoices();
  @override
  State<_Invoices> createState() => _InvoicesState();
}

class _InvoicesState extends State<_Invoices> {
  Map<String, dynamic>? data;
  String error = '';
  String from = monthStart();
  String to = todayStr();
  String q = '';
  final searchCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    searchCtl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final r = asMap(await api('purchases', {'date_from': from, 'date_to': to, 'search': q}));
      if (mounted)
        setState(() {
          data = r;
          error = '';
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> _editor([Map<String, dynamic>? p]) async {
    final saved = await showSheet<bool>(
      context,
      title: p == null ? 'فاتورة شراء جديدة' : 'تعديل ${p['invoice_no']}',
      maxWidth: 1000,
      builder: (c) => _PurchaseEditor(initial: p),
    );
    if (saved == true) load();
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    final pw = await askPassword(context, 'حذف ${p['invoice_no']}', message: 'ستُخصم كميات الفاتورة من المخزون.');
    if (pw == null) return;
    try {
      await api('deletePurchase', {'id': p['id'], 'password': pw});
      if (mounted) toast(context, 'تم الحذف');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  void _view(Map<String, dynamic> p) {
    final items = asList(p['items']);
    showSheet(
      context,
      title: 'فاتورة شراء ${p['invoice_no']}',
      builder: (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KV('المورد', txt(p['supplier'])),
          KV('التاريخ', txt(p['date'])),
          if (txt(p['notes']).isNotEmpty) KV('ملاحظات', txt(p['notes'])),
          const SizedBox(height: 10),
          DataGrid(
            columns: const ['الصنف', 'الوحدة', 'الكمية', 'السعر', 'الإجمالي'],
            rows: [
              for (final i in items)
                [
                  cell(i['product_name'], width: 200),
                  cell(i['unit']),
                  cell(qty(i['quantity'])),
                  cell(money(i['price'])),
                  cell(money(i['total'])),
                ],
            ],
          ),
          const SizedBox(height: 10),
          KV('الإجمالي', money(p['total']), bold: true),
          KV('المدفوع', money(p['paid']), color: Tone.green),
          KV('المتبقي', money(p['remaining']), color: n(p['remaining']) > 0 ? Tone.red : null),
        ],
      ),
      actions: (c) => [
        FilledButton.icon(
          onPressed: () => printTable(
            title: 'فاتورة شراء ${p['invoice_no']}',
            subtitle: 'المورد: ${p['supplier']} · التاريخ: ${p['date']}',
            headers: const ['الصنف', 'الوحدة', 'الكمية', 'السعر', 'الإجمالي'],
            rows: [
              for (final i in items)
                [txt(i['product_name']), txt(i['unit']), qty(i['quantity']), money(i['price']), money(i['total'])],
            ],
            totals: [
              ['الإجمالي', money(p['total'])],
              ['المدفوع', money(p['paid'])],
              ['المتبقي', money(p['remaining'])],
            ],
          ),
          icon: const Icon(Icons.print_outlined),
          label: const Text('طباعة'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final t = asMap(d?['totals']);
    final rows = asList(d?['rows']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (d != null)
          StatGrid(
            maxColumns: 3,
            children: [
              StatCard(label: 'إجمالي المشتريات (كل الفترات)', value: money(t['total_purchases'])),
              StatCard(label: 'المدفوع للموردين', value: money(t['total_paid']), color: Tone.green),
              StatCard(label: 'المتبقي للموردين', value: money(t['total_remaining']), color: Tone.red),
            ],
          ),
        Panel(
          child: FormRow(
            minWidth: 180,
            children: [
              TextField(
                controller: searchCtl,
                decoration: const InputDecoration(hintText: 'بحث: مورد أو رقم فاتورة', prefixIcon: Icon(Icons.search)),
                onSubmitted: (v) {
                  q = v;
                  load();
                },
              ),
              DateField(
                label: 'من',
                value: from,
                onChanged: (v) {
                  setState(() => from = v);
                  load();
                },
              ),
              DateField(
                label: 'إلى',
                value: to,
                onChanged: (v) {
                  setState(() => to = v);
                  load();
                },
              ),
              FilledButton.icon(
                onPressed: () => _editor(),
                icon: const Icon(Icons.add),
                label: const Text('فاتورة شراء'),
              ),
            ],
          ),
        ),
        ErrorBox(error, onRetry: load),
        Panel(
          padding: EdgeInsets.zero,
          child: d == null
              ? (error.isEmpty ? const LoadingView() : const SizedBox.shrink())
              : rows.isEmpty
              ? const EmptyView()
              : DataGrid(
                  columns: const ['الفاتورة', 'التاريخ', 'المورد', 'الأصناف', 'الإجمالي', 'المدفوع', 'المتبقي', ''],
                  rows: [
                    for (final p in rows)
                      [
                        cell(p['invoice_no'], bold: true),
                        cell(p['date']),
                        cell(p['supplier']),
                        cell(
                          asList(p['items']).map((i) => i['product_name']).join('، '),
                          width: 220,
                          color: Tone.muted,
                        ),
                        cell(money(p['total']), bold: true),
                        cell(money(p['paid']), color: Tone.green),
                        cell(
                          money(p['remaining']),
                          bold: n(p['remaining']) > 0,
                          color: n(p['remaining']) > 0 ? Tone.red : Tone.muted,
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RowAction(
                              icon: Icons.visibility_outlined,
                              tooltip: 'عرض',
                              color: Tone.blue,
                              onPressed: () => _view(p),
                            ),
                            RowAction(
                              icon: Icons.edit_outlined,
                              tooltip: 'تعديل',
                              color: Tone.amber,
                              onPressed: () => _editor(p),
                            ),
                            RowAction(
                              icon: Icons.delete_outline,
                              tooltip: 'حذف',
                              color: Tone.red,
                              onPressed: () => _delete(p),
                            ),
                          ],
                        ),
                      ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _PItem {
  _PItem(this.productId, this.name, double q, double price)
    : qtyCtl = TextEditingController(text: qty(q).replaceAll(',', '')),
      priceCtl = TextEditingController(text: n(price).toString().replaceAll(RegExp(r'\.0$'), ''));
  final int? productId;
  final String name;
  final TextEditingController qtyCtl;
  final TextEditingController priceCtl;
  double get total => n(qtyCtl.text) * n(priceCtl.text);
}

class _PurchaseEditor extends StatefulWidget {
  const _PurchaseEditor({this.initial});
  final Map<String, dynamic>? initial;
  @override
  State<_PurchaseEditor> createState() => _PurchaseEditorState();
}

class _PurchaseEditorState extends State<_PurchaseEditor> {
  List<Map<String, dynamic>> products = [];
  List<String> suppliers = [];
  final supplier = TextEditingController();
  final notes = TextEditingController();
  final paidNow = TextEditingController();
  final pick = TextEditingController();
  final pickFocus = FocusNode();
  String date = todayStr();
  String payType = payCash;
  final List<_PItem> items = [];
  bool busy = false;

  bool get editing => widget.initial?['id'] != null;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    if (i != null) {
      supplier.text = txt(i['supplier']);
      notes.text = txt(i['notes']);
      date = txt(i['date']);
      for (final it in asList(i['items'])) {
        items.add(_PItem(it['product_id'] as int?, txt(it['product_name']), n(it['quantity']), n(it['price'])));
      }
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([api('products'), api('supplierNames')]);
      if (mounted) {
        setState(() {
          products = asList(r[0]);
          suppliers = (r[1] as List? ?? const []).map((e) => e.toString()).toList();
        });
      }
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  @override
  void dispose() {
    for (final c in [supplier, notes, paidNow, pick]) {
      c.dispose();
    }
    pickFocus.dispose();
    for (final i in items) {
      i.qtyCtl.dispose();
      i.priceCtl.dispose();
    }
    super.dispose();
  }

  void _add(Map<String, dynamic> p) {
    pick.clear();
    pickFocus.requestFocus();
    if (items.any((i) => i.productId == p['id'])) return;
    setState(() => items.add(_PItem(p['id'] as int, txt(p['name']), 1, n(p['price']))));
  }

  Future<void> _save() async {
    if (supplier.text.trim().isEmpty) {
      toast(context, 'اسم المورد مطلوب', error: true);
      return;
    }
    if (items.isEmpty) {
      toast(context, 'أضف صنفاً واحداً على الأقل', error: true);
      return;
    }
    final payload = <String, dynamic>{
      'supplier': supplier.text.trim(),
      'date': date,
      'notes': notes.text.trim(),
      'items': [
        for (final i in items)
          {
            'product_id': i.productId,
            'product_name': i.name,
            'quantity': n(i.qtyCtl.text),
            'price': n(i.priceCtl.text),
          },
      ],
    };
    if (editing) {
      final pw = await askPassword(
        context,
        'تأكيد تعديل فاتورة الشراء',
        message: 'سيُعاد ضبط المخزون وفق الكميات الجديدة.',
      );
      if (pw == null) return;
      payload['id'] = widget.initial!['id'];
      payload['password'] = pw;
    } else {
      payload['paid_now'] = n(paidNow.text);
      payload['payment_type'] = payType;
    }
    setState(() => busy = true);
    try {
      await api(editing ? 'updatePurchase' : 'addPurchase', payload);
      if (!mounted) return;
      toast(context, 'تم حفظ فاتورة الشراء');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = items.fold(0.0, (a, i) => a + i.total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormRow(
          minWidth: 200,
          children: [
            Autocomplete<String>(
              initialValue: TextEditingValue(text: supplier.text),
              optionsBuilder: (v) => v.text.trim().isEmpty
                  ? const Iterable<String>.empty()
                  : suppliers.where((x) => x.contains(v.text.trim())),
              onSelected: (v) => supplier.text = v,
              fieldViewBuilder: (context, ctl, focus, submit) => TextField(
                controller: ctl,
                focusNode: focus,
                onChanged: (v) => supplier.text = v,
                decoration: const InputDecoration(labelText: 'المورد *'),
              ),
            ),
            DateField(label: 'التاريخ', value: date, onChanged: (v) => setState(() => date = v)),
            Field(label: 'ملاحظات', controller: notes),
          ],
        ),
        const SizedBox(height: 12),
        RawAutocomplete<Map<String, dynamic>>(
          textEditingController: pick,
          focusNode: pickFocus,
          optionsBuilder: (v) {
            final t = v.text.trim().toLowerCase();
            if (t.isEmpty) return const Iterable<Map<String, dynamic>>.empty();
            return products
                .where((p) => txt(p['name']).toLowerCase().contains(t) || txt(p['code']).toLowerCase().contains(t))
                .take(10);
          },
          displayStringForOption: (p) => txt(p['name']),
          onSelected: _add,
          fieldViewBuilder: (context, ctl, focus, submit) => TextField(
            controller: ctl,
            focusNode: focus,
            onSubmitted: (_) => submit(),
            decoration: const InputDecoration(
              hintText: 'أضف منتجاً: ابحث بالاسم أو الكود…',
              prefixIcon: Icon(Icons.add_box_outlined),
            ),
          ),
          optionsViewBuilder: (context, onSelected, options) => Align(
            alignment: AlignmentDirectional.topStart,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280, maxWidth: 520),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final p in options)
                      ListTile(
                        dense: true,
                        title: Text('${p['name']}  ${txt(p['code'])}'),
                        trailing: Text('متوفر ${qty(p['quantity'])}'),
                        onTap: () => onSelected(p),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty) const EmptyView('لا توجد أصناف'),
        for (final i in items)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Gold.c100),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    i.productId == null ? '${i.name} (غير مرتبط بمنتج)' : i.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: Field(label: 'الكمية', controller: i.qtyCtl, number: true, onChanged: (_) => setState(() {})),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: Field(
                    label: 'سعر الشراء',
                    controller: i.priceCtl,
                    number: true,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 90,
                  child: Text(
                    money(i.total),
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => items.remove(i)),
                  icon: const Icon(Icons.close, color: Tone.red),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        if (!editing)
          FormRow(
            minWidth: 180,
            children: [
              Field(label: 'المدفوع الآن', controller: paidNow, number: true),
              Pick(
                label: 'طريقة الدفع',
                value: payType,
                items: const [payCash, payBank],
                onChanged: (v) => setState(() => payType = v),
              ),
            ],
          )
        else
          const Text(
            'لإضافة دفعة للمورد استخدم تبويب «حسابات الموردين».',
            style: TextStyle(fontSize: 12, color: Tone.muted),
          ),
        const SizedBox(height: 12),
        Text(
          'الإجمالي: ${money(total)}',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Gold.c900),
        ),
        const Text(
          'الحفظ يزيد كميات المنتجات ويحدّث سعر الشراء بآخر سعر.',
          style: TextStyle(fontSize: 12, color: Tone.muted),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            const SizedBox(width: 8),
            FilledButton(onPressed: busy ? null : _save, child: const Text('حفظ')),
          ],
        ),
      ],
    );
  }
}

// ═══════════ حسابات الموردين ═══════════
class _Suppliers extends StatefulWidget {
  const _Suppliers();
  @override
  State<_Suppliers> createState() => _SuppliersState();
}

class _SuppliersState extends State<_Suppliers> {
  List<Map<String, dynamic>>? data;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = asList(await api('suppliers'));
      if (mounted)
        setState(() {
          data = r;
          error = '';
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> _open(String name) async {
    await showSheet(
      context,
      title: 'حساب المورد: $name',
      maxWidth: 1100,
      builder: (c) => _SupplierAccount(name: name),
    );
    load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ErrorBox(error, onRetry: load),
        Panel(
          padding: EdgeInsets.zero,
          child: rows == null
              ? (error.isEmpty ? const LoadingView() : const SizedBox.shrink())
              : rows.isEmpty
              ? const EmptyView()
              : DataGrid(
                  columns: const ['المورد', 'عدد الفواتير', 'إجمالي المشتريات', 'المدفوع', 'المتبقي', 'آخر شراء'],
                  onTap: (i) => _open(txt(rows[i]['supplier'])),
                  rows: [
                    for (final s in rows)
                      [
                        cell(s['supplier'], bold: true),
                        cell(intStr(s['purchases_count'])),
                        cell(money(s['total_purchases'])),
                        cell(money(s['total_paid']), color: Tone.green),
                        cell(
                          money(s['net_debt']),
                          bold: n(s['net_debt']) > 0,
                          color: n(s['net_debt']) > 0 ? Tone.red : Tone.muted,
                        ),
                        cell(s['last_purchase'], color: Tone.muted),
                      ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _SupplierAccount extends StatefulWidget {
  const _SupplierAccount({required this.name});
  final String name;
  @override
  State<_SupplierAccount> createState() => _SupplierAccountState();
}

class _SupplierAccountState extends State<_SupplierAccount> {
  Map<String, dynamic>? d;
  final amount = TextEditingController();
  final note = TextEditingController();
  String type = payCash;
  String date = todayStr();
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final r = asMap(await api('supplier', {'supplier': widget.name}));
      if (mounted) setState(() => d = r);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _pay() async {
    if (n(amount.text) <= 0) return;
    setState(() => busy = true);
    try {
      await api('addSupplierPayment', {
        'supplier': widget.name,
        'amount': n(amount.text),
        'payment_type': type,
        'note': note.text.trim(),
        'date': date,
      });
      if (!mounted) return;
      toast(context, 'تم تسجيل الدفعة');
      amount.clear();
      note.clear();
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _delPay(Map<String, dynamic> p) async {
    final pw = await askPassword(context, 'حذف دفعة مورد', message: '${money(p['amount'])} — ${p['date']}');
    if (pw == null) return;
    try {
      await api('deleteSupplierPayment', {'id': p['id'], 'password': pw});
      if (mounted) toast(context, 'تم الحذف');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = d;
    if (x == null) return const LoadingView();
    final debt = n(x['net_debt']);
    final purchases = asList(x['purchases']);
    final payments = asList(x['payments']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatGrid(
          maxColumns: 3,
          children: [
            StatCard(label: 'إجمالي المشتريات', value: money(x['total_purchases'])),
            StatCard(label: 'المدفوع', value: money(x['total_paid']), color: Tone.green),
            StatCard(label: 'المتبقي', value: money(debt), color: debt > 0 ? Tone.red : Tone.green),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(color: Gold.c50, borderRadius: BorderRadius.circular(12)),
          child: FormRow(
            minWidth: 160,
            children: [
              Field(label: 'المبلغ', controller: amount, number: true),
              Pick(
                label: 'النوع',
                value: type,
                items: const [payCash, payBank],
                onChanged: (v) => setState(() => type = v),
              ),
              DateField(label: 'التاريخ', value: date, onChanged: (v) => setState(() => date = v)),
              Field(label: 'ملاحظة', controller: note),
              FilledButton(onPressed: busy ? null : _pay, child: const Text('تسجيل دفعة')),
            ],
          ),
        ),
        Panel(
          title: 'الفواتير',
          padding: EdgeInsets.zero,
          child: purchases.isEmpty
              ? const EmptyView()
              : DataGrid(
                  columns: const ['الفاتورة', 'التاريخ', 'الإجمالي', 'المتبقي'],
                  rows: [
                    for (final p in purchases)
                      [
                        cell(p['invoice_no']),
                        cell(p['date']),
                        cell(money(p['total'])),
                        cell(
                          money(p['remaining']),
                          bold: n(p['remaining']) > 0,
                          color: n(p['remaining']) > 0 ? Tone.red : Tone.muted,
                        ),
                      ],
                  ],
                ),
        ),
        Panel(
          title: 'الدفعات',
          padding: EdgeInsets.zero,
          child: payments.isEmpty
              ? const EmptyView()
              : DataGrid(
                  columns: const ['التاريخ', 'المبلغ', 'النوع', 'ملاحظة', ''],
                  rows: [
                    for (final p in payments)
                      [
                        cell(p['date']),
                        cell(money(p['amount']), bold: true, color: Tone.green),
                        cell(p['payment_type']),
                        cell(p['note'], width: 160, color: Tone.muted),
                        RowAction(
                          icon: Icons.delete_outline,
                          tooltip: 'حذف',
                          color: Tone.red,
                          onPressed: () => _delPay(p),
                        ),
                      ],
                  ],
                ),
        ),
      ],
    );
  }
}
