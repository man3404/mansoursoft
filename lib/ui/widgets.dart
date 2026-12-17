import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import 'theme.dart';

// ═══════════════════════════════════════════════
//  مكوّنات الواجهة الموحّدة — MansourSoft
// ═══════════════════════════════════════════════

/// عرض الشاشة الحالي
bool isWide(BuildContext c) => MediaQuery.sizeOf(c).width >= 900;
bool isPhone(BuildContext c) => MediaQuery.sizeOf(c).width < 600;

const _num = TextStyle(fontFeatures: Ui.tabular);

/// مربع أيقونة ملوّن
class IconChip extends StatelessWidget {
  const IconChip(this.icon, {super.key, this.color = Gold.c600, this.size = 38, this.filled = false});
  final IconData icon;
  final Color color;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: filled ? Ui.goldGradient : null,
      color: filled ? null : color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(size * 0.3),
      boxShadow: filled ? const [BoxShadow(color: Color(0x40B98B2C), blurRadius: 12, offset: Offset(0, 4))] : null,
    ),
    child: Icon(icon, size: size * 0.5, color: filled ? Colors.white : color),
  );
}

/// رأس الصفحة: أيقونة + عنوان + وصف + أزرار
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.icon, this.actions = const []});
  final String title;
  final String? subtitle;
  final IconData? icon;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    final head = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[IconChip(icon!, filled: true, size: phone ? 42 : 50), const SizedBox(width: 14)],
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: phone ? 20 : 24, fontWeight: FontWeight.w800, color: Ui.text, height: 1.2),
              ),
              if (subtitle != null && subtitle!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(subtitle!, style: const TextStyle(fontSize: 13.5, color: Tone.muted)),
                ),
            ],
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 14,
        children: [
          head,
          if (actions.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ),
    );
  }
}

/// بطاقة مؤشر رقمي
class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, required this.value, this.hint, this.color = Tone.gold, this.icon});
  final String label;
  final String value;
  final String? hint;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final valueColor = color == Tone.gold ? Ui.text : color;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: Ui.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Tone.muted, height: 1.3),
                  ),
                ),
              ),
              if (icon != null) ...[
                const SizedBox(width: 8),
                IconChip(icon!, color: color == Tone.gold ? Gold.c600 : color, size: 36),
              ],
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: valueColor, fontFeatures: Ui.tabular),
            ),
          ),
          if (hint != null && hint!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              hint!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Tone.muted),
            ),
          ],
        ],
      ),
    );
  }
}

/// شبكة بطاقات تتكيف مع عرض الشاشة
class StatGrid extends StatelessWidget {
  const StatGrid({super.key, required this.children, this.maxColumns = 4, this.minTileWidth = 190});
  final List<Widget> children;
  final int maxColumns;
  final double minTileWidth;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: LayoutBuilder(
        builder: (context, box) {
          const gap = 14.0;
          var cols = (box.maxWidth / minTileWidth).floor().clamp(2, maxColumns);
          if (box.maxWidth < 330) cols = 1;
          final w = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [for (final c in children) SizedBox(width: w, child: c)],
          );
        },
      ),
    );
  }
}

/// لوحة (بطاقة بعنوان)
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.title,
    this.actions = const [],
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.icon,
  });
  final String? title;
  final IconData? icon;
  final List<Widget> actions;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final hasHead = title != null || actions.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      decoration: Ui.card(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasHead)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Ui.border)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[IconChip(icon!, size: 32), const SizedBox(width: 10)],
                      Text(
                        title ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: Ui.text),
                      ),
                    ],
                  ),
                  if (actions.isNotEmpty)
                    Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
                ],
              ),
            ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView([this.text = 'لا توجد بيانات', Key? key]) : super(key: key);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 36),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: const BoxDecoration(color: Ui.surfaceAlt, shape: BoxShape.circle),
          child: const Icon(Icons.inbox_outlined, color: Ui.faint, size: 28),
        ),
        const SizedBox(height: 10),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Tone.muted, fontWeight: FontWeight.w500),
        ),
      ],
    ),
  );
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 40),
    child: Center(
      child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.6, color: Gold.c500)),
    ),
  );
}

class ErrorBox extends StatelessWidget {
  const ErrorBox(this.error, {super.key, this.onRetry});
  final String error;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) {
    if (error.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: Ui.r12,
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: Tone.red, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              error,
              style: const TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w500),
            ),
          ),
          if (onRetry != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Tone.red, visualDensity: VisualDensity.compact),
              onPressed: onRetry,
              child: const Text('إعادة المحاولة'),
            ),
        ],
      ),
    );
  }
}

/// شارة صغيرة ملوّنة بنقطة
class Badge2 extends StatelessWidget {
  const Badge2(this.text, {super.key, this.color = Tone.stone});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.22)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color, height: 1.2),
        ),
      ],
    ),
  );
}

/// شارة وسيلة الدفع وحالة السداد
class PayBadge extends StatelessWidget {
  const PayBadge({super.key, this.method, this.status});
  final dynamic method;
  final dynamic status;
  @override
  Widget build(BuildContext context) {
    final credit = isCredit(method);
    final paid = status == 'مدفوعة';
    final color = credit ? (paid ? Tone.green : Tone.amber) : (method == payBank ? Tone.blue : Tone.green);
    final label = credit ? (paid ? 'آجل — مسدد' : 'آجل') : (txt(method).isEmpty ? payCash : txt(method));
    return Badge2(label, color: color);
  }
}

/// رصيد عميل: مدين بالأحمر، دائن بالأخضر
class BalanceText extends StatelessWidget {
  const BalanceText(this.v, {super.key});
  final double v;
  @override
  Widget build(BuildContext context) {
    if (v > 0.004) return Badge2('${money(v)} مدين', color: Tone.red);
    if (v < -0.004) return Badge2('${money(-v)} دائن', color: Tone.green);
    return const Text(
      '0.00',
      style: TextStyle(color: Ui.faint, fontFeatures: Ui.tabular),
    );
  }
}

/// جدول بيانات: يملأ العرض، رأس ثابت التنسيق، وتمرير أفقي عند الحاجة
class DataGrid extends StatefulWidget {
  const DataGrid({super.key, required this.columns, required this.rows, this.numeric = const {}, this.onTap});
  final List<String> columns;
  final List<List<Widget>> rows;

  /// أرقام الأعمدة الرقمية
  final Set<int> numeric;
  final void Function(int index)? onTap;

  @override
  State<DataGrid> createState() => _DataGridState();
}

class _DataGridState extends State<DataGrid> {
  final _h = ScrollController();

  @override
  void dispose() {
    _h.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        return Scrollbar(
          controller: _h,
          child: SingleChildScrollView(
            controller: _h,
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: box.maxWidth),
              child: DataTable(
                showCheckboxColumn: false,
                border: const TableBorder(horizontalInside: BorderSide(color: Ui.border)),
                columns: [
                  for (var i = 0; i < widget.columns.length; i++)
                    DataColumn(label: Text(widget.columns[i]), numeric: widget.numeric.contains(i)),
                ],
                rows: [
                  for (var r = 0; r < widget.rows.length; r++)
                    DataRow(
                      onSelectChanged: widget.onTap == null ? null : (_) => widget.onTap!(r),
                      cells: [for (final c in widget.rows[r]) DataCell(c)],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// نص خلية مختصر
Widget cell(dynamic v, {bool bold = false, Color? color, double? width}) {
  final t = Text(
    txt(v).isEmpty ? '—' : txt(v),
    overflow: TextOverflow.ellipsis,
    maxLines: 2,
    style: _num.copyWith(
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      color: txt(v).isEmpty ? Ui.faint : color,
    ),
  );
  return width == null ? t : SizedBox(width: width, child: t);
}

/// زر أيقونة صغير لصفوف الجداول
class RowAction extends StatelessWidget {
  const RowAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color = Tone.stone,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: IconButton(
      icon: Icon(icon, size: 18, color: color),
      tooltip: tooltip,
      style: IconButton.styleFrom(
        backgroundColor: color.withValues(alpha: 0.07),
        minimumSize: const Size(34, 34),
        fixedSize: const Size(34, 34),
        padding: EdgeInsets.zero,
      ),
      onPressed: onPressed,
    ),
  );
}

/// صف مفتاح ← قيمة
class KV extends StatelessWidget {
  const KV(this.k, this.v, {super.key, this.bold = false, this.color});
  final String k;
  final String v;
  final bool bold;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Text(k, style: const TextStyle(color: Tone.muted)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            v,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? Ui.text,
              fontSize: bold ? 15 : 14,
              fontFeatures: Ui.tabular,
            ),
          ),
        ),
      ],
    ),
  );
}

// ═══════════════════════════════════════════════
//  الحقول
// ═══════════════════════════════════════════════

class Field extends StatelessWidget {
  const Field({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.number = false,
    this.ltr = false,
    this.obscure = false,
    this.autofocus = false,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.suffix,
    this.prefixIcon,
    this.maxLines = 1,
  });
  final String label;
  final TextEditingController? controller;
  final String? hint;
  final bool number;
  final bool ltr;
  final bool obscure;
  final bool autofocus;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final Widget? suffix;
  final IconData? prefixIcon;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      enabled: enabled,
      obscureText: obscure,
      maxLines: maxLines,
      style: number ? _num.copyWith(fontWeight: FontWeight.w600) : null,
      textDirection: ltr || number ? TextDirection.ltr : null,
      textAlign: number ? TextAlign.end : TextAlign.start,
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true, signed: true) : null,
      inputFormatters: number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))] : null,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        suffixIcon: suffix,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 20),
      ),
    );
  }
}

/// حقل بحث موحّد
class SearchField extends StatelessWidget {
  const SearchField({super.key, this.hint = 'بحث', this.controller, this.onChanged, this.onSubmitted});
  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Icons.search, size: 20)),
  );
}

/// قائمة منسدلة نصية
class Pick extends StatelessWidget {
  const Pick({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.labels,
  });
  final String label;
  final String value;
  final List<String> items;
  final Map<String, String>? labels;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final v = items.contains(value) ? value : (items.isNotEmpty ? items.first : null);
    return InputDecorator(
      decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: v,
          isExpanded: true,
          isDense: false,
          borderRadius: Ui.r12,
          dropdownColor: Ui.surface,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Tone.muted),
          style: const TextStyle(fontFamily: Ui.font, fontSize: 14, fontWeight: FontWeight.w600, color: Ui.text),
          items: [
            for (final i in items)
              DropdownMenuItem(
                value: i,
                child: Text(labels?[i] ?? i, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (x) {
            if (x != null) onChanged(x);
          },
        ),
      ),
    );
  }
}

/// زر اختيار تاريخ (YYYY-MM-DD)
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: Ui.r10,
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: parseDate(value) ?? DateTime.now(),
          firstDate: DateTime(2015),
          lastDate: DateTime(2100),
        );
        if (d != null) onChanged(dateStr(d));
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, prefixIcon: const Icon(Icons.event_outlined, size: 20)),
        child: Text(
          value.isEmpty ? '—' : value,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.end,
          style: _num.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// صف حقول يلتف على الشاشات الضيقة
class FormRow extends StatelessWidget {
  const FormRow({super.key, required this.children, this.minWidth = 180});
  final List<Widget> children;
  final double minWidth;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 12.0;
        var cols = (box.maxWidth / minWidth).floor().clamp(1, children.length);
        final w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [for (final c in children) SizedBox(width: w, child: c)],
        );
      },
    );
  }
}

/// عنوان قسم صغير داخل النماذج
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: const BoxDecoration(color: Gold.c400, borderRadius: Ui.r8),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.w800, color: Ui.text),
        ),
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    ),
  );
}

// ═══════════════════════════════════════════════
//  التنبيهات والحوارات
// ═══════════════════════════════════════════════

void toast(BuildContext context, String msg, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  final wide = MediaQuery.sizeOf(context).width >= 700;
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      width: wide ? 440 : null,
      backgroundColor: Ui.sidebar,
      duration: Duration(seconds: error ? 6 : 3),
      content: Row(
        children: [
          Icon(
            error ? Icons.error_rounded : Icons.check_circle_rounded,
            color: error ? const Color(0xFFF87171) : const Color(0xFF34D399),
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              msg,
              style: const TextStyle(fontFamily: Ui.font, fontWeight: FontWeight.w600, color: Colors.white),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _dialogTitle(IconData icon, String title, Color color) => Row(
  children: [
    IconChip(icon, color: color, size: 40),
    const SizedBox(width: 12),
    Expanded(child: Text(title)),
  ],
);

Future<bool> confirmDialog(BuildContext context, String title, {String? message, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: _dialogTitle(
        danger ? Icons.warning_amber_rounded : Icons.help_outline_rounded,
        title,
        danger ? Tone.red : Gold.c600,
      ),
      content: message == null ? null : Text(message, style: const TextStyle(color: Ui.textSoft, height: 1.6)),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Tone.red) : null,
          onPressed: () => Navigator.pop(c, true),
          child: const Text('تأكيد'),
        ),
      ],
    ),
  );
  return r == true;
}

/// كلمة مرور صاحب الحساب — مطلوبة للحذف والتعديل الحساس
Future<String?> askPassword(BuildContext context, String title, {String? message}) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: _dialogTitle(Icons.lock_outline_rounded, title, Tone.red),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(message, style: const TextStyle(color: Ui.textSoft, height: 1.6)),
              ),
            TextField(
              controller: ctl,
              autofocus: true,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'كلمة مرور صاحب الحساب',
                prefixIcon: Icon(Icons.key_outlined, size: 20),
              ),
              onSubmitted: (v) {
                if (v.isNotEmpty) Navigator.pop(c, v);
              },
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Tone.red),
          onPressed: () {
            if (ctl.text.isNotEmpty) Navigator.pop(c, ctl.text);
          },
          child: const Text('تأكيد'),
        ),
      ],
    ),
  );
}

/// نافذة كبيرة: ملء الشاشة على الجوال، وحوار عريض على الشاشات الكبيرة
Future<T?> showSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  List<Widget> Function(BuildContext)? actions,
  double maxWidth = 900,
  IconData? icon,
}) {
  final full = MediaQuery.sizeOf(context).width < 700;
  return showDialog<T>(
    context: context,
    useSafeArea: !full,
    builder: (c) {
      final body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 10, 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Ui.border)),
            ),
            child: Row(
              children: [
                if (icon != null) ...[IconChip(icon, size: 36), const SizedBox(width: 12)],
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Ui.text),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(c),
                  icon: const Icon(Icons.close_rounded),
                  style: IconButton.styleFrom(backgroundColor: Ui.surfaceAlt),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: builder(c)),
          ),
          if (actions != null)
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              decoration: const BoxDecoration(
                color: Ui.surfaceAlt,
                border: Border(top: BorderSide(color: Ui.border)),
              ),
              child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions(c)),
            ),
        ],
      );
      if (full)
        return Dialog.fullscreen(
          child: SafeArea(
            child: Material(color: Ui.surface, child: body),
          ),
        );
      return Dialog(
        insetPadding: const EdgeInsets.all(24),
        shape: const RoundedRectangleBorder(borderRadius: Ui.r20),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: body,
        ),
      );
    },
  );
}

/// نسخ جدول كنص مفصول بـ Tab — يُلصق في Excel مباشرة كأعمدة
Future<void> copyTable(BuildContext context, List<String> header, List<List<dynamic>> data) async {
  String c(dynamic v) => txt(v).replaceAll('\t', ' ').replaceAll('\n', ' ');
  final text = [header, ...data].map((r) => r.map(c).join('\t')).join('\n');
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, 'نُسخ ${data.length} صف — الصقه في Excel');
}

/// سؤال نصي قصير (مثل اسم الأرشيف)
Future<String?> promptText(
  BuildContext context,
  String title, {
  String initial = '',
  String label = '',
  String? message,
}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: _dialogTitle(Icons.edit_note_rounded, title, Gold.c600),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(message, style: const TextStyle(color: Ui.textSoft, height: 1.6)),
              ),
            TextField(
              controller: ctl,
              autofocus: true,
              decoration: InputDecoration(labelText: label),
              onSubmitted: (v) {
                if (v.trim().isNotEmpty) Navigator.pop(c, v.trim());
              },
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (ctl.text.trim().isNotEmpty) Navigator.pop(c, ctl.text.trim());
          },
          child: const Text('متابعة'),
        ),
      ],
    ),
  );
}

/// عنصر قائمة للجوال بتنسيق موحّد (بديل الجدول على الشاشات الصغيرة)
class MobileRow extends StatelessWidget {
  const MobileRow({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.footer,
    this.onTap,
    this.leading,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? footer;
  final Widget? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Ui.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: Tone.muted),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 10), trailing!],
            ],
          ),
          if (footer != null) Padding(padding: const EdgeInsets.only(top: 8), child: footer!),
        ],
      ),
    ),
  );
}
