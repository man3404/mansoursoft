import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final admin = AppScope.of(context).isAdmin;
    final cards = <Widget>[
      const _PasswordCard(),
      if (admin) const _WarehousesCard(),
      if (admin) const _UsersCard(),
      _HealthCard(admin: admin),
    ];
    return PageBody(
      children: [
        const PageHeader(title: 'الإعدادات', icon: Icons.settings_outlined),
        LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth < 1000) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: cards);
            final left = <Widget>[], right = <Widget>[];
            for (var i = 0; i < cards.length; i++) {
              (i.isEven ? left : right).add(cards[i]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PasswordCard extends StatefulWidget {
  const _PasswordCard();
  @override
  State<_PasswordCard> createState() => _PasswordCardState();
}

class _PasswordCardState extends State<_PasswordCard> {
  final old = TextEditingController();
  final pw = TextEditingController();
  final confirm = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    old.dispose();
    pw.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (old.text.isEmpty || pw.text.isEmpty) return;
    if (pw.text != confirm.text) {
      toast(context, 'كلمتا المرور غير متطابقتين', error: true);
      return;
    }
    setState(() => busy = true);
    try {
      await api('changePassword', {'old': old.text, 'new': pw.text});
      if (!mounted) return;
      toast(context, 'تم تغيير كلمة المرور');
      old.clear();
      pw.clear();
      confirm.clear();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: 'تغيير كلمة المرور',
      icon: Icons.lock_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'كلمة مرور صاحب الحساب هي نفسها كلمة مرور قفل التعديل والحذف.',
            style: TextStyle(fontSize: 12, color: Tone.muted),
          ),
          const SizedBox(height: 12),
          Field(label: 'الحالية', controller: old, obscure: true),
          const SizedBox(height: 10),
          Field(label: 'الجديدة', controller: pw, obscure: true),
          const SizedBox(height: 10),
          Field(label: 'تأكيد الجديدة', controller: confirm, obscure: true, onSubmitted: (_) => _save()),
          const SizedBox(height: 14),
          FilledButton(onPressed: busy ? null : _save, child: const Text('حفظ')),
        ],
      ),
    );
  }
}

class _WarehousesCard extends StatelessWidget {
  const _WarehousesCard();

  Future<void> _form(BuildContext context, [Map<String, dynamic>? w]) async {
    final app = AppScope.read(context);
    final name = TextEditingController(text: txt(w?['name']));
    final loc = TextEditingController(text: txt(w?['location']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(w == null ? 'مستودع جديد' : 'تعديل مستودع'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Field(label: 'الاسم', controller: name, autofocus: true),
            const SizedBox(height: 10),
            Field(label: 'الموقع', controller: loc),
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
      await api('saveWarehouse', {if (w != null) 'id': w['id'], 'name': name.text.trim(), 'location': loc.text.trim()});
      if (context.mounted) toast(context, 'تم الحفظ');
      await app.loadWarehouses();
    } catch (e) {
      if (context.mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _delete(BuildContext context, Map<String, dynamic> w) async {
    final app = AppScope.read(context);
    final pw = await askPassword(
      context,
      'حذف المستودع «${w['name']}»',
      message: 'سيُحذف المستودع مع كل منتجاته وفواتيره ومصاريفه نهائياً!',
    );
    if (pw == null) return;
    try {
      await api('deleteWarehouse', {'id': w['id'], 'password': pw});
      if (context.mounted) toast(context, 'تم الحذف');
      await app.loadWarehouses();
    } catch (e) {
      if (context.mounted) toast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Panel(
      title: 'المستودعات',
      icon: Icons.warehouse_outlined,
      actions: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(40, 36)),
          onPressed: () => _form(context),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('مستودع'),
        ),
      ],
      child: Column(
        children: [
          for (final w in app.warehouses)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${w['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: txt(w['location']).isEmpty ? null : Text(txt(w['location'])),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RowAction(
                    icon: Icons.edit_outlined,
                    tooltip: 'تعديل',
                    color: Tone.amber,
                    onPressed: () => _form(context, w),
                  ),
                  RowAction(
                    icon: Icons.delete_outline,
                    tooltip: 'حذف',
                    color: Tone.red,
                    onPressed: () => _delete(context, w),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _UsersCard extends StatefulWidget {
  const _UsersCard();
  @override
  State<_UsersCard> createState() => _UsersCardState();
}

class _UsersCardState extends State<_UsersCard> {
  List<Map<String, dynamic>>? users;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = asList(await api('users'));
      if (mounted) setState(() => users = r);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _form([Map<String, dynamic>? u]) async {
    final username = TextEditingController(text: txt(u?['username']));
    final name = TextEditingController(text: txt(u?['name']));
    final pw = TextEditingController();
    var role = u?['role'] == 'admin' ? 'admin' : 'user';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(u == null ? 'مستخدم جديد' : 'تعديل مستخدم'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Field(label: 'اسم الدخول', controller: username, ltr: true),
              const SizedBox(height: 10),
              Field(label: 'الاسم الظاهر', controller: name),
              const SizedBox(height: 10),
              Pick(
                label: 'الصلاحية',
                value: role,
                items: const ['user', 'admin'],
                labels: const {'user': 'مستخدم', 'admin': 'مشرف'},
                onChanged: (v) => set(() => role = v),
              ),
              const SizedBox(height: 10),
              Field(
                label: u == null ? 'كلمة المرور' : 'كلمة مرور جديدة (اتركها فارغة للإبقاء)',
                controller: pw,
                obscure: true,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await api('saveUser', {
        if (u != null) 'id': u['id'],
        'username': username.text.trim(),
        'name': name.text.trim(),
        'role': role,
        'password': pw.text,
      });
      if (mounted) toast(context, 'تم الحفظ');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> u) async {
    final pw = await askPassword(context, 'حذف المستخدم ${u['username']}');
    if (pw == null) return;
    try {
      await api('deleteUser', {'id': u['id'], 'password': pw});
      if (mounted) toast(context, 'تم الحذف');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = users;
    return Panel(
      title: 'مستخدمو حسابك',
      icon: Icons.group_outlined,
      actions: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(40, 36)),
          onPressed: () => _form(),
          icon: const Icon(Icons.person_add_alt, size: 18),
          label: const Text('مستخدم'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'المستخدمون الذين تضيفهم هنا يعملون داخل حسابك على نفس المستودعات والبيانات.',
            style: TextStyle(fontSize: 12, color: Tone.muted),
          ),
          if (list == null) const LoadingView() else if (list.isEmpty) const EmptyView(),
          for (final u in list ?? const <Map<String, dynamic>>[])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${u['name']}'.isEmpty ? '${u['username']}' : '${u['name']}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('${u['username']} · ${u['role'] == 'admin' ? 'مشرف' : 'مستخدم'}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RowAction(icon: Icons.edit_outlined, tooltip: 'تعديل', color: Tone.amber, onPressed: () => _form(u)),
                  if (u['is_owner'] == true)
                    const Badge2('صاحب الحساب', color: Gold.c600)
                  else
                    RowAction(icon: Icons.delete_outline, tooltip: 'حذف', color: Tone.red, onPressed: () => _delete(u)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _HealthCard extends StatefulWidget {
  const _HealthCard({required this.admin});
  final bool admin;
  @override
  State<_HealthCard> createState() => _HealthCardState();
}

class _HealthCardState extends State<_HealthCard> {
  Map<String, dynamic>? d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = asMap(await api('health'));
      if (mounted) setState(() => d = r);
    } catch (_) {}
  }

  Future<void> _purge() async {
    final pw = await askPassword(
      context,
      'تنظيف الدفعات التلقائية القديمة',
      message: 'يحذف قيود «دفعة تلقائية» و«سداد فاتورة» التي كانت تولّد رصيداً دائناً وهمياً، ثم يعيد توزيع الدفعات.',
    );
    if (pw == null) return;
    try {
      final count = await api('purgeAutoPayments', {'password': pw});
      if (mounted) toast(context, 'تم حذف ${intStr(count)} قيد');
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = d;
    return Panel(
      title: 'معلومات الحساب',
      icon: Icons.info_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (x == null) const LoadingView(),
          if (x != null) ...[
            KV('رقم الحساب', txt(x['account_id']), bold: true, color: Gold.c700),
            KV('المستودعات', txt(x['warehouses_count'])),
            KV('المستخدمون', txt(x['users_count'])),
            if (x['database'] != null) ...[
              KV('القاعدة', txt(x['database'])),
              KV('الحجم', txt(x['size'])),
              KV('الإصدار', txt(x['version']).split(',').first),
            ],
          ],
          if (widget.admin) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _purge,
              icon: const Icon(Icons.cleaning_services_outlined),
              label: const Text('تنظيف الدفعات التلقائية القديمة'),
            ),
          ],
        ],
      ),
    );
  }
}
