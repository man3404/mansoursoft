import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/pdf_print.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});
  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  Map<String, dynamic>? data;
  String error = '';
  String from = monthStart();
  String to = todayStr();
  String q = '';
  String cat = '';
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
      final r = asMap(await api('expenses', {'date_from': from, 'date_to': to, 'search': q, 'category': cat}));
      if (mounted)
        setState(() {
          data = r;
          error = '';
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  List<String> get cats => (data?['categories'] as List? ?? const []).map((e) => e.toString()).toList();

  Future<void> _form([Map<String, dynamic>? x]) async {
    final saved = await showSheet<bool>(
      context,
      title: x == null ? 'مصروف جديد' : 'تعديل مصروف',
      maxWidth: 560,
      builder: (c) => _ExpenseForm(expense: x, categories: cats),
    );
    if (saved == true) load();
  }

  Future<void> _delete(Map<String, dynamic> x) async {
    final pw = await askPassword(context, 'حذف مصروف', message: '${x['description']} — ${money(x['amount'])}');
    if (pw == null) return;
    try {
      await api('deleteExpense', {'id': x['id'], 'password': pw});
      if (mounted) toast(context, 'تم الحذف');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final rows = asList(d?['rows']);
    final byCat = asList(d?['by_category']);
    final total = n(d?['total']);
    return PageBody(
      onRefresh: load,
      children: [
        PageHeader(
          title: 'المصاريف',
          icon: Icons.payments_outlined,
          actions: [
            OutlinedButton.icon(
              onPressed: rows.isEmpty
                  ? null
                  : () => printTable(
                      title: 'المصاريف',
                      subtitle: 'من $from إلى $to${cat.isEmpty ? '' : ' · $cat'}',
                      headers: const ['التاريخ', 'الوصف', 'التصنيف', 'المبلغ', 'الدفع', 'ملاحظات'],
                      rows: [
                        for (final x in rows)
                          [
                            txt(x['date']),
                            txt(x['description']),
                            txt(x['category']),
                            money(x['amount']),
                            txt(x['payment_method']),
                            txt(x['notes']),
                          ],
                      ],
                      totals: [
                        ['الإجمالي', money(total)],
                      ],
                    ),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('PDF'),
            ),
            FilledButton.icon(onPressed: () => _form(), icon: const Icon(Icons.add), label: const Text('مصروف')),
          ],
        ),
        Panel(
          child: FormRow(
            minWidth: 180,
            children: [
              TextField(
                controller: searchCtl,
                decoration: const InputDecoration(hintText: 'بحث', prefixIcon: Icon(Icons.search)),
                onSubmitted: (v) {
                  q = v;
                  load();
                },
              ),
              Pick(
                label: 'التصنيف',
                value: cat,
                items: ['', ...cats],
                labels: const {'': 'كل التصنيفات'},
                onChanged: (v) {
                  setState(() => cat = v);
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
            ],
          ),
        ),
        if (d != null)
          StatGrid(
            maxColumns: 2,
            children: [
              StatCard(
                label: cat.isEmpty ? 'إجمالي المصاريف في الفترة' : 'إجمالي «$cat» في الفترة',
                value: money(total),
                color: Tone.red,
              ),
              StatCard(label: 'عدد القيود', value: intStr(rows.length)),
            ],
          ),
        if (d != null && cat.isEmpty && byCat.length > 1)
          Panel(
            title: 'حسب التصنيف',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final b in byCat)
                  ActionChip(
                    onPressed: () {
                      setState(() => cat = txt(b['category']));
                      load();
                    },
                    label: Text('${b['category']}  ${money(b['amount'])}  (${pct(n(b['amount']), total)})'),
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
                  columns: const ['التاريخ', 'الوصف', 'التصنيف', 'المبلغ', 'الدفع', 'ملاحظات', ''],
                  rows: [
                    for (final x in rows)
                      [
                        cell(x['date']),
                        cell(x['description'], bold: true, width: 180),
                        cell(x['category']),
                        cell(money(x['amount']), bold: true, color: Tone.red),
                        cell(x['payment_method']),
                        cell(x['notes'], width: 160, color: Tone.muted),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RowAction(
                              icon: Icons.edit_outlined,
                              tooltip: 'تعديل',
                              color: Tone.amber,
                              onPressed: () => _form(x),
                            ),
                            RowAction(
                              icon: Icons.delete_outline,
                              tooltip: 'حذف',
                              color: Tone.red,
                              onPressed: () => _delete(x),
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

class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm({this.expense, required this.categories});
  final Map<String, dynamic>? expense;
  final List<String> categories;
  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  final desc = TextEditingController();
  final amount = TextEditingController();
  final notes = TextEditingController();
  final customCat = TextEditingController();
  String category = '';
  bool custom = false;
  String date = todayStr();
  String method = payCash;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final x = widget.expense;
    if (x != null) {
      desc.text = txt(x['description']);
      amount.text = n(x['amount']).toString().replaceAll(RegExp(r'\.0$'), '');
      notes.text = txt(x['notes']);
      date = txt(x['date']).isEmpty ? todayStr() : txt(x['date']);
      method = x['payment_method'] == payBank ? payBank : payCash;
      category = txt(x['category']);
      if (category.isNotEmpty && !widget.categories.contains(category)) {
        custom = true;
        customCat.text = category;
      }
    }
  }

  @override
  void dispose() {
    for (final c in [desc, amount, notes, customCat]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => busy = true);
    try {
      await api('saveExpense', {
        if (widget.expense != null) 'id': widget.expense!['id'],
        'description': desc.text.trim(),
        'amount': n(amount.text),
        'category': custom ? customCat.text.trim() : category,
        'date': date,
        'payment_method': method,
        'notes': notes.text.trim(),
      });
      if (!mounted) return;
      toast(context, 'تم الحفظ');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Field(label: 'الوصف *', controller: desc, autofocus: true),
        const SizedBox(height: 10),
        FormRow(
          minWidth: 200,
          children: [
            Field(label: 'المبلغ *', controller: amount, number: true),
            DateField(label: 'التاريخ', value: date, onChanged: (v) => setState(() => date = v)),
            custom
                ? Field(
                    label: 'التصنيف',
                    controller: customCat,
                    hint: 'اكتب التصنيف',
                    suffix: IconButton(
                      tooltip: 'العودة للقائمة',
                      icon: const Icon(Icons.list),
                      onPressed: () => setState(() {
                        custom = false;
                        customCat.clear();
                      }),
                    ),
                  )
                : Pick(
                    label: 'التصنيف',
                    value: category,
                    items: ['', ...widget.categories, '__new'],
                    labels: const {'': '— اختر التصنيف —', '__new': '＋ تصنيف جديد…'},
                    onChanged: (v) => setState(() {
                      if (v == '__new') {
                        custom = true;
                      } else {
                        category = v;
                      }
                    }),
                  ),
            Pick(
              label: 'طريقة الدفع',
              value: method,
              items: const [payCash, payBank],
              onChanged: (v) => setState(() => method = v),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Field(label: 'ملاحظات', controller: notes),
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
