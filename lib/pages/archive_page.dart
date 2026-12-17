import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/pdf_print.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// أرشيف المبيعات — الجرد الشهري: نقل الفواتير المسددة من جدول المبيعات
class ArchivePage extends StatefulWidget {
  const ArchivePage({super.key});
  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  List<Map<String, dynamic>>? data;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = asList(await api('archiveLabels'));
      if (mounted)
        setState(() {
          data = r;
          error = '';
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> _archive() async {
    final d = DateTime.now();
    final label = await promptText(
      context,
      'أرشفة الفواتير المسددة',
      initial: '${arabicMonths[d.month - 1]} ${d.year}',
      label: 'اسم الأرشيف',
      message:
          'ستُنقل كل الفواتير النقدية والبنكية والآجلة المسددة بالكامل إلى الأرشيف وتُحذف من المبيعات. '
          'الفواتير غير المسددة أو التي عليها مرتجعات تبقى.',
    );
    if (label == null || !mounted) return;
    final pw = await askPassword(context, 'تأكيد الأرشفة');
    if (pw == null) return;
    try {
      final count = await api('archivePaid', {'label': label, 'password': pw});
      if (!mounted) return;
      toast(context, n(count) > 0 ? 'تمت أرشفة ${intStr(count)} فاتورة' : 'لا توجد فواتير مسددة للأرشفة');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _deleteLabel(String l) async {
    final pw = await askPassword(context, 'حذف الأرشيف «$l» نهائياً', message: 'لا يمكن التراجع عن هذا الحذف.');
    if (pw == null) return;
    try {
      await api('deleteArchive', {'label': l, 'password': pw});
      if (mounted) toast(context, 'تم حذف الأرشيف');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _open(String l) async {
    await showSheet(
      context,
      title: 'أرشيف: $l',
      maxWidth: 1100,
      builder: (c) => _ArchiveView(label: l),
    );
    load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = data;
    return PageBody(
      onRefresh: load,
      children: [
        PageHeader(
          title: 'أرشيف المبيعات',
          subtitle: 'الجرد الشهري: نقل الفواتير المسددة من جدول المبيعات',
          icon: Icons.archive_outlined,
          actions: [
            FilledButton.icon(
              onPressed: _archive,
              icon: const Icon(Icons.inventory_outlined),
              label: const Text('أرشفة الفواتير المسددة'),
            ),
          ],
        ),
        ErrorBox(error, onRetry: load),
        Panel(
          padding: EdgeInsets.zero,
          child: rows == null
              ? (error.isEmpty ? const LoadingView() : const SizedBox.shrink())
              : rows.isEmpty
              ? const EmptyView('لا يوجد أرشيف بعد')
              : DataGrid(
                  columns: const ['الأرشيف', 'عدد الفواتير', 'من', 'إلى', 'الصافي', 'الربح', ''],
                  onTap: (i) => _open(txt(rows[i]['archive_label'])),
                  rows: [
                    for (final a in rows)
                      [
                        cell(a['archive_label'], bold: true),
                        cell(intStr(a['count'])),
                        cell(a['from_date']),
                        cell(a['to_date']),
                        cell(money(a['amount']), bold: true),
                        cell(money(a['profit']), color: Tone.green),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RowAction(
                              icon: Icons.folder_open_outlined,
                              tooltip: 'فتح',
                              color: Gold.c700,
                              onPressed: () => _open(txt(a['archive_label'])),
                            ),
                            RowAction(
                              icon: Icons.delete_outline,
                              tooltip: 'حذف',
                              color: Tone.red,
                              onPressed: () => _deleteLabel(txt(a['archive_label'])),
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

class _ArchiveView extends StatefulWidget {
  const _ArchiveView({required this.label});
  final String label;
  @override
  State<_ArchiveView> createState() => _ArchiveViewState();
}

class _ArchiveViewState extends State<_ArchiveView> {
  List<Map<String, dynamic>>? data;
  String q = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = asList(await api('archived', {'label': widget.label}));
      if (mounted) setState(() => data = r);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _delOne(Map<String, dynamic> s) async {
    final pw = await askPassword(context, 'حذف ${s['invoice_no']} من الأرشيف');
    if (pw == null) return;
    try {
      await api('deleteArchivedSale', {'id': s['id'], 'password': pw});
      if (mounted) toast(context, 'تم الحذف');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _delPaid() async {
    final pw = await askPassword(
      context,
      'حذف المدفوعة من هذا الأرشيف',
      message: 'تُحذف الفواتير النقدية/البنكية فقط، وتبقى الآجلة.',
    );
    if (pw == null) return;
    try {
      final count = await api('deleteArchivedPaid', {'label': widget.label, 'password': pw});
      if (mounted) toast(context, 'حُذفت ${intStr(count)} فاتورة');
      load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  String _items(Map<String, dynamic> s) => (s['items'] as List? ?? const []).map((i) => (i as Map)['name']).join('، ');

  @override
  Widget build(BuildContext context) {
    final all = data;
    if (all == null) return const LoadingView();
    final list = all
        .where((s) => q.isEmpty || txt(s['customer']).contains(q) || txt(s['invoice_no']).contains(q))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 260,
              child: TextField(
                decoration: const InputDecoration(hintText: 'بحث', prefixIcon: Icon(Icons.search)),
                onChanged: (v) => setState(() => q = v.trim()),
              ),
            ),
            OutlinedButton.icon(
              onPressed: list.isEmpty
                  ? null
                  : () => printTable(
                      title: 'أرشيف: ${widget.label}',
                      headers: const ['الفاتورة', 'التاريخ', 'العميل', 'الأصناف', 'الصافي', 'الدفع'],
                      rows: [
                        for (final s in list)
                          [
                            txt(s['invoice_no']),
                            txt(s['date']),
                            txt(s['customer']),
                            _items(s),
                            money(n(s['total']) - n(s['discount'])),
                            txt(s['payment_method']),
                          ],
                      ],
                      totals: [
                        ['عدد الفواتير', intStr(list.length)],
                        ['الصافي', money(list.fold(0.0, (a, s) => a + n(s['total']) - n(s['discount'])))],
                      ],
                    ),
              icon: const Icon(Icons.print_outlined),
              label: const Text('طباعة'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Tone.red),
              onPressed: _delPaid,
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('حذف المدفوعة نقداً/بنكياً'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          const EmptyView()
        else
          DataGrid(
            columns: const ['الفاتورة', 'التاريخ', 'العميل', 'الأصناف', 'الصافي', 'الدفع', ''],
            rows: [
              for (final s in list)
                [
                  cell(s['invoice_no']),
                  cell(s['date']),
                  cell(s['customer']),
                  cell(_items(s), width: 220, color: Tone.muted),
                  cell(money(n(s['total']) - n(s['discount'])), bold: true),
                  PayBadge(method: s['payment_method'], status: s['status']),
                  RowAction(icon: Icons.delete_outline, tooltip: 'حذف', color: Tone.red, onPressed: () => _delOne(s)),
                ],
            ],
          ),
      ],
    );
  }
}
