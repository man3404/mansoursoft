import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/pdf_print.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// عرض فاتورة بيع على الشاشة مع زر الطباعة
class InvoiceView extends StatelessWidget {
  const InvoiceView({super.key, required this.sale});
  final Map<String, dynamic> sale;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final wh = app.warehouseById(sale['warehouse_id'] ?? app.wid);
    final items = asList(sale['items']);
    final total = n(sale['total']);
    final discount = n(sale['discount']);
    final net = total - discount;
    final credit = isCredit(sale['payment_method']);
    final remaining = n(sale['remaining']);
    final status = credit ? (remaining > 0 ? 'آجل — غير مسدد' : 'آجل — مسدد') : 'مدفوعة';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Gold.c300),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          txt(wh?['name']).isEmpty ? 'المستودع' : txt(wh?['name']),
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Gold.c900),
                        ),
                        if (txt(wh?['location']).isNotEmpty)
                          Text(txt(wh?['location']), style: const TextStyle(fontSize: 12, color: Tone.muted)),
                      ],
                    ),
                  ),
                ),
                Container(
                  color: Gold.c700,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'فاتورة بيع',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
                      ),
                      const Text(
                        'SALES INVOICE',
                        style: TextStyle(color: Colors.white70, fontSize: 9, letterSpacing: 2),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        txt(sale['invoice_no']),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FormRow(
          minWidth: 260,
          children: [
            _InfoBox('بيانات الفاتورة', [
              ['التاريخ', txt(sale['date'])],
              ['طريقة الدفع', txt(sale['payment_method']).isEmpty ? payCash : txt(sale['payment_method'])],
              ['الحالة', status],
            ]),
            _InfoBox('بيانات العميل', [
              ['الاسم', txt(sale['customer']).isEmpty ? 'عميل نقدي' : txt(sale['customer'])],
              ['الجوال', txt(sale['phone']).isEmpty ? '—' : txt(sale['phone'])],
            ]),
          ],
        ),
        const SizedBox(height: 12),
        DataGrid(
          columns: const ['#', 'الصنف', 'الوحدة', 'الكمية', 'السعر', 'الإجمالي'],
          numeric: const {3, 4, 5},
          rows: [
            for (var i = 0; i < items.length; i++)
              [
                cell(i + 1),
                cell(
                  txt(items[i]['code']).isEmpty ? items[i]['name'] : '${items[i]['name']} (${items[i]['code']})',
                  bold: true,
                  width: 220,
                ),
                cell(items[i]['unit']),
                cell(qty(items[i]['quantity'])),
                cell(money(items[i]['price'])),
                cell(money(items[i]['total']), bold: true),
              ],
          ],
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Container(
            width: 300,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: Gold.c300),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                KV('الإجمالي', money(total)),
                if (discount > 0) KV('الخصم', '− ${money(discount)}'),
                KV('الصافي', money(net), bold: true, color: Gold.c800),
                if (credit) KV('المسدد', money(net - remaining)),
                if (credit) KV('المتبقي', money(remaining), bold: true, color: remaining > 0 ? Tone.red : null),
              ],
            ),
          ),
        ),
        if (txt(sale['notes']).isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 10), child: Text('ملاحظات: ${sale['notes']}')),
      ],
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox(this.title, this.rows);
  final String title;
  final List<List<String>> rows;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border.all(color: Gold.c200),
      borderRadius: BorderRadius.circular(12),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: Gold.c100,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Gold.c900),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(children: [for (final r in rows) KV(r[0], r[1])]),
        ),
      ],
    ),
  );
}

/// يفتح الفاتورة في نافذة مع زر طباعة
Future<void> showInvoice(BuildContext context, Map<String, dynamic> sale) {
  return showSheet(
    context,
    title: 'الفاتورة ${sale['invoice_no']}',
    builder: (c) => InvoiceView(sale: sale),
    actions: (c) => [
      TextButton(onPressed: () => Navigator.pop(c), child: const Text('إغلاق')),
      FilledButton.icon(
        onPressed: () {
          final app = AppScope.read(c);
          printInvoice(sale, warehouse: app.warehouseById(sale['warehouse_id'] ?? app.wid));
        },
        icon: const Icon(Icons.print_outlined),
        label: const Text('طباعة / PDF'),
      ),
    ],
  );
}
