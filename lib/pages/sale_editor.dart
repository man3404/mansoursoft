import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/pdf_print.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class _Line {
  _Line({
    required this.productId,
    required this.name,
    required this.code,
    required this.unit,
    required this.cost,
    required double price,
    required double quantity,
  }) : priceCtl = TextEditingController(text: _fmtIn(price)),
       qtyCtl = TextEditingController(text: _fmtIn(quantity));

  final int key = _seq++;
  final int productId;
  final String name;
  final String code;
  final String unit;
  final double cost;
  final TextEditingController priceCtl;
  final TextEditingController qtyCtl;

  double get price => n(priceCtl.text);
  double get quantity => n(qtyCtl.text);
  double get total => price * quantity;

  void dispose() {
    priceCtl.dispose();
    qtyCtl.dispose();
  }

  static int _seq = 1;
}

/// رقم داخل حقل إدخال: 15 بدل 15.0
String _fmtIn(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  var str = v.toStringAsFixed(3).replaceAll(RegExp(r'0+$'), '');
  if (str.endsWith('.')) str = str.substring(0, str.length - 1);
  return str;
}

/// نموذج فاتورة البيع — إنشاء وتعديل، بأصناف متعددة وسجل مشتريات العميل
class SaleEditor extends StatefulWidget {
  const SaleEditor({super.key, this.initial, required this.onSaved, this.onCancel, this.warehouseId});

  /// الفاتورة عند التعديل (كما تعيدها عملية «sale»)
  final Map<String, dynamic>? initial;
  final void Function(Map<String, dynamic> result) onSaved;
  final VoidCallback? onCancel;

  /// مستودع الفاتورة (عند التعديل من «كل المستودعات»)
  final int? warehouseId;

  @override
  State<SaleEditor> createState() => _SaleEditorState();
}

class _SaleEditorState extends State<SaleEditor> {
  List<Map<String, dynamic>> products = [];
  List<Map<String, dynamic>> customers = [];
  final List<_Line> lines = [];

  final customerCtl = TextEditingController();
  final customerFocus = FocusNode();
  final phoneCtl = TextEditingController();
  final discountCtl = TextEditingController();
  final notesCtl = TextEditingController();
  String date = todayStr();
  String method = payCash;
  bool busy = false;

  // إضافة صنف
  final searchCtl = TextEditingController();
  final searchFocus = FocusNode();
  final priceCtl = TextEditingController();
  final countCtl = TextEditingController(text: '1');
  final countFocus = FocusNode();
  Map<String, dynamic>? picked;

  /// كميات الفاتورة الأصلية (عند التعديل) — تُضاف للمتوفر
  final Map<int, double> originalQty = {};

  bool get editing => widget.initial?['id'] != null;

  Map<String, dynamic> _w([Map<String, dynamic> a = const {}]) =>
      widget.warehouseId == null ? a : {'warehouse_id': widget.warehouseId, ...a};

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    if (i != null) {
      customerCtl.text = txt(i['customer']);
      phoneCtl.text = txt(i['phone']);
      date = txt(i['date']).isEmpty ? todayStr() : txt(i['date']);
      if (n(i['discount']) > 0) discountCtl.text = _fmtIn(n(i['discount']));
      method = payOptions.contains(i['payment_method']) ? i['payment_method'] as String : payCash;
      notesCtl.text = txt(i['notes']);
      for (final it in asList(i['items'])) {
        final pid = it['product_id'];
        if (pid is int) originalQty[pid] = (originalQty[pid] ?? 0) + n(it['quantity']);
      }
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([api('products', _w()), api('customerNames', _w())]);
      final ps = asList(r[0]);
      if (!mounted) return;
      setState(() {
        products = ps;
        customers = asList(r[1]);
        final i = widget.initial;
        if (i != null && lines.isEmpty) {
          final byId = {for (final p in ps) p['id']: p};
          for (final it in asList(i['items'])) {
            final pid = it['product_id'];
            if (pid is! int) continue;
            final p = byId[pid];
            lines.add(
              _Line(
                productId: pid,
                name: txt(it['name']),
                code: txt(it['code']),
                unit: txt(it['unit']).isNotEmpty ? txt(it['unit']) : txt(p?['unit']),
                cost: p != null ? n(p['price']) : n(it['cost']),
                price: n(it['price']),
                quantity: n(it['quantity']),
              ),
            );
          }
        }
      });
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _reloadAfterSave() async {
    try {
      final r = await Future.wait([api('products', _w()), api('customerNames', _w())]);
      if (mounted) {
        setState(() {
          products = asList(r[0]);
          customers = asList(r[1]);
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final l in lines) {
      l.dispose();
    }
    customerCtl.dispose();
    customerFocus.dispose();
    phoneCtl.dispose();
    discountCtl.dispose();
    notesCtl.dispose();
    searchCtl.dispose();
    searchFocus.dispose();
    priceCtl.dispose();
    countCtl.dispose();
    countFocus.dispose();
    super.dispose();
  }

  // ── المخزون ──
  double _inCart(int id) => lines.where((l) => l.productId == id).fold(0.0, (a, l) => a + l.quantity);
  double stockOf(int id) {
    final p = products.where((x) => x['id'] == id);
    return p.isEmpty ? 0 : n(p.first['quantity']) + (originalQty[id] ?? 0);
  }

  double available(Map<String, dynamic> p) => stockOf(p['id'] as int) - _inCart(p['id'] as int);

  Iterable<Map<String, dynamic>> _match(String q) {
    final t = q.trim().toLowerCase();
    if (t.isEmpty) return const [];
    return products
        .where((p) => txt(p['name']).toLowerCase().contains(t) || txt(p['code']).toLowerCase().contains(t))
        .take(12);
  }

  void _pick(Map<String, dynamic> p) {
    setState(() {
      picked = p;
      priceCtl.text = _fmtIn(n(p['sale_price']) > 0 ? n(p['sale_price']) : n(p['price']));
      countCtl.text = '1';
    });
    countFocus.requestFocus();
    countCtl.selection = TextSelection(baseOffset: 0, extentOffset: countCtl.text.length);
  }

  /// نفس المنتج بنفس السعر يُجمع، وبسعر مختلف يُضاف سطراً جديداً
  void _addLines(List<(Map<String, dynamic>, double, double)> items) {
    setState(() {
      for (final (p, price, q) in items) {
        if (q <= 0) continue;
        final i = lines.indexWhere((l) => l.productId == p['id'] && l.price == price);
        if (i >= 0) {
          lines[i].qtyCtl.text = _fmtIn(lines[i].quantity + q);
        } else {
          lines.add(
            _Line(
              productId: p['id'] as int,
              name: txt(p['name']),
              code: txt(p['code']),
              unit: txt(p['unit']),
              cost: n(p['price']),
              price: price,
              quantity: q,
            ),
          );
        }
      }
    });
  }

  void _addCurrent() {
    final p = picked;
    if (p == null) {
      toast(context, 'اختر منتجاً أولاً', error: true);
      searchFocus.requestFocus();
      return;
    }
    final q = n(countCtl.text);
    if (q <= 0) {
      toast(context, 'أدخل الكمية', error: true);
      return;
    }
    _addLines([(p, n(priceCtl.text), q)]);
    setState(() {
      picked = null;
      searchCtl.clear();
      priceCtl.clear();
      countCtl.text = '1';
    });
    searchFocus.requestFocus();
  }

  /// Enter في حقل البحث: الباركود المطابق يُضاف مباشرة بكمية 1
  void _onSearchSubmit(String v, VoidCallback selectFirst) {
    final code = v.trim();
    if (code.isEmpty) return;
    final exact = products.where((p) => txt(p['code']).isNotEmpty && txt(p['code']) == code);
    if (exact.isNotEmpty) {
      final p = exact.first;
      _addLines([(p, n(p['sale_price']) > 0 ? n(p['sale_price']) : n(p['price']), 1.0)]);
      searchCtl.clear();
      setState(() => picked = null);
      searchFocus.requestFocus();
      return;
    }
    if (picked != null) {
      _addCurrent();
      return;
    }
    selectFirst();
  }

  void _removeLine(_Line l) {
    setState(() => lines.remove(l));
    l.dispose();
  }

  double get total => lines.fold(0.0, (a, l) => a + l.total);
  double get disc => n(discountCtl.text) < 0 ? 0 : n(discountCtl.text);
  double get net => total - disc;
  double get profit => lines.fold(0.0, (a, l) => a + (l.price - l.cost) * l.quantity) - disc;
  bool get credit => method == payCredit;

  void _reset() {
    for (final l in lines) {
      l.dispose();
    }
    setState(() {
      lines.clear();
      customerCtl.clear();
      phoneCtl.clear();
      discountCtl.clear();
      notesCtl.clear();
      method = payCash;
      picked = null;
      searchCtl.clear();
      priceCtl.clear();
      countCtl.text = '1';
      date = todayStr();
    });
  }

  Future<void> _save({required bool print}) async {
    if (lines.isEmpty) {
      toast(context, 'أضف صنفاً واحداً على الأقل', error: true);
      return;
    }
    if (credit && customerCtl.text.trim().isEmpty) {
      toast(context, 'اسم العميل مطلوب للبيع الآجل', error: true);
      return;
    }
    if (disc > total) {
      toast(context, 'الخصم أكبر من قيمة الفاتورة', error: true);
      return;
    }
    final payload = <String, dynamic>{
      'customer': customerCtl.text.trim(),
      'phone': phoneCtl.text.trim(),
      'date': date,
      'discount': disc,
      'payment_method': method,
      'notes': notesCtl.text.trim(),
      'items': [
        for (final l in lines) {'product_id': l.productId, 'quantity': l.quantity, 'price': l.price},
      ],
    };
    if (editing) {
      final pw = await askPassword(
        context,
        'تأكيد تعديل الفاتورة',
        message: 'سيُعدَّل المخزون بفرق الكميات ويُعاد توزيع دفعات العميل.',
      );
      if (pw == null) return;
      payload['id'] = widget.initial!['id'];
      payload['password'] = pw;
    }
    setState(() => busy = true);
    try {
      final r = asMap(await api(editing ? 'updateSale' : 'createSale', _w(payload)));
      final saleId = editing ? widget.initial!['id'] : r['sale_id'];
      if (!mounted) return;
      toast(context, editing ? 'تم حفظ التعديل' : 'تم حفظ الفاتورة ${r['invoice_no']}');
      if (!editing) {
        _reset();
        _reloadAfterSave();
      }
      if (print) {
        final sale = asMap(await api('sale', _w({'id': saleId})));
        if (!mounted) return;
        final app = AppScope.read(context);
        await printInvoice(sale, warehouse: app.warehouseById(sale['warehouse_id'] ?? app.wid));
      }
      widget.onSaved(r);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _cancel() async {
    if (editing) {
      widget.onCancel?.call();
      return;
    }
    if (lines.isNotEmpty &&
        !await confirmDialog(context, 'إلغاء الفاتورة', message: 'سيُمسح كل ما أدخلته في هذه الفاتورة.')) {
      return;
    }
    _reset();
  }

  Future<void> _openStock() async {
    final chosen = await showSheet<List<(Map<String, dynamic>, double, double)>>(
      context,
      title: 'اختيار من المخزون',
      maxWidth: 1000,
      builder: (c) => _StockPicker(products: products, available: available),
    );
    if (chosen != null && chosen.isNotEmpty) {
      _addLines(chosen);
      if (mounted) toast(context, 'أُضيف ${chosen.length} صنف');
    }
  }

  void _openHistory() {
    showSheet(
      context,
      title: 'سجل مشتريات العميل',
      builder: (c) => CustomerHistory(
        customer: customerCtl.text,
        excludeSale: widget.initial?['id'] as int?,
        warehouseId: widget.warehouseId,
      ),
    );
  }

  // ═══ الواجهة ═══
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1250;
    final phone = isPhone(context);
    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section(
          'معلومات الفاتورة',
          icon: Icons.person_outline_rounded,
          trailing: txt(widget.initial?['invoice_no']),
          child: _infoFields(),
        ),
        _section(
          'المنتجات',
          icon: Icons.shopping_basket_outlined,
          trailing: '${lines.length} صنف',
          child: _productsArea(),
        ),
        _section('ملخص الفاتورة', icon: Icons.calculate_outlined, child: _summary()),
        Field(label: 'ملاحظة', controller: notesCtl),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
              onPressed: busy ? null : () => _save(print: false),
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(editing ? 'حفظ التعديل' : 'حفظ الفاتورة'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _save(print: true),
              icon: const Icon(Icons.print_outlined),
              label: const Text('حفظ وطباعة'),
            ),
            OutlinedButton.icon(
              onPressed: _cancel,
              icon: const Icon(Icons.close),
              label: Text(editing ? 'إلغاء' : 'مسح'),
            ),
            if (!wide)
              OutlinedButton.icon(
                onPressed: customerCtl.text.trim().isEmpty ? null : _openHistory,
                icon: const Icon(Icons.history),
                label: const Text('سجل العميل'),
              ),
          ],
        ),
        if (phone && !editing) const SizedBox(height: 70),
      ],
    );

    final scroll = SingleChildScrollView(
      padding: EdgeInsets.all(phone ? 12 : 20),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: form),
                const SizedBox(width: 16),
                SizedBox(
                  width: 360,
                  child: Container(
                    decoration: Ui.card(),
                    clipBehavior: Clip.antiAlias,
                    child: CustomerHistory(
                      customer: customerCtl.text,
                      excludeSale: widget.initial?['id'] as int?,
                      warehouseId: widget.warehouseId,
                    ),
                  ),
                ),
              ],
            )
          : form,
    );

    if (!(phone && !editing)) return scroll;
    // الجوال: شريط ثابت بالأسفل فيه الإجمالي وزر الحفظ
    return Column(
      children: [
        Expanded(child: scroll),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Gold.c200)),
            boxShadow: [BoxShadow(color: Color(0x10000000), blurRadius: 12, offset: Offset(0, -3))],
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${lines.length} صنف · ${payLabel[method]}',
                        style: const TextStyle(fontSize: 12, color: Tone.muted),
                      ),
                      Text(
                        money(net),
                        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Gold.c900),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    minimumSize: const Size(130, 48),
                  ),
                  onPressed: busy ? null : () => _save(print: false),
                  child: const Text('حفظ الفاتورة'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _section(String title, {String trailing = '', required Widget child, IconData icon = Icons.info_outline}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: Ui.card(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Ui.border)),
            ),
            child: Row(
              children: [
                IconChip(icon, size: 32),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: Ui.text),
                ),
                const Spacer(),
                if (trailing.isNotEmpty) Badge2(trailing, color: Gold.c600),
              ],
            ),
          ),
          Padding(padding: const EdgeInsets.all(16), child: child),
        ],
      ),
    );
  }

  Widget _infoFields() {
    return FormRow(
      minWidth: 200,
      children: [
        RawAutocomplete<Map<String, dynamic>>(
          textEditingController: customerCtl,
          focusNode: customerFocus,
          optionsBuilder: (v) {
            final t = v.text.trim().toLowerCase();
            if (t.isEmpty) return const Iterable<Map<String, dynamic>>.empty();
            return customers.where((c) => txt(c['customer']).toLowerCase().contains(t)).take(10);
          },
          displayStringForOption: (c) => txt(c['customer']),
          onSelected: (c) {
            if (txt(c['phone']).isNotEmpty) phoneCtl.text = txt(c['phone']);
            setState(() {});
          },
          fieldViewBuilder: (context, ctl, focus, submit) => TextField(
            controller: ctl,
            focusNode: focus,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: credit ? 'العميل (مطلوب للآجل)' : 'العميل', hintText: 'عميل نقدي'),
          ),
          optionsViewBuilder: (context, onSelected, options) => _Options<Map<String, dynamic>>(
            options: options,
            onSelected: onSelected,
            title: (c) => txt(c['customer']),
            subtitle: (c) => txt(c['phone']),
          ),
        ),
        Field(label: 'الجوال', controller: phoneCtl, ltr: true),
        DateField(label: 'التاريخ', value: date, onChanged: (v) => setState(() => date = v)),
      ],
    );
  }

  Widget _productsArea() {
    final p = picked;
    final over = p != null && n(countCtl.text) > available(p);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RawAutocomplete<Map<String, dynamic>>(
          textEditingController: searchCtl,
          focusNode: searchFocus,
          optionsBuilder: (v) {
            if (picked != null && v.text == txt(picked!['name'])) return const Iterable<Map<String, dynamic>>.empty();
            return _match(v.text);
          },
          displayStringForOption: (p) => txt(p['name']),
          onSelected: _pick,
          fieldViewBuilder: (context, ctl, focus, submit) => TextField(
            controller: ctl,
            focusNode: focus,
            autofocus: !editing,
            onChanged: (_) {
              if (picked != null) setState(() => picked = null);
            },
            onSubmitted: (v) => _onSearchSubmit(v, submit),
            decoration: const InputDecoration(
              labelText: 'المنتج',
              hintText: 'اكتب اسم المنتج أو الكود أو امسح الباركود',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          optionsViewBuilder: (context, onSelected, options) => _Options<Map<String, dynamic>>(
            options: options,
            onSelected: onSelected,
            title: (x) => '${x['name']}   ${txt(x['code'])}',
            subtitle: (x) => 'متوفر ${qty(available(x))} ${txt(x['unit'])}',
            trailing: (x) => money(x['sale_price']),
          ),
        ),
        const SizedBox(height: 10),
        FormRow(
          minWidth: 150,
          children: [
            Field(
              label: 'سعر البيع',
              controller: priceCtl,
              number: true,
              enabled: p != null,
              onSubmitted: (_) => countFocus.requestFocus(),
            ),
            Field(
              label: 'الكمية',
              controller: countCtl,
              number: true,
              enabled: p != null,
              focusNode: countFocus,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _addCurrent(),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
              onPressed: p == null ? null : _addCurrent,
              icon: const Icon(Icons.add),
              label: const Text('إضافة'),
            ),
            OutlinedButton.icon(
              onPressed: _openStock,
              icon: const Icon(Icons.inventory_2_outlined),
              label: const Text('من المخزون'),
            ),
          ],
        ),
        if (p != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'المتوفر من «${p['name']}»: ${qty(available(p))} ${txt(p['unit'])}${over ? ' — الكمية أكبر من المخزون' : ''}',
              style: TextStyle(
                fontSize: 12,
                color: over ? Tone.red : Tone.muted,
                fontWeight: over ? FontWeight.w700 : null,
              ),
            ),
          ),
        const SizedBox(height: 12),
        _cart(),
      ],
    );
  }

  Widget _cart() {
    if (lines.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 28),
        decoration: BoxDecoration(
          color: Ui.surfaceAlt,
          borderRadius: Ui.r12,
          border: Border.all(color: Ui.border),
        ),
        child: const Column(
          children: [
            Icon(Icons.add_shopping_cart_rounded, color: Ui.faint, size: 34),
            SizedBox(height: 8),
            Text('لا توجد أصناف — أضف منتجاً أو اختر من المخزون', style: TextStyle(color: Tone.muted)),
          ],
        ),
      );
    }
    return Column(children: [for (var i = 0; i < lines.length; i++) _lineTile(i, lines[i])]);
  }

  Widget _lineTile(int i, _Line l) {
    final over = _inCart(l.productId) > stockOf(l.productId);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: over ? const Color(0xFFFEF2F2) : Ui.surface,
        borderRadius: Ui.r12,
        border: Border.all(color: over ? const Color(0xFFFECACA) : Ui.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Gold.c100, shape: BoxShape.circle),
                child: Text(
                  '${i + 1}',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Gold.c800, fontSize: 12.5),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${l.name}${l.unit.isNotEmpty ? '  (${l.unit})' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${l.code.isNotEmpty ? '${l.code} · ' : ''}المخزون ${qty(stockOf(l.productId))}${over ? ' — الكمية أكبر من المخزون' : ''}',
                      style: TextStyle(fontSize: 11.5, color: over ? Tone.red : Tone.muted),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _removeLine(l),
                icon: const Icon(Icons.delete_outline, color: Tone.red),
                tooltip: 'حذف',
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Field(label: 'السعر', controller: l.priceCtl, number: true, onChanged: (_) => setState(() {})),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                onPressed: () => setState(() => l.qtyCtl.text = _fmtIn(l.quantity - 1 < 0 ? 0.0 : l.quantity - 1)),
                icon: const Icon(Icons.remove, size: 18),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 90,
                child: Field(label: 'الكمية', controller: l.qtyCtl, number: true, onChanged: (_) => setState(() {})),
              ),
              const SizedBox(width: 4),
              IconButton.outlined(
                onPressed: () => setState(() => l.qtyCtl.text = _fmtIn(l.quantity + 1)),
                icon: const Icon(Icons.add, size: 18),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 100,
                child: Text(
                  money(l.total),
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summary() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormRow(
          minWidth: 170,
          children: [
            _sumBox('الإجمالي', money(total), Gold.c700),
            Field(
              label: 'الخصم',
              controller: discountCtl,
              number: true,
              hint: '0.00',
              onChanged: (_) => setState(() {}),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(gradient: Ui.goldGradient, borderRadius: Ui.r12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'المطلوب دفعه',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      money(net),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        fontFeatures: Ui.tabular,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Pick(
              label: 'وسيلة الدفع',
              value: method,
              items: payOptions,
              labels: payLabel,
              onChanged: (v) => setState(() => method = v),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            Text('الربح المتوقع: ${money(profit)}', style: const TextStyle(fontSize: 12, color: Tone.muted)),
            if (credit)
              const Text(
                'تُضاف القيمة لمديونية العميل، ويُخصم رصيده الدائن تلقائياً إن وُجد.',
                style: TextStyle(fontSize: 12, color: Tone.amber),
              ),
          ],
        ),
      ],
    );
  }

  Widget _sumBox(String label, String value, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Tone.muted),
      ),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          value,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color, fontFeatures: Ui.tabular),
        ),
      ),
    ],
  );
}

/// قائمة اقتراحات الإكمال التلقائي
class _Options<T extends Object> extends StatelessWidget {
  const _Options({required this.options, required this.onSelected, required this.title, this.subtitle, this.trailing});
  final Iterable<T> options;
  final AutocompleteOnSelected<T> onSelected;
  final String Function(T) title;
  final String Function(T)? subtitle;
  final String Function(T)? trailing;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300, maxWidth: 520),
          child: ListView(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              for (final o in options)
                ListTile(
                  dense: true,
                  title: Text(title(o), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: subtitle == null || subtitle!(o).isEmpty ? null : Text(subtitle!(o)),
                  trailing: trailing == null
                      ? null
                      : Text(
                          trailing!(o),
                          style: const TextStyle(fontWeight: FontWeight.w800, color: Gold.c700),
                        ),
                  onTap: () => onSelected(o),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// الاختيار من المخزون — تحديد عدة منتجات بكمياتها وإضافتها دفعة واحدة
class _StockPicker extends StatefulWidget {
  const _StockPicker({required this.products, required this.available});
  final List<Map<String, dynamic>> products;
  final double Function(Map<String, dynamic>) available;
  @override
  State<_StockPicker> createState() => _StockPickerState();
}

class _StockPickerState extends State<_StockPicker> {
  String q = '';

  /// المنتج المحدد ← (السعر، الكمية)
  final Map<int, (TextEditingController, TextEditingController)> sel = {};

  @override
  void dispose() {
    for (final v in sel.values) {
      v.$1.dispose();
      v.$2.dispose();
    }
    super.dispose();
  }

  void _toggle(Map<String, dynamic> p) {
    final id = p['id'] as int;
    setState(() {
      final old = sel.remove(id);
      if (old != null) {
        old.$1.dispose();
        old.$2.dispose();
      } else {
        final price = n(p['sale_price']) > 0 ? n(p['sale_price']) : n(p['price']);
        sel[id] = (TextEditingController(text: _fmtIn(price)), TextEditingController(text: '1'));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = q.trim().toLowerCase();
    final list = widget.products
        .where((p) => t.isEmpty || txt(p['name']).toLowerCase().contains(t) || txt(p['code']).toLowerCase().contains(t))
        .toList();
    final chosen = <(Map<String, dynamic>, double, double)>[];
    for (final p in widget.products) {
      final v = sel[p['id']];
      if (v != null && n(v.$2.text) > 0) chosen.add((p, n(v.$1.text), n(v.$2.text)));
    }
    final sum = chosen.fold(0.0, (a, x) => a + x.$2 * x.$3);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          autofocus: true,
          decoration: const InputDecoration(hintText: 'بحث بالاسم أو الكود', prefixIcon: Icon(Icons.search)),
          onChanged: (v) => setState(() => q = v),
        ),
        const SizedBox(height: 10),
        if (widget.products.isEmpty) const LoadingView() else if (list.isEmpty) const EmptyView(),
        for (final p in list.take(200))
          Builder(
            builder: (context) {
              final id = p['id'] as int;
              final s = sel[id];
              final av = widget.available(p);
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: s != null ? const Color(0xFFECFDF5) : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: s != null ? const Color(0xFFA7F3D0) : Gold.c100),
                ),
                child: Column(
                  children: [
                    CheckboxListTile(
                      value: s != null,
                      onChanged: (_) => _toggle(p),
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                      title: Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        '${txt(p['code'])}  ·  متوفر ${qty(av)} ${txt(p['unit'])}',
                        style: TextStyle(color: av <= 0 ? Tone.red : Tone.muted),
                      ),
                      secondary: Text(
                        money(p['sale_price']),
                        style: const TextStyle(color: Gold.c700, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (s != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Field(
                                label: 'سعر البيع',
                                controller: s.$1,
                                number: true,
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Field(
                                label: 'الكمية',
                                controller: s.$2,
                                number: true,
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                'المحدد: ${chosen.length} · ${money(sum)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            const SizedBox(width: 6),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
              onPressed: chosen.isEmpty ? null : () => Navigator.pop(context, chosen),
              icon: const Icon(Icons.add),
              label: Text('إضافة المحدد (${chosen.length})'),
            ),
          ],
        ),
      ],
    );
  }
}

/// سجل مشتريات العميل: كل الأصناف التي اشتراها سابقاً
class CustomerHistory extends StatefulWidget {
  const CustomerHistory({super.key, required this.customer, this.excludeSale, this.warehouseId});
  final String customer;
  final int? excludeSale;
  final int? warehouseId;
  @override
  State<CustomerHistory> createState() => _CustomerHistoryState();
}

class _CustomerHistoryState extends State<CustomerHistory> {
  Map<String, dynamic>? data;
  bool loading = false;
  Timer? _t;

  String get name => widget.customer.trim();

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(CustomerHistory old) {
    super.didUpdateWidget(old);
    if (old.customer.trim() != name) _schedule();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _schedule() {
    _t?.cancel();
    if (name.isEmpty || name == 'عميل نقدي') {
      if (data != null) setState(() => data = null);
      return;
    }
    _t = Timer(const Duration(milliseconds: 400), _load);
  }

  Future<void> _load() async {
    final who = name;
    setState(() => loading = true);
    try {
      final r = await api('customerHistory', {
        if (widget.warehouseId != null) 'warehouse_id': widget.warehouseId,
        'customer': who,
        'exclude_sale': widget.excludeSale ?? 0,
      });
      if (mounted && who == name) setState(() => data = r == null ? null : asMap(r));
    } catch (_) {
      if (mounted) setState(() => data = null);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    Widget body;
    if (name.isEmpty || name == 'عميل نقدي') {
      body = const EmptyView('اختر عميلاً لعرض سجله');
    } else if (loading && d == null) {
      body = const LoadingView();
    } else if (d == null) {
      body = const EmptyView();
    } else {
      final items = asList(d['items']);
      final debt = n(d['net_debt']);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Gold.c50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Gold.c200),
            ),
            child: Column(
              children: [
                Text(
                  '${d['customer']}',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Gold.c900),
                ),
                const SizedBox(height: 4),
                Text(
                  '${d['invoices_count']} فاتورة · إجمالي ${money(d['total'])}',
                  style: const TextStyle(color: Tone.stone),
                ),
                if (debt.abs() > 0.004)
                  Text(
                    '${debt > 0 ? 'عليه' : 'رصيد دائن'} ${money(debt.abs())}',
                    style: TextStyle(fontWeight: FontWeight.w800, color: debt > 0 ? Tone.red : Tone.green),
                  ),
              ],
            ),
          ),
          if (items.isEmpty) const EmptyView('عميل جديد — لا مشتريات سابقة'),
          for (final it in items.take(150))
            ListTile(
              dense: true,
              title: Text('${it['name']}', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${it['date']} · ${qty(it['quantity'])} ${txt(it['unit'])} × ${money(it['price'])}'),
              trailing: Text(money(it['total']), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Gold.c100)),
          ),
          child: const Row(
            children: [
              Icon(Icons.history, color: Gold.c700, size: 20),
              SizedBox(width: 6),
              Text(
                'سجل مشتريات العميل',
                style: TextStyle(fontWeight: FontWeight.w800, color: Gold.c800),
              ),
            ],
          ),
        ),
        body,
      ],
    );
  }
}
