import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/pdf_print.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  List<Map<String, dynamic>>? data;
  String error = '';
  String search = '';
  bool lowOnly = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = asList(await api('products'));
      if (mounted)
        setState(() {
          data = r;
          error = '';
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  bool _low(Map<String, dynamic> p) => n(p['quantity']) <= n(p['min_stock']);

  List<Map<String, dynamic>> get list {
    final t = search.trim().toLowerCase();
    return (data ?? [])
        .where(
          (p) =>
              (t.isEmpty || txt(p['name']).toLowerCase().contains(t) || txt(p['code']).toLowerCase().contains(t)) &&
              (!lowOnly || _low(p)),
        )
        .toList();
  }

  Future<void> _form([Map<String, dynamic>? p]) async {
    final saved = await showSheet<bool>(
      context,
      title: p == null ? 'منتج جديد' : 'تعديل منتج',
      maxWidth: 640,
      builder: (c) => _ProductForm(product: p),
    );
    if (saved == true) load();
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    final pw = await askPassword(
      context,
      'حذف «${p['name']}»',
      message: 'سيبقى المنتج ظاهراً في الفواتير القديمة باسمه فقط.',
    );
    if (pw == null) return;
    try {
      await api('deleteProduct', {'id': p['id'], 'password': pw});
      if (mounted) toast(context, 'تم الحذف');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _adjust(Map<String, dynamic> p) async {
    final v = await promptText(
      context,
      'تعديل كمية «${p['name']}»',
      label: 'الفرق (موجب للإضافة، سالب للخصم)',
      message: 'الكمية الحالية: ${qty(p['quantity'])} ${txt(p['unit'])}',
    );
    if (v == null || n(v) == 0) return;
    try {
      await api('adjustStock', {'id': p['id'], 'delta': n(v)});
      if (mounted) toast(context, 'تم تعديل الكمية');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  static const _cols = ['الكود', 'الاسم', 'سعر الشراء', 'سعر البيع', 'الكمية', 'الوحدة', 'قيمة المخزون'];
  List<String> _row(Map<String, dynamic> p) => [
    txt(p['code']),
    txt(p['name']),
    money(p['price']),
    money(p['sale_price']),
    qty(p['quantity']),
    txt(p['unit']),
    money(n(p['quantity']) * n(p['price'])),
  ];

  @override
  Widget build(BuildContext context) {
    final rows = list;
    final cost = rows.fold(0.0, (a, p) => a + n(p['quantity']) * n(p['price']));
    final sale = rows.fold(0.0, (a, p) => a + n(p['quantity']) * n(p['sale_price']));
    final low = (data ?? []).where(_low).length;

    return PageBody(
      onRefresh: load,
      children: [
        PageHeader(
          title: 'المنتجات والمخزون',
          subtitle: '${data?.length ?? 0} منتج',
          icon: Icons.inventory_2_outlined,
          actions: [
            OutlinedButton.icon(
              onPressed: rows.isEmpty
                  ? null
                  : () => printTable(
                      title: 'المنتجات والمخزون',
                      headers: _cols,
                      rows: [for (final p in rows) _row(p)],
                      totals: [
                        ['عدد المنتجات', intStr(rows.length)],
                        ['قيمة المخزون (تكلفة)', money(cost)],
                        ['قيمة المخزون (بيع)', money(sale)],
                      ],
                    ),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('PDF'),
            ),
            OutlinedButton.icon(
              onPressed: rows.isEmpty ? null : () => copyTable(context, _cols, [for (final p in rows) _row(p)]),
              icon: const Icon(Icons.table_view_outlined),
              label: const Text('نسخ للإكسل'),
            ),
            FilledButton.icon(onPressed: () => _form(), icon: const Icon(Icons.add), label: const Text('منتج جديد')),
          ],
        ),
        StatGrid(
          maxColumns: 3,
          children: [
            StatCard(label: 'قيمة المعروض (تكلفة)', value: money(cost), icon: Icons.warehouse_outlined),
            StatCard(label: 'قيمة المعروض (بيع)', value: money(sale), icon: Icons.sell_outlined, color: Tone.green),
            StatCard(
              label: 'النواقص',
              value: intStr(low),
              icon: Icons.warning_amber_rounded,
              color: low > 0 ? Tone.red : Tone.gold,
            ),
          ],
        ),
        Panel(
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(hintText: 'بحث بالاسم أو الكود', prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => setState(() => search = v),
                ),
              ),
              const SizedBox(width: 10),
              FilterChip(
                label: const Text('النواقص فقط'),
                selected: lowOnly,
                onSelected: (v) => setState(() => lowOnly = v),
              ),
            ],
          ),
        ),
        ErrorBox(error, onRetry: load),
        Panel(
          padding: EdgeInsets.zero,
          child: data == null
              ? (error.isEmpty ? const LoadingView() : const SizedBox.shrink())
              : rows.isEmpty
              ? const EmptyView()
              : isPhone(context)
              ? Column(
                  children: [
                    for (final p in rows)
                      MobileRow(
                        title: txt(p['name']),
                        subtitle:
                            '${txt(p['code']).isEmpty ? '' : '${p['code']} · '}شراء ${money(p['price'])} · بيع ${money(p['sale_price'])}',
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Badge2(
                              '${qty(p['quantity'])} ${txt(p['unit'])}'.trim(),
                              color: _low(p) ? Tone.red : Tone.green,
                            ),
                            _menu(p),
                          ],
                        ),
                        onTap: () => _form(p),
                      ),
                  ],
                )
              : DataGrid(
                  columns: const ['الكود', 'الاسم', 'الشراء', 'البيع', 'الكمية', 'قيمة المخزون', ''],
                  rows: [
                    for (final p in rows)
                      [
                        cell(p['code'], color: Tone.muted),
                        cell(p['name'], bold: true, width: 220),
                        cell(money(p['price'])),
                        cell(money(p['sale_price']), bold: true, color: Gold.c700),
                        cell('${qty(p['quantity'])} ${txt(p['unit'])}', bold: true, color: _low(p) ? Tone.red : null),
                        cell(money(n(p['quantity']) * n(p['price']))),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RowAction(
                              icon: Icons.exposure,
                              tooltip: '± كمية',
                              color: Gold.c700,
                              onPressed: () => _adjust(p),
                            ),
                            RowAction(
                              icon: Icons.edit_outlined,
                              tooltip: 'تعديل',
                              color: Tone.amber,
                              onPressed: () => _form(p),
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

  Widget _menu(Map<String, dynamic> p) => PopupMenuButton<String>(
    padding: EdgeInsets.zero,
    icon: const Icon(Icons.more_horiz, size: 20),
    onSelected: (v) {
      if (v == 'adj') _adjust(p);
      if (v == 'edit') _form(p);
      if (v == 'del') _delete(p);
    },
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'adj', child: Text('± تعديل الكمية')),
      PopupMenuItem(value: 'edit', child: Text('تعديل')),
      PopupMenuItem(value: 'del', child: Text('حذف')),
    ],
  );
}

class _ProductForm extends StatefulWidget {
  const _ProductForm({this.product});
  final Map<String, dynamic>? product;
  @override
  State<_ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<_ProductForm> {
  late final Map<String, TextEditingController> f;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product ?? const {};
    String v(String k) {
      final x = p[k];
      if (x == null) return '';
      if (x is num) return qty(x).replaceAll(',', '');
      return x.toString();
    }

    f = {
      for (final k in ['name', 'code', 'unit', 'price', 'sale_price', 'quantity']) k: TextEditingController(text: v(k)),
    };
  }

  @override
  void dispose() {
    for (final c in f.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => busy = true);
    try {
      final p = widget.product;
      await api('saveProduct', {
        if (p != null) 'id': p['id'],
        'name': f['name']!.text.trim(),
        'code': f['code']!.text.trim(),
        'unit': f['unit']!.text.trim(),
        'price': n(f['price']!.text),
        'sale_price': n(f['sale_price']!.text),
        'quantity': n(f['quantity']!.text),
        // يبقيان في القاعدة دون عرض (كما في نسخة الويب)
        'category': p?['category'] ?? '',
        'min_stock': p?['min_stock'] ?? 0,
      });
      if (!mounted) return;
      toast(context, p == null ? 'تمت إضافة المنتج' : 'تم تحديث المنتج');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final price = n(f['price']!.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Field(label: 'الاسم *', controller: f['name'], autofocus: true),
        const SizedBox(height: 10),
        FormRow(
          minWidth: 200,
          children: [
            Field(label: 'الكود / الباركود', controller: f['code'], ltr: true),
            Field(label: 'الوحدة', controller: f['unit'], hint: 'حبة، كرتون، متر…'),
            Field(label: 'سعر الشراء', controller: f['price'], number: true, onChanged: (_) => setState(() {})),
            Field(
              label: 'سعر البيع',
              controller: f['sale_price'],
              number: true,
              hint: price > 0 ? 'مقترح ${(price * 1.05).toStringAsFixed(2)}' : null,
            ),
            Field(label: 'الكمية', controller: f['quantity'], number: true),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'إن تُرك سعر البيع فارغاً يُحسب تلقائياً: سعر الشراء + 5%.',
          style: TextStyle(fontSize: 12, color: Tone.muted),
        ),
        const SizedBox(height: 16),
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
