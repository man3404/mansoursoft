import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'sale_editor.dart';

/// فاتورة بيع جديدة
class PosPage extends StatefulWidget {
  const PosPage({super.key});
  @override
  State<PosPage> createState() => _PosPageState();
}

class _PosPageState extends State<PosPage> {
  String last = '';

  void _saved(Map<String, dynamic> r) {
    final parts = ['تم حفظ الفاتورة ${r['invoice_no']}'];
    if (n(r['credit_used']) > 0)
      parts.add('استُخدم رصيد دائن ${money(r['credit_used'])}');
    if (n(r['remaining_debt']) > 0)
      parts.add('مديونية العميل الآن ${money(r['remaining_debt'])}');
    if (n(r['remaining_credit']) > 0)
      parts.add('رصيده الدائن ${money(r['remaining_credit'])}');
    // بعد الحفظ: رسالة بالنتيجة ثم الانتقال لصفحة المبيعات
    toast(context, parts.join(' — '));
    AppScope.read(context).go(Pages.sales);
  }

  @override
  Widget build(BuildContext context) {
    final pad = isPhone(context) ? 12.0 : 20.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'فاتورة بيع جديدة',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Gold.c900),
              ),
              Text(
                last.isEmpty
                    ? 'اختر المنتجات وكمياتها، ثم وسيلة الدفع واحفظ'
                    : last,
                style: TextStyle(
                  fontSize: 13,
                  color: last.isEmpty ? Tone.muted : Tone.green,
                  fontWeight: last.isEmpty ? null : FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: SaleEditor(onSaved: _saved)),
      ],
    );
  }
}
