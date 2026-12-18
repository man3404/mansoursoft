import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

const _statusName = {
  'active': 'فعّال',
  'trial': 'تجربة',
  'new': 'جديد',
  'expired': 'منتهٍ',
  'platform': 'صاحب المنصة'
};
const _statusColor = {
  'active': Tone.green,
  'trial': Tone.blue,
  'new': Tone.blue,
  'expired': Tone.red,
  'platform': Gold.c600,
};

/// لوحة صاحب المنصة: كل الحسابات واشتراكاتها، التمديد، الدفعات، الأسعار وبيانات الدفع
class OwnerPage extends StatefulWidget {
  const OwnerPage({super.key});
  @override
  State<OwnerPage> createState() => _OwnerPageState();
}

class _OwnerPageState extends State<OwnerPage> {
  Map<String, dynamic>? data;
  String error = '';
  String q = '';
  String filter = 'all';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = asMap(await api('ownerAccounts'));
      if (mounted) {
        setState(() {
          data = r;
          error = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  List<Map<String, dynamic>> get accounts {
    final t = q.trim().toLowerCase();
    return asList(data?['accounts']).where((a) {
      final st = txt(a['status']);
      final okF = switch (filter) {
        'active' => st == 'active',
        'trial' => st == 'trial' || st == 'new',
        'expired' => st == 'expired',
        'expiring' =>
          st == 'active' && a['days_left'] != null && n(a['days_left']) <= 7,
        _ => true,
      };
      final okT = t.isEmpty ||
          '${a['tenant']}' == t ||
          txt(a['name']).toLowerCase().contains(t) ||
          txt(a['username']).toLowerCase().contains(t) ||
          txt(a['stores']).toLowerCase().contains(t);
      return okF && okT;
    }).toList();
  }

  Future<void> _extend(Map<String, dynamic> a) async {
    final ok = await showSheet<bool>(
      context,
      title: 'تسجيل دفعة وتمديد — ${a['name']} (#${a['tenant']})',
      icon: Icons.add_card_rounded,
      maxWidth: 640,
      builder: (c) => _ExtendForm(account: a, plans: asList(data?['plans'])),
    );
    if (ok == true) load();
  }

  Future<void> _set(Map<String, dynamic> a) async {
    final ok = await showSheet<bool>(
      context,
      title: 'تعديل الاشتراك — ${a['name']} (#${a['tenant']})',
      icon: Icons.edit_calendar_rounded,
      maxWidth: 560,
      builder: (c) => _SetForm(account: a, plans: asList(data?['plans'])),
    );
    if (ok == true) load();
  }

  Future<void> _payments([Map<String, dynamic>? a]) async {
    await showSheet(
      context,
      title: a == null
          ? 'كل دفعات الاشتراكات'
          : 'دفعات ${a['name']} (#${a['tenant']})',
      icon: Icons.receipt_long_rounded,
      maxWidth: 1000,
      builder: (c) => _PaymentsView(tenant: a?['tenant'] as int?),
    );
    load();
  }

  Future<void> _settings() async {
    final ok = await showSheet<bool>(
      context,
      title: 'الأسعار وبيانات الدفع',
      icon: Icons.tune_rounded,
      maxWidth: 900,
      builder: (c) => const _SettingsForm(),
    );
    if (ok == true) load();
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final st = asMap(d?['stats']);
    final rows = accounts;
    return PageBody(
      onRefresh: load,
      children: [
        PageHeader(
          title: 'لوحة المالك',
          subtitle: 'اشتراكات كل الحسابات المسجّلة في MansourSoft',
          icon: Icons.admin_panel_settings_outlined,
          actions: [
            OutlinedButton.icon(
              onPressed: () => _payments(),
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('كل الدفعات'),
            ),
            FilledButton.icon(
              onPressed: _settings,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('الأسعار وبيانات الدفع'),
            ),
          ],
        ),
        ErrorBox(error, onRetry: load),
        if (d == null && error.isEmpty) const LoadingView(),
        if (d != null) ...[
          StatGrid(
            maxColumns: 4,
            children: [
              StatCard(
                  label: 'الحسابات',
                  value: intStr(st['total']),
                  icon: Icons.storefront_rounded),
              StatCard(
                label: 'اشتراكات فعّالة',
                value: intStr(st['active']),
                icon: Icons.verified_rounded,
                color: Tone.green,
              ),
              StatCard(
                label: 'في التجربة',
                value: intStr(st['trial']),
                icon: Icons.hourglass_top_rounded,
                color: Tone.blue,
              ),
              StatCard(
                  label: 'منتهية',
                  value: intStr(st['expired']),
                  icon: Icons.lock_clock_rounded,
                  color: Tone.red),
              StatCard(
                label: 'تنتهي خلال 7 أيام',
                value: intStr(st['expiring']),
                icon: Icons.notification_important_rounded,
                color: Tone.amber,
              ),
              StatCard(
                label: 'إيراد هذا الشهر',
                value: money(st['revenue_month']),
                icon: Icons.payments_rounded,
                color: Tone.green,
              ),
              StatCard(
                label: 'إجمالي الإيراد',
                value: money(st['revenue_total']),
                icon: Icons.savings_rounded,
                color: Tone.violet,
              ),
            ],
          ),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchField(
                  hint: 'بحث: رقم الحساب أو الاسم أو المستخدم أو المحل',
                  onChanged: (v) => setState(() => q = v),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final f in const [
                      ('all', 'الكل'),
                      ('active', 'فعّال'),
                      ('trial', 'تجربة'),
                      ('expiring', 'ينتهي قريباً'),
                      ('expired', 'منتهٍ'),
                    ])
                      ChoiceChip(
                        label: Text(f.$2),
                        selected: filter == f.$1,
                        onSelected: (_) => setState(() => filter = f.$1),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Panel(
            title: 'الحسابات (${rows.length})',
            icon: Icons.people_alt_rounded,
            padding: EdgeInsets.zero,
            child: rows.isEmpty
                ? const EmptyView()
                : isPhone(context)
                    ? Column(children: [for (final a in rows) _mobile(a)])
                    : DataGrid(
                        columns: const [
                          '#',
                          'صاحب الحساب',
                          'المحل',
                          'مستودعات/مستخدمون',
                          'الخطة',
                          'ينتهي',
                          'الحالة',
                          'آخر بيع',
                          'المدفوع',
                          '',
                        ],
                        rows: [
                          for (final a in rows)
                            [
                              cell(a['tenant'], bold: true, color: Gold.c700),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(txt(a['name']),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  Text(txt(a['username']),
                                      style: const TextStyle(
                                          fontSize: 12, color: Tone.muted)),
                                ],
                              ),
                              cell(a['stores'], width: 160),
                              cell(
                                  '${a['warehouses_count']} / ${a['users_count']}'),
                              cell(
                                  '${a['plan_name']}${txt(a['period_name']).isEmpty ? '' : ' · ${a['period_name']}'}'),
                              cell(a['expires_at']),
                              _statusBadge(a),
                              cell(a['last_sale'], color: Tone.muted),
                              cell(money(a['paid_total']),
                                  bold: n(a['paid_total']) > 0),
                              a['status'] == 'platform'
                                  ? const SizedBox.shrink()
                                  : _actions(a),
                            ],
                        ],
                      ),
          ),
        ],
      ],
    );
  }

  Widget _statusBadge(Map<String, dynamic> a) {
    final st = txt(a['status']);
    final left = a['days_left'];
    var label = _statusName[st] ?? st;
    if ((st == 'active' || st == 'trial') && left != null)
      label = '$label · $left يوم';
    return Badge2(
      label,
      color: st == 'active' && left != null && n(left) <= 7
          ? Tone.amber
          : (_statusColor[st] ?? Tone.stone),
    );
  }

  Widget _actions(Map<String, dynamic> a) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RowAction(
            icon: Icons.add_card_rounded,
            tooltip: 'تسجيل دفعة وتمديد',
            color: Tone.green,
            onPressed: () => _extend(a),
          ),
          RowAction(
            icon: Icons.edit_calendar_rounded,
            tooltip: 'تعديل الاشتراك',
            color: Tone.amber,
            onPressed: () => _set(a),
          ),
          RowAction(
              icon: Icons.receipt_long_rounded,
              tooltip: 'الدفعات',
              color: Tone.blue,
              onPressed: () => _payments(a)),
        ],
      );

  Widget _mobile(Map<String, dynamic> a) => MobileRow(
        title: '#${a['tenant']} · ${txt(a['name'])}',
        subtitle:
            '${txt(a['stores'])} · ${a['plan_name']} · ينتهي ${txt(a['expires_at']).isEmpty ? '—' : a['expires_at']}',
        trailing: _statusBadge(a),
        footer: a['status'] == 'platform'
            ? null
            : Align(
                alignment: AlignmentDirectional.centerEnd, child: _actions(a)),
      );
}

// ═══════════ تسجيل دفعة وتمديد ═══════════
class _ExtendForm extends StatefulWidget {
  const _ExtendForm({required this.account, required this.plans});
  final Map<String, dynamic> account;
  final List<Map<String, dynamic>> plans;
  @override
  State<_ExtendForm> createState() => _ExtendFormState();
}

class _ExtendFormState extends State<_ExtendForm> {
  late String plan;
  String period = 'monthly';
  final count = TextEditingController(text: '1');
  final amount = TextEditingController();
  final reference = TextEditingController();
  final note = TextEditingController();
  String method = 'تحويل بنكي';
  bool amountEdited = false;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final cur = txt(widget.account['plan']);
    plan = widget.plans.any((p) => p['id'] == cur)
        ? cur
        : (widget.plans.isNotEmpty ? txt(widget.plans.first['id']) : '');
    if (widget.account['period'] == 'yearly') period = 'yearly';
    _price();
  }

  @override
  void dispose() {
    for (final c in [count, amount, reference, note]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> get _plan => widget.plans
      .firstWhere((p) => p['id'] == plan, orElse: () => <String, dynamic>{});

  void _price() {
    if (amountEdited) return;
    final c = n(count.text) <= 0 ? 1 : n(count.text);
    amount.text = (n(_plan[period == 'yearly' ? 'yearly' : 'monthly']) * c)
        .toStringAsFixed(2)
        .replaceAll(RegExp(r'\.00$'), '');
  }

  String get _preview {
    final t = todayStr();
    final exp = txt(widget.account['expires_at']);
    final from =
        exp.compareTo(t) >= 0 && widget.account['plan'] != 'trial' ? exp : t;
    final months = (period == 'yearly' ? 12 : 1) *
        (n(count.text) <= 0 ? 1 : n(count.text).round());
    final d = DateTime.parse(from);
    final target = DateTime(d.year, d.month + months, 1);
    final last = DateTime(target.year, target.month + 1, 0).day;
    final to = DateTime(target.year, target.month, d.day > last ? last : d.day);
    return 'يمتد من $from إلى ${dateStr(to)}';
  }

  Future<void> _save() async {
    setState(() => busy = true);
    try {
      final r = asMap(
        await api('ownerExtend', {
          'tenant_id': widget.account['tenant'],
          'plan': plan,
          'period': period,
          'count': n(count.text) <= 0 ? 1 : n(count.text).round(),
          'amount': n(amount.text),
          'method': method,
          'reference': reference.text.trim(),
          'note': note.text.trim(),
        }),
      );
      if (!mounted) return;
      toast(context, 'تم التمديد حتى ${r['expires_at']}');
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
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: Ui.surfaceAlt,
            borderRadius: Ui.r12,
            border: Border.all(color: Ui.border),
          ),
          child: Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              Text(
                'الخطة الحالية: ${widget.account['plan_name']}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                  'تنتهي: ${txt(widget.account['expires_at']).isEmpty ? '—' : widget.account['expires_at']}'),
            ],
          ),
        ),
        FormRow(
          minWidth: 180,
          children: [
            Pick(
              label: 'الخطة',
              value: plan,
              items: [for (final p in widget.plans) txt(p['id'])],
              labels: {
                for (final p in widget.plans) txt(p['id']): txt(p['name'])
              },
              onChanged: (v) => setState(() {
                plan = v;
                _price();
              }),
            ),
            Pick(
              label: 'المدة',
              value: period,
              items: const ['monthly', 'yearly'],
              labels: const {'monthly': 'شهري', 'yearly': 'سنوي'},
              onChanged: (v) => setState(() {
                period = v;
                _price();
              }),
            ),
            Field(
              label: period == 'yearly' ? 'عدد السنوات' : 'عدد الأشهر',
              controller: count,
              number: true,
              onChanged: (_) => setState(_price),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FormRow(
          minWidth: 180,
          children: [
            Field(
              label: 'المبلغ المستلم (ريال)',
              controller: amount,
              number: true,
              onChanged: (_) => amountEdited = true,
            ),
            Pick(
              label: 'طريقة الدفع',
              value: method,
              items: const ['تحويل بنكي', 'كاش', 'أخرى'],
              onChanged: (v) => setState(() => method = v),
            ),
            Field(
                label: 'رقم العملية / المرجع',
                controller: reference,
                ltr: true),
          ],
        ),
        const SizedBox(height: 12),
        Field(label: 'ملاحظة', controller: note),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFECFDF5),
            borderRadius: Ui.r12,
            border: Border.all(color: const Color(0xFFA7F3D0)),
          ),
          child: Row(
            children: [
              const Icon(Icons.event_available_rounded, color: Tone.green),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _preview,
                  style: const TextStyle(
                      color: Tone.green, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
            const SizedBox(width: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Tone.green),
              onPressed: busy || plan.isEmpty ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('تسجيل وتمديد'),
            ),
          ],
        ),
      ],
    );
  }
}

// ═══════════ تعديل مباشر ═══════════
class _SetForm extends StatefulWidget {
  const _SetForm({required this.account, required this.plans});
  final Map<String, dynamic> account;
  final List<Map<String, dynamic>> plans;
  @override
  State<_SetForm> createState() => _SetFormState();
}

class _SetFormState extends State<_SetForm> {
  late String plan = txt(widget.account['plan']).isEmpty
      ? 'trial'
      : txt(widget.account['plan']);
  late String period =
      const ['monthly', 'yearly'].contains(widget.account['period'])
          ? txt(widget.account['period'])
          : 'custom';
  late String expires = txt(widget.account['expires_at']).isEmpty
      ? todayStr()
      : txt(widget.account['expires_at']);
  late final notes = TextEditingController(text: txt(widget.account['notes']));
  bool busy = false;

  @override
  void dispose() {
    notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => busy = true);
    try {
      await api('ownerSetSub', {
        'tenant_id': widget.account['tenant'],
        'plan': plan,
        'period': period,
        'expires_at': expires,
        'notes': notes.text.trim(),
      });
      if (!mounted) return;
      toast(context, 'تم حفظ الاشتراك');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    void addDays(int d) => setState(
        () => expires = dateStr(DateTime.now().add(Duration(days: d))));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('للتصحيح أو منح فترة مجانية — لا تُسجَّل دفعة.',
            style: TextStyle(color: Tone.muted)),
        const SizedBox(height: 14),
        FormRow(
          minWidth: 180,
          children: [
            Pick(
              label: 'الخطة',
              value: plan,
              items: ['trial', for (final p in widget.plans) txt(p['id'])],
              labels: {
                'trial': 'تجربة مجانية',
                for (final p in widget.plans) txt(p['id']): txt(p['name'])
              },
              onChanged: (v) => setState(() => plan = v),
            ),
            Pick(
              label: 'المدة',
              value: period,
              items: const ['monthly', 'yearly', 'custom'],
              labels: const {
                'monthly': 'شهري',
                'yearly': 'سنوي',
                'custom': 'مخصص'
              },
              onChanged: (v) => setState(() => period = v),
            ),
            DateField(
                label: 'ينتهي في',
                value: expires,
                onChanged: (v) => setState(() => expires = v)),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
                label: const Text('+7 أيام من اليوم'),
                onPressed: () => addDays(7)),
            ActionChip(
                label: const Text('+14 يوماً'), onPressed: () => addDays(14)),
            ActionChip(
                label: const Text('+30 يوماً'), onPressed: () => addDays(30)),
            ActionChip(
                label: const Text('إيقاف الآن'), onPressed: () => addDays(-1)),
          ],
        ),
        const SizedBox(height: 12),
        Field(label: 'ملاحظة', controller: notes),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
            const SizedBox(width: 8),
            FilledButton(
                onPressed: busy ? null : _save, child: const Text('حفظ')),
          ],
        ),
      ],
    );
  }
}

// ═══════════ الدفعات ═══════════
class _PaymentsView extends StatefulWidget {
  const _PaymentsView({this.tenant});
  final int? tenant;
  @override
  State<_PaymentsView> createState() => _PaymentsViewState();
}

class _PaymentsViewState extends State<_PaymentsView> {
  List<Map<String, dynamic>>? rows;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = asList(await api('ownerPayments',
          {if (widget.tenant != null) 'tenant_id': widget.tenant}));
      if (mounted) setState(() => rows = r);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    final pw = await askPassword(
      context,
      'حذف دفعة ${money(p['amount'])}',
      message:
          'يُحذف السجل فقط ولا يتغير تاريخ انتهاء الاشتراك — عدّله يدوياً إن لزم.',
    );
    if (pw == null) return;
    try {
      await api('ownerDeletePayment', {'id': p['id'], 'password': pw});
      if (mounted) toast(context, 'تم حذف الدفعة');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = rows;
    if (list == null) return const LoadingView();
    if (list.isEmpty) return const EmptyView('لا توجد دفعات');
    final total = list.fold(0.0, (a, p) => a + n(p['amount']));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatGrid(
          maxColumns: 2,
          children: [
            StatCard(
                label: 'عدد الدفعات',
                value: intStr(list.length),
                icon: Icons.receipt_rounded),
            StatCard(
                label: 'المجموع',
                value: money(total),
                icon: Icons.payments_rounded,
                color: Tone.green),
          ],
        ),
        DataGrid(
          columns: const [
            'التاريخ',
            'الحساب',
            'الخطة',
            'الأشهر',
            'المبلغ',
            'الطريقة',
            'المرجع',
            'من → إلى',
            ''
          ],
          rows: [
            for (final p in list)
              [
                cell(txt(p['created_at']).length >= 16
                    ? txt(p['created_at']).substring(0, 16)
                    : p['created_at']),
                cell('#${p['tenant_id']} ${txt(p['name'])}'),
                cell(
                    '${p['plan']} · ${p['period'] == 'yearly' ? 'سنوي' : 'شهري'}'),
                cell(intStr(p['months'])),
                cell(money(p['amount']), bold: true, color: Tone.green),
                cell(p['method']),
                cell(p['reference']),
                cell('${txt(p['old_expires'])} → ${txt(p['new_expires'])}',
                    color: Tone.muted),
                RowAction(
                    icon: Icons.delete_outline,
                    tooltip: 'حذف',
                    color: Tone.red,
                    onPressed: () => _delete(p)),
              ],
          ],
        ),
      ],
    );
  }
}

// ═══════════ الأسعار وبيانات الدفع ═══════════
class _PlanCtl {
  _PlanCtl(Map<String, dynamic> p, {this.isNew = false})
      : id = TextEditingController(text: txt(p['id'])),
        name = TextEditingController(text: txt(p['name'])),
        monthly = TextEditingController(text: _num(p['monthly'])),
        yearly = TextEditingController(text: _num(p['yearly'])),
        whs = TextEditingController(text: _num(p['max_warehouses'])),
        users = TextEditingController(text: _num(p['max_users']));
  final bool isNew;
  final TextEditingController id, name, monthly, yearly, whs, users;

  static String _num(dynamic v) =>
      n(v) == n(v).roundToDouble() ? n(v).toInt().toString() : n(v).toString();

  Map<String, dynamic> toJson() => {
        'id': id.text.trim(),
        'name': name.text.trim(),
        'monthly': n(monthly.text),
        'yearly': n(yearly.text),
        'max_warehouses': n(whs.text).round(),
        'max_users': n(users.text).round(),
      };

  void dispose() {
    for (final c in [id, name, monthly, yearly, whs, users]) {
      c.dispose();
    }
  }
}

class _SettingsForm extends StatefulWidget {
  const _SettingsForm();
  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> {
  bool loaded = false;
  bool busy = false;
  final trial = TextEditingController();
  final bank = TextEditingController();
  final holder = TextEditingController();
  final iban = TextEditingController();
  final whatsapp = TextEditingController();
  final note = TextEditingController();
  final List<_PlanCtl> plans = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [trial, bank, holder, iban, whatsapp, note]) {
      c.dispose();
    }
    for (final p in plans) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = asMap(await api('ownerSettings'));
      if (!mounted) return;
      setState(() {
        trial.text = '${s['trial_days'] ?? 14}';
        bank.text = txt(s['bank_name']);
        holder.text = txt(s['account_name']);
        iban.text = txt(s['iban']);
        whatsapp.text = txt(s['whatsapp']);
        note.text = txt(s['note']);
        for (final p in asList(s['plans'])) {
          plans.add(_PlanCtl(p));
        }
        loaded = true;
      });
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _save() async {
    setState(() => busy = true);
    try {
      await api('ownerSaveSettings', {
        'trial_days': n(trial.text).round(),
        'bank_name': bank.text,
        'account_name': holder.text,
        'iban': iban.text,
        'whatsapp': whatsapp.text,
        'note': note.text,
        'plans': [for (final p in plans) p.toJson()],
      });
      if (!mounted) return;
      toast(context, 'تم حفظ الإعدادات');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) return const LoadingView();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('بيانات التحويل (تظهر للعملاء في صفحة «اشتراكي»)'),
        FormRow(
          minWidth: 220,
          children: [
            Field(
                label: 'اسم البنك',
                controller: bank,
                prefixIcon: Icons.account_balance_outlined),
            Field(
                label: 'اسم صاحب الحساب',
                controller: holder,
                prefixIcon: Icons.badge_outlined),
            Field(label: 'الآيبان IBAN', controller: iban, ltr: true),
            Field(
                label: 'رقم واتساب (مع رمز الدولة)',
                controller: whatsapp,
                ltr: true,
                hint: '9665XXXXXXXX'),
          ],
        ),
        const SizedBox(height: 12),
        Field(
            label: 'ملاحظة للعملاء',
            controller: note,
            maxLines: 2,
            hint: 'مثال: يُفعَّل الاشتراك خلال ساعات العمل'),
        const SizedBox(height: 12),
        SizedBox(
          width: 220,
          child: Field(
              label: 'أيام التجربة المجانية', controller: trial, number: true),
        ),
        const SizedBox(height: 22),
        SectionLabel(
          'الخطط والأسعار (0 = بلا حد)',
          trailing: TextButton.icon(
            onPressed: () => setState(() => plans.add(_PlanCtl(
                const {'max_warehouses': 0, 'max_users': 0},
                isNew: true))),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('خطة جديدة'),
          ),
        ),
        for (final p in plans)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Ui.surfaceAlt,
              borderRadius: Ui.r12,
              border: Border.all(color: Ui.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FormRow(
                  minWidth: 150,
                  children: [
                    Field(
                        label: 'المعرّف (إنجليزي)',
                        controller: p.id,
                        ltr: true,
                        enabled: p.isNew),
                    Field(label: 'الاسم', controller: p.name),
                    Field(
                        label: 'شهري (ريال)',
                        controller: p.monthly,
                        number: true),
                    Field(
                        label: 'سنوي (ريال)',
                        controller: p.yearly,
                        number: true),
                    Field(
                        label: 'حد المستودعات',
                        controller: p.whs,
                        number: true),
                    Field(
                        label: 'حد المستخدمين',
                        controller: p.users,
                        number: true),
                  ],
                ),
                if (plans.length > 1)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Tone.red),
                      onPressed: () => setState(() {
                        plans.remove(p);
                        p.dispose();
                      }),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('حذف الخطة'),
                    ),
                  ),
              ],
            ),
          ),
        const Text(
          'تغيير الأسعار لا يؤثر على الاشتراكات الحالية حتى تجديدها.',
          style: TextStyle(color: Tone.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
            const SizedBox(width: 8),
            FilledButton(
                onPressed: busy ? null : _save, child: const Text('حفظ')),
          ],
        ),
      ],
    );
  }
}
