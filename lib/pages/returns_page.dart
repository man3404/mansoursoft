import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/pdf_print.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// مرتجعات المبيعات: المرتجع لا يغيّر الفاتورة الأصلية — يُسجَّل أثره على المخزون وحساب العميل
class ReturnsPage extends StatefulWidget {
  const ReturnsPage({super.key});
  @override
  State<ReturnsPage> createState() => _ReturnsPageState();
}

class _ReturnsPageState extends State<ReturnsPage> {
  List<Map<String, dynamic>>? data;
  String error = '';
  String from = monthStart();
  String to = todayStr();

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = asList(await api('returns', {'date_from': from, 'date_to': to}));
      if (mounted)
        setState(() {
          data = r;
          error = '';
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> _new() async {
    final saved = await showSheet<bool>(
      context,
      title: 'مرتجع جديد',
      maxWidth: 1000,
      builder: (c) => const _NewReturn(),
    );
    if (saved == true) load();
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    final pw = await askPassword(
      context,
      'إلغاء المرتجع ${r['return_no']}',
      message: 'ستُسحب الكميات من المخزون ويُلغى أثره على حساب العميل.',
    );
    if (pw == null) return;
    try {
      await api('deleteReturn', {'id': r['id'], 'password': pw});
      if (mounted) toast(context, 'تم إلغاء المرتجع');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  String _itemsText(Map<String, dynamic> r) =>
      asList(r['items']).map((i) => '${i['name']} ×${qty(i['quantity'])} ${txt(i['unit'])}'.trim()).join('، ');

  void _view(Map<String, dynamic> r) {
    final items = asList(r['items']);
    showSheet(
      context,
      title: 'مرتجع ${r['return_no']}',
      builder: (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KV('الفاتورة', txt(r['invoice_no'])),
          KV('التاريخ', txt(r['date'])),
          KV('العميل', txt(r['customer'])),
          KV('طريقة الرد', txt(r['refund_method'])),
          if (txt(r['reason']).isNotEmpty) KV('السبب', txt(r['reason'])),
          const SizedBox(height: 10),
          DataGrid(
            columns: const ['الصنف', 'الوحدة', 'الكمية', 'القيمة', 'للمخزون'],
            rows: [
              for (final i in items)
                [
                  cell(i['name'], width: 200),
                  cell(i['unit']),
                  cell(qty(i['quantity'])),
                  cell(money(i['total'])),
                  cell(i['restock'] == true ? 'نعم' : 'تالف'),
                ],
            ],
          ),
          const SizedBox(height: 10),
          KV('الإجمالي', money(r['total']), bold: true),
        ],
      ),
      actions: (c) => [
        FilledButton.icon(
          onPressed: () => printTable(
            title: 'مرتجع ${r['return_no']}',
            subtitle: 'الفاتورة ${r['invoice_no']} · العميل ${txt(r['customer'])} · ${r['date']}',
            headers: const ['الصنف', 'الوحدة', 'الكمية', 'القيمة', 'للمخزون'],
            rows: [
              for (final i in items)
                [
                  txt(i['name']),
                  txt(i['unit']),
                  qty(i['quantity']),
                  money(i['total']),
                  i['restock'] == true ? 'نعم' : 'تالف',
                ],
            ],
            totals: [
              ['الإجمالي', money(r['total'])],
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
    final rows = data;
    final total = (rows ?? []).fold(0.0, (a, r) => a + n(r['total']));
    return PageBody(
      onRefresh: load,
      children: [
        PageHeader(
          title: 'مرتجعات المبيعات',
          subtitle: 'المرتجع لا يغيّر الفاتورة الأصلية — يُسجَّل أثره على المخزون وحساب العميل',
          icon: Icons.undo,
          actions: [FilledButton.icon(onPressed: _new, icon: const Icon(Icons.add), label: const Text('مرتجع جديد'))],
        ),
        Panel(
          child: FormRow(
            minWidth: 170,
            children: [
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
            ],
          ),
        ),
        if (rows != null)
          StatGrid(
            maxColumns: 2,
            children: [
              StatCard(label: 'عدد المرتجعات', value: intStr(rows.length), icon: Icons.undo),
              StatCard(label: 'قيمة المرتجعات', value: money(total), icon: Icons.money_off, color: Tone.red),
            ],
          ),
        ErrorBox(error, onRetry: load),
        Panel(
          padding: EdgeInsets.zero,
          child: rows == null
              ? (error.isEmpty ? const LoadingView() : const SizedBox.shrink())
              : rows.isEmpty
              ? const EmptyView()
              : DataGrid(
                  columns: const [
                    'المرتجع',
                    'التاريخ',
                    'الفاتورة',
                    'العميل',
                    'الأصناف',
                    'القيمة',
                    'خصم من الدين',
                    'السبب',
                    '',
                  ],
                  rows: [
                    for (final r in rows)
                      [
                        cell(r['return_no'], bold: true),
                        cell(r['date']),
                        cell(r['invoice_no']),
                        cell(r['customer']),
                        cell(_itemsText(r), width: 220, color: Tone.muted),
                        cell(money(r['total']), bold: true, color: Tone.red),
                        cell(money(r['credit_applied'])),
                        cell(r['reason'], width: 120),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RowAction(
                              icon: Icons.visibility_outlined,
                              tooltip: 'عرض',
                              color: Tone.blue,
                              onPressed: () => _view(r),
                            ),
                            RowAction(
                              icon: Icons.cancel_outlined,
                              tooltip: 'إلغاء المرتجع',
                              color: Tone.red,
                              onPressed: () => _delete(r),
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

class _NewReturn extends StatefulWidget {
  const _NewReturn();
  @override
  State<_NewReturn> createState() => _NewReturnState();
}

class _NewReturnState extends State<_NewReturn> {
  final key = TextEditingController();
  final reason = TextEditingController();
  Map<String, dynamic>? found;
  final Map<int, TextEditingController> qtys = {};
  final Map<int, bool> restock = {};
  String refund = payCash;
  bool busy = false;

  @override
  void dispose() {
    key.dispose();
    reason.dispose();
    for (final c in qtys.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _find() async {
    if (key.text.trim().isEmpty) return;
    try {
      final r = asMap(await api('findSaleForReturn', {'key': key.text.trim()}));
      if (!mounted) return;
      for (final c in qtys.values) {
        c.dispose();
      }
      qtys.clear();
      restock.clear();
      for (final i in asList(r['items'])) {
        final id = i['sale_item_id'] as int;
        qtys[id] = TextEditingController();
        restock[id] = true;
      }
      setState(() => found = r);
    } catch (e) {
      if (mounted) {
        setState(() => found = null);
        toast(context, e.toString(), error: true);
      }
    }
  }

  double get ratio => n(found?['ratio']);

  double get total {
    final f = found;
    if (f == null) return 0;
    var t = 0.0;
    for (final i in asList(f['items'])) {
      t += n(qtys[i['sale_item_id']]?.text) * n(i['price']) * ratio;
    }
    return t;
  }

  Future<void> _save() async {
    final f = found;
    if (f == null) return;
    setState(() => busy = true);
    try {
      final r = asMap(
        await api('addReturn', {
          'sale_id': asMap(f['sale'])['id'],
          'reason': reason.text.trim(),
          'refund_method': refund,
          'items': [
            for (final e in qtys.entries)
              if (n(e.value.text) > 0)
                {'sale_item_id': e.key, 'quantity': n(e.value.text), 'restock': restock[e.key] ?? true},
          ],
        }),
      );
      if (!mounted) return;
      final note = txt(r['credit_note']);
      toast(context, 'تم تسجيل المرتجع ${r['return_no']}${note.isEmpty ? '' : ' — $note'}');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = found;
    final sale = asMap(f?['sale']);
    final credit = f != null && isCredit(sale['payment_method']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Field(
                label: 'رقم الفاتورة',
                hint: 'مثل INV-000012 أو 12',
                controller: key,
                ltr: true,
                autofocus: true,
                onSubmitted: (_) => _find(),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: _find, child: const Text('بحث')),
          ],
        ),
        const SizedBox(height: 12),
        if (f != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Gold.c50, borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 18,
                  runSpacing: 4,
                  children: [
                    Text('الفاتورة: ${sale['invoice_no']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('العميل: ${txt(sale['customer'])}'),
                    Text('التاريخ: ${sale['date']}'),
                    Text('الدفع: ${sale['payment_method']}'),
                  ],
                ),
                if (ratio < 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'على الفاتورة خصم؛ تُحسب قيمة المرتجع بنسبة ${(ratio * 100).toStringAsFixed(1)}%.',
                      style: const TextStyle(fontSize: 12, color: Tone.amber),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final i in asList(f['items']))
            Builder(
              builder: (context) {
                final id = i['sale_item_id'] as int;
                final avail = n(i['available_qty']);
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Gold.c100),
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 220,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${i['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              'المباع ${qty(i['sold_qty'])} · المرتجع سابقاً ${qty(i['returned_qty'])} · المتاح ${qty(avail)}',
                              style: const TextStyle(fontSize: 12, color: Tone.muted),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 130,
                        child: Field(
                          label: 'كمية الإرجاع',
                          controller: qtys[id],
                          number: true,
                          enabled: avail > 0,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: restock[id] ?? true,
                            onChanged: (v) => setState(() => restock[id] = v ?? true),
                          ),
                          const Text('يعود للمخزون'),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 8),
          FormRow(
            minWidth: 200,
            children: [
              Field(label: 'السبب', controller: reason),
              credit
                  ? const InputDecorator(
                      decoration: InputDecoration(labelText: 'طريقة الرد'),
                      child: Text('خصم من المديونية'),
                    )
                  : Pick(
                      label: 'طريقة الرد',
                      value: refund,
                      items: const [payCash, payBank],
                      onChanged: (v) => setState(() => refund = v),
                    ),
              Text(
                'القيمة: ${money(total)}',
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Gold.c900),
              ),
            ],
          ),
          if (credit)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'الفاتورة آجلة: ستُخصم قيمة المرتجع من مديونية العميل تلقائياً.',
                style: TextStyle(fontSize: 12, color: Tone.amber),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
              const SizedBox(width: 8),
              FilledButton(onPressed: busy || total <= 0 ? null : _save, child: const Text('حفظ المرتجع')),
            ],
          ),
        ],
      ],
    );
  }
}
