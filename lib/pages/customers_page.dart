import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/pdf_print.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});
  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  Map<String, dynamic>? data;
  String error = '';
  String q = '';
  bool debtOnly = false;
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
      final r = asMap(await api('customers', {'search': q}));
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
      title: 'كشف حساب: $name',
      maxWidth: 1100,
      builder: (c) => CustomerStatement(name: name, onChanged: load),
    );
    load();
  }

  static const _cols = ['العميل', 'الجوال', 'الفواتير', 'إجمالي المشتريات', 'الآجل', 'المدفوع', 'الرصيد'];

  @override
  Widget build(BuildContext context) {
    final d = data;
    final rows = asList(d?['rows']).where((r) => !debtOnly || n(r['net_debt']) > 0).toList();
    final st = asMap(d?['stats']);
    List<String> rowText(Map<String, dynamic> r) => [
      txt(r['customer']),
      txt(r['phone']),
      intStr(r['invoices_count']),
      money(r['total_purchases']),
      money(r['total_credit']),
      money(r['total_paid']),
      money(r['net_debt']),
    ];

    return PageBody(
      onRefresh: load,
      children: [
        PageHeader(
          title: 'العملاء والمديونيات',
          subtitle: 'المديونية = صافي الفواتير الآجلة − الدفعات',
          icon: Icons.people_alt_outlined,
          actions: [
            OutlinedButton.icon(
              onPressed: rows.isEmpty
                  ? null
                  : () => printTable(
                      title: 'العملاء والمديونيات',
                      headers: _cols,
                      rows: [for (final r in rows) rowText(r)],
                    ),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('PDF'),
            ),
            OutlinedButton.icon(
              onPressed: rows.isEmpty ? null : () => copyTable(context, _cols, [for (final r in rows) rowText(r)]),
              icon: const Icon(Icons.table_view_outlined),
              label: const Text('نسخ للإكسل'),
            ),
          ],
        ),
        if (d != null)
          StatGrid(
            children: [
              StatCard(label: 'عدد العملاء', value: intStr(st['total_customers']), icon: Icons.people_outline),
              StatCard(
                label: 'العملاء المدينون',
                value: intStr(st['debtors_count']),
                icon: Icons.person_off_outlined,
                color: Tone.red,
              ),
              StatCard(
                label: 'إجمالي الديون',
                value: money(st['total_debt']),
                icon: Icons.account_balance_wallet_outlined,
                color: Tone.red,
              ),
              StatCard(label: 'متوسط الدين', value: money(st['avg_debt']), icon: Icons.calculate_outlined),
            ],
          ),
        Panel(
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 320,
                child: TextField(
                  controller: searchCtl,
                  decoration: const InputDecoration(hintText: 'بحث بالاسم أو الجوال', prefixIcon: Icon(Icons.search)),
                  onSubmitted: (v) {
                    q = v;
                    load();
                  },
                ),
              ),
              OutlinedButton(
                onPressed: () {
                  q = searchCtl.text;
                  load();
                },
                child: const Text('بحث'),
              ),
              FilterChip(
                label: const Text('المدينون فقط'),
                selected: debtOnly,
                onSelected: (v) => setState(() => debtOnly = v),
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
              : isPhone(context)
              ? Column(
                  children: [
                    for (final r in rows)
                      MobileRow(
                        title: txt(r['customer']),
                        subtitle:
                            '${txt(r['phone']).isEmpty ? '' : '${r['phone']} · '}${intStr(r['invoices_count'])} فاتورة · آخرها ${txt(r['last_invoice'])}',
                        trailing: BalanceText(n(r['net_debt'])),
                        onTap: () => _open(txt(r['customer'])),
                      ),
                  ],
                )
              : DataGrid(
                  columns: const [
                    'العميل',
                    'الجوال',
                    'الفواتير',
                    'إجمالي المشتريات',
                    'الآجل',
                    'المدفوع',
                    'الرصيد',
                    'آخر فاتورة',
                  ],
                  onTap: (i) => _open(txt(rows[i]['customer'])),
                  rows: [
                    for (final r in rows)
                      [
                        cell(r['customer'], bold: true),
                        cell(r['phone']),
                        cell(intStr(r['invoices_count'])),
                        cell(money(r['total_purchases'])),
                        cell(money(r['total_credit'])),
                        cell(money(r['total_paid'])),
                        BalanceText(n(r['net_debt'])),
                        cell(r['last_invoice'], color: Tone.muted),
                      ],
                  ],
                ),
        ),
      ],
    );
  }
}

/// كشف حساب العميل: الفواتير والدفعات وتسجيل دفعة جديدة
class CustomerStatement extends StatefulWidget {
  const CustomerStatement({super.key, required this.name, this.onChanged});
  final String name;
  final VoidCallback? onChanged;
  @override
  State<CustomerStatement> createState() => _CustomerStatementState();
}

class _CustomerStatementState extends State<CustomerStatement> {
  late String name = widget.name;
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
      final r = asMap(await api('customer', {'customer': name}));
      if (mounted) setState(() => d = r);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _pay() async {
    if (n(amount.text) <= 0) return;
    setState(() => busy = true);
    try {
      await api('addCustomerPayment', {
        'customer': name,
        'phone': d?['phone'],
        'amount': n(amount.text),
        'payment_type': type,
        'note': note.text.trim(),
        'date': date,
      });
      if (!mounted) return;
      toast(context, 'تم تسجيل الدفعة');
      amount.clear();
      note.clear();
      widget.onChanged?.call();
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _delPay(Map<String, dynamic> p) async {
    final pw = await askPassword(
      context,
      'حذف دفعة',
      message: 'حذف دفعة بقيمة ${money(p['amount'])} بتاريخ ${p['date']}',
    );
    if (pw == null) return;
    try {
      await api('deleteCustomerPayment', {'id': p['id'], 'password': pw});
      if (!mounted) return;
      toast(context, 'تم حذف الدفعة');
      widget.onChanged?.call();
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _rename() async {
    final nameCtl = TextEditingController(text: name);
    final phoneCtl = TextEditingController(text: txt(d?['phone']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تعديل بيانات العميل'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Field(label: 'الاسم', controller: nameCtl),
            const SizedBox(height: 10),
            Field(label: 'الجوال', controller: phoneCtl, ltr: true),
            const SizedBox(height: 8),
            const Text(
              'تغيير الاسم ينقل كل الفواتير والدفعات والمرتجعات إلى الاسم الجديد.',
              style: TextStyle(fontSize: 12, color: Tone.muted),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await api('renameCustomer', {'old_name': name, 'new_name': nameCtl.text.trim(), 'phone': phoneCtl.text.trim()});
      if (!mounted) return;
      toast(context, 'تم الحفظ');
      setState(() => name = nameCtl.text.trim());
      widget.onChanged?.call();
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  void _print() {
    final x = d;
    if (x == null) return;
    printTable(
      title: 'كشف حساب: $name',
      subtitle: 'الجوال: ${txt(x['phone']).isEmpty ? '—' : x['phone']}',
      headers: const ['النوع', 'الرقم', 'التاريخ', 'البيان', 'المبلغ', 'المتبقي'],
      rows: [
        for (final i in asList(x['invoices']))
          [
            'فاتورة',
            txt(i['invoice_no']),
            txt(i['date']),
            txt(i['product_name']),
            money(n(i['total']) - n(i['discount'])),
            isCredit(i['payment_method']) ? money(i['remaining']) : txt(i['payment_method']),
          ],
        for (final p in asList(x['payments']))
          ['دفعة', '', txt(p['date']), '${p['payment_type']} ${txt(p['note'])}'.trim(), money(p['amount']), ''],
      ],
      totals: [
        ['إجمالي الآجل', money(x['total_ajal'])],
        ['إجمالي الدفعات', money(x['total_payments'])],
        [n(x['net_debt']) < 0 ? 'رصيد دائن' : 'المديونية', money(n(x['net_debt']).abs())],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final x = d;
    if (x == null) return const LoadingView();
    final debt = n(x['net_debt']);
    final invoices = asList(x['invoices']);
    final payments = asList(x['payments']);

    final invPanel = Panel(
      title: 'الفواتير (${invoices.length})',
      padding: EdgeInsets.zero,
      child: invoices.isEmpty
          ? const EmptyView()
          : DataGrid(
              columns: const ['الفاتورة', 'التاريخ', 'الأصناف', 'الصافي', 'المتبقي', 'الدفع'],
              rows: [
                for (final i in invoices)
                  [
                    cell(i['invoice_no']),
                    cell(i['date']),
                    cell(i['product_name'], width: 160, color: Tone.muted),
                    cell(money(n(i['total']) - n(i['discount']))),
                    cell(
                      money(i['remaining']),
                      bold: isCredit(i['payment_method']) && n(i['remaining']) > 0,
                      color: isCredit(i['payment_method']) && n(i['remaining']) > 0 ? Tone.red : Tone.muted,
                    ),
                    PayBadge(method: i['payment_method'], status: i['status']),
                  ],
              ],
            ),
    );
    final payPanel = Panel(
      title: 'الدفعات (${payments.length})',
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
                    cell(p['note'], width: 140, color: Tone.muted),
                    p['payment_type'] == 'مرتجع'
                        ? const SizedBox.shrink()
                        : RowAction(
                            icon: Icons.delete_outline,
                            tooltip: 'حذف',
                            color: Tone.red,
                            onPressed: () => _delPay(p),
                          ),
                  ],
              ],
            ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatGrid(
          children: [
            StatCard(label: 'إجمالي الآجل', value: money(x['total_ajal'])),
            StatCard(label: 'إجمالي الدفعات', value: money(x['total_payments']), color: Tone.green),
            StatCard(
              label: debt < 0 ? 'رصيد دائن' : 'المديونية',
              value: money(debt.abs()),
              color: debt > 0 ? Tone.red : Tone.green,
            ),
            StatCard(label: 'الجوال', value: txt(x['phone']).isEmpty ? '—' : txt(x['phone'])),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _rename,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('تعديل الاسم/الجوال'),
            ),
            OutlinedButton.icon(
              onPressed: _print,
              icon: const Icon(Icons.print_outlined),
              label: const Text('طباعة الكشف'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: Gold.c50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Gold.c100),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'تسجيل دفعة',
                style: TextStyle(fontWeight: FontWeight.w800, color: Gold.c900),
              ),
              const SizedBox(height: 10),
              FormRow(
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
                  FilledButton(onPressed: busy ? null : _pay, child: const Text('تسجيل')),
                ],
              ),
            ],
          ),
        ),
        if (MediaQuery.sizeOf(context).width >= 1100)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: invPanel),
              const SizedBox(width: 12),
              Expanded(child: payPanel),
            ],
          )
        else ...[
          invPanel,
          payPanel,
        ],
      ],
    );
  }
}
