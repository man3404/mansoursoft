import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Map<String, dynamic>? d;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = asMap(await api('dashboard'));
      if (mounted) {
        setState(() {
          d = r;
          error = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'صباح الخير';
    if (h < 18) return 'مساء الخير';
    return 'مساء النور';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final d = this.d;
    return PageBody(
      onRefresh: load,
      children: [
        _Hero(
          title: '${_greeting()}، ${app.userName}',
          subtitle: 'ملخص ${app.warehouseName} اليوم',
          actions: [
            FilledButton.icon(
              onPressed: () => app.go(Pages.pos),
              icon: const Icon(Icons.add_rounded),
              label: const Text('فاتورة بيع جديدة'),
            ),
            OutlinedButton.icon(
              onPressed: () => app.go(Pages.reports),
              icon: const Icon(Icons.insert_chart_outlined_rounded),
              label: const Text('التقارير'),
            ),
          ],
          today: d == null ? null : money(d['today_sales']),
          todayHint: d == null ? null : '${d['today_count']} فاتورة · ربح ${money(d['today_profit'])}',
        ),
        ErrorBox(error, onRetry: load),
        if (d == null && error.isEmpty) const LoadingView(),
        if (d != null) ...[
          StatGrid(
            children: [
              StatCard(
                label: 'صافي مبيعات الشهر',
                value: money(d['month_sales']),
                icon: Icons.calendar_month_rounded,
                color: Tone.blue,
                hint: '${d['month_count']} فاتورة',
              ),
              StatCard(
                label: 'صافي ربح الشهر',
                value: money(d['month_net']),
                icon: Icons.trending_up_rounded,
                color: n(d['month_net']) >= 0 ? Tone.green : Tone.red,
                hint: 'ربح ${money(d['month_profit'])} − مصاريف ${money(d['month_expenses'])}',
              ),
              StatCard(
                label: 'ديون العملاء',
                value: money(d['customer_debt']),
                icon: Icons.people_alt_rounded,
                color: Tone.red,
                hint: '${d['debtors_count']} عميل مدين',
              ),
              StatCard(
                label: 'المستحق للموردين',
                value: money(d['supplier_debt']),
                icon: Icons.local_shipping_rounded,
                color: Tone.amber,
              ),
              StatCard(
                label: 'عدد المنتجات',
                value: intStr(d['products_count']),
                icon: Icons.inventory_2_rounded,
                hint: '${d['low_count']} من النواقص',
              ),
              StatCard(
                label: 'قيمة المخزون (تكلفة)',
                value: money(d['stock_cost']),
                icon: Icons.warehouse_rounded,
                color: Tone.violet,
              ),
              StatCard(
                label: 'قيمة المخزون (بيع)',
                value: money(d['stock_sale']),
                icon: Icons.sell_rounded,
                color: Tone.cyan,
              ),
              StatCard(
                label: 'الربح المتوقع من المخزون',
                value: money(n(d['stock_sale']) - n(d['stock_cost'])),
                icon: Icons.savings_rounded,
                color: Tone.green,
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, box) {
              final chart = Panel(
                title: 'مبيعات آخر 14 يوماً',
                icon: Icons.bar_chart_rounded,
                actions: [
                  Text(
                    'الإجمالي ${money(asList(d['series']).fold(0.0, (a, x) => a + n(x['amount'])))}',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Tone.muted, fontFeatures: Ui.tabular),
                  ),
                ],
                child: BarsChart(series: asList(d['series'])),
              );
              final low = Panel(
                title: 'النواقص',
                icon: Icons.warning_amber_rounded,
                padding: EdgeInsets.zero,
                actions: [TextButton(onPressed: () => app.go(Pages.products), child: const Text('عرض الكل'))],
                child: _LowStock(items: asList(d['low_stock'])),
              );
              if (box.maxWidth < 900)
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [chart, low]);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: chart),
                  const SizedBox(width: 18),
                  Expanded(child: low),
                ],
              );
            },
          ),
          Panel(
            title: 'آخر الفواتير',
            icon: Icons.receipt_long_rounded,
            padding: EdgeInsets.zero,
            actions: [TextButton(onPressed: () => app.go(Pages.sales), child: const Text('كل المبيعات'))],
            child: Builder(
              builder: (context) {
                final rows = asList(d['recent_sales']);
                if (rows.isEmpty) return const EmptyView('لا توجد فواتير بعد');
                if (isPhone(context)) {
                  return Column(
                    children: [
                      for (final s in rows)
                        MobileRow(
                          title: txt(s['customer']).isEmpty ? 'عميل نقدي' : txt(s['customer']),
                          subtitle: txt(s['date']),
                          trailing: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                money(n(s['total']) - n(s['discount'])),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: Ui.tabular),
                              ),
                              const SizedBox(height: 4),
                              PayBadge(method: s['payment_method'], status: s['status']),
                            ],
                          ),
                        ),
                    ],
                  );
                }
                return DataGrid(
                  columns: const ['العميل', 'التاريخ', 'الصافي', 'الدفع'],
                  numeric: const {2},
                  rows: [
                    for (final s in rows)
                      [
                        cell(txt(s['customer']).isEmpty ? 'عميل نقدي' : s['customer'], bold: true),
                        cell(s['date'], color: Tone.muted),
                        cell(money(n(s['total']) - n(s['discount'])), bold: true),
                        PayBadge(method: s['payment_method'], status: s['status']),
                      ],
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// ترحيب + مبيعات اليوم بارزة
class _Hero extends StatelessWidget {
  const _Hero({required this.title, required this.subtitle, required this.actions, this.today, this.todayHint});
  final String title;
  final String subtitle;
  final List<Widget> actions;
  final String? today;
  final String? todayHint;

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    final todayBox = Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: Ui.r16,
        border: Border.all(color: const Color(0x22FFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.today_rounded, color: Gold.c300, size: 18),
              SizedBox(width: 8),
              Text(
                'مبيعات اليوم',
                style: TextStyle(color: Ui.sidebarText, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            today ?? '—',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w800,
              fontFeatures: Ui.tabular,
            ),
          ),
          if (todayHint != null) Text(todayHint!, style: const TextStyle(color: Ui.sidebarText, fontSize: 12.5)),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: EdgeInsets.all(phone ? 18 : 26),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: Ui.r20,
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF3A2E1C), Ui.sidebar],
        ),
        boxShadow: Ui.shadowLg,
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 20,
        runSpacing: 18,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: TextStyle(color: Colors.white, fontSize: phone ? 21 : 26, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(subtitle, style: const TextStyle(color: Ui.sidebarText, fontSize: 14)),
              const SizedBox(height: 18),
              Theme(
                data: Theme.of(context).copyWith(
                  outlinedButtonTheme: OutlinedButtonThemeData(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: const Color(0x14FFFFFF),
                      side: const BorderSide(color: Color(0x33FFFFFF)),
                      minimumSize: const Size(64, 46),
                      shape: const RoundedRectangleBorder(borderRadius: Ui.r10),
                      textStyle: const TextStyle(fontFamily: Ui.font, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                child: Wrap(spacing: 10, runSpacing: 10, children: actions),
              ),
            ],
          ),
          todayBox,
        ],
      ),
    );
  }
}

class _LowStock extends StatelessWidget {
  const _LowStock({required this.items});
  final List<Map<String, dynamic>> items;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const EmptyView('المخزون جيد ✓');
    return Column(
      children: [
        for (final p in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Ui.border)),
            ),
            child: Row(
              children: [
                IconChip(Icons.inventory_2_outlined, color: n(p['quantity']) <= 0 ? Tone.red : Tone.amber, size: 34),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p['name']}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (txt(p['code']).isNotEmpty)
                        Text(txt(p['code']), style: const TextStyle(fontSize: 12, color: Tone.muted)),
                    ],
                  ),
                ),
                Badge2(
                  '${qty(p['quantity'])} ${txt(p['unit'])}'.trim(),
                  color: n(p['quantity']) <= 0 ? Tone.red : Tone.amber,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// رسم أعمدة لمبيعات الأيام مع خطوط إرشادية
class BarsChart extends StatelessWidget {
  const BarsChart({super.key, required this.series, this.height = 200});
  final List<Map<String, dynamic>> series;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) return const EmptyView();
    var max = 0.0;
    for (final x in series) {
      if (n(x['amount']) > max) max = n(x['amount']);
    }
    if (max <= 0) max = 1;
    final today = todayStr();

    return LayoutBuilder(
      builder: (context, box) {
        final barW = ((box.maxWidth - 56) / series.length - 8).clamp(16.0, 46.0).toDouble();
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              height: height + 52,
              child: Stack(
                children: [
                  // خطوط إرشادية
                  for (var i = 0; i <= 4; i++)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 30 + height * i / 4,
                      child: Container(height: 1, color: i == 0 ? Ui.borderStrong : Ui.border),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 30, left: 8, right: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final x in series)
                          Tooltip(
                            message: '${x['date']}\n${money(x['amount'])}',
                            child: Container(
                              width: barW,
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              height: (n(x['amount']) / max * height).clamp(3.0, height).toDouble(),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: x['date'] == today
                                      ? const [Gold.c500, Gold.c700]
                                      : const [Gold.c300, Gold.c400],
                                ),
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 0,
                    height: 26,
                    child: Row(
                      children: [
                        for (final x in series)
                          SizedBox(
                            width: barW + 8,
                            child: Text(
                              txt(x['date']).length >= 10
                                  ? '${txt(x['date']).substring(8, 10)}/${txt(x['date']).substring(5, 7)}'
                                  : txt(x['date']),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: x['date'] == today ? Gold.c700 : Tone.muted,
                                fontWeight: x['date'] == today ? FontWeight.w800 : FontWeight.w500,
                                fontFeatures: Ui.tabular,
                              ),
                            ),
                          ),
                      ],
                    ),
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
