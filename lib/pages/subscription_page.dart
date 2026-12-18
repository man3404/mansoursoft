import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// صفحة «اشتراكي»: الخطة الحالية، الاستخدام، الخطط والأسعار، طريقة التجديد، سجل الدفعات
class SubscriptionPage extends StatefulWidget {
  const SubscriptionPage({super.key});
  @override
  State<SubscriptionPage> createState() => _SubscriptionPageState();
}

class _SubscriptionPageState extends State<SubscriptionPage> {
  String error = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  Future<void> load() async {
    final app = AppScope.read(context);
    try {
      app.setSub(asMap(await api('mySubscription')));
      if (mounted) setState(() => error = '');
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.sub;
    return PageBody(
      onRefresh: load,
      children: [
        const PageHeader(
          title: 'اشتراكي',
          subtitle: 'خطة حسابك وتاريخ التجديد وطريقة الدفع',
          icon: Icons.workspace_premium_outlined,
        ),
        ErrorBox(error, onRetry: load),
        if (s == null && error.isEmpty) const LoadingView(),
        if (s != null) ...[
          _StatusCard(s: s),
          if (s['is_platform'] != true) ...[
            StatGrid(
              maxColumns: 2,
              children: [
                _usage(
                  'المستودعات',
                  s['usage']?['warehouses'],
                  s['limits']?['max_warehouses'],
                  Icons.warehouse_rounded,
                ),
                _usage('المستخدمون', s['usage']?['users'], s['limits']?['max_users'], Icons.group_rounded),
              ],
            ),
            _Plans(s: s),
            _HowToPay(s: s),
          ],
          Panel(
            title: 'سجل الدفعات',
            icon: Icons.receipt_rounded,
            padding: EdgeInsets.zero,
            child: Builder(
              builder: (context) {
                final pays = asList(s['payments']);
                if (pays.isEmpty) return const EmptyView('لا توجد دفعات بعد');
                return DataGrid(
                  columns: const ['التاريخ', 'الخطة', 'المدة', 'المبلغ', 'الطريقة', 'صالح حتى'],
                  rows: [
                    for (final p in pays)
                      [
                        cell(
                          txt(p['created_at']).length >= 10 ? txt(p['created_at']).substring(0, 10) : p['created_at'],
                        ),
                        cell(_planName(s, p['plan']), bold: true),
                        cell(
                          p['period'] == 'yearly'
                              ? 'سنوي${n(p['months']) > 12 ? ' × ${(n(p['months']) / 12).round()}' : ''}'
                              : '${intStr(p['months'])} شهر',
                        ),
                        cell(money(p['amount']), bold: true, color: Tone.green),
                        cell(p['method']),
                        cell(p['new_expires']),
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

  Widget _usage(String label, dynamic used, dynamic max, IconData icon) {
    final m = n(max);
    return StatCard(
      label: label,
      value: m == 0 ? '${intStr(used)} / بلا حد' : '${intStr(used)} / ${intStr(m)}',
      icon: icon,
      color: m > 0 && n(used) >= m ? Tone.amber : Tone.gold,
      hint: m > 0 && n(used) >= m ? 'وصلت للحد — رقِّ خطتك لإضافة المزيد' : null,
    );
  }
}

String _planName(Map<String, dynamic> s, dynamic id) {
  if (id == 'trial') return 'تجربة مجانية';
  for (final p in asList(s['plans'])) {
    if (p['id'] == id) return txt(p['name']);
  }
  return txt(id);
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.s});
  final Map<String, dynamic> s;

  @override
  Widget build(BuildContext context) {
    final platform = s['is_platform'] == true;
    final expired = s['expired'] == true;
    final left = n(s['days_left']).toInt();
    final total = n(s['period_days']) <= 0 ? 30.0 : n(s['period_days']);
    final ratio = platform ? 1.0 : (left / total).clamp(0.0, 1.0).toDouble();
    final trial = s['plan'] == 'trial';
    final color = platform
        ? Tone.green
        : expired
        ? Tone.red
        : left <= 7
        ? Tone.amber
        : Tone.green;
    final status = platform
        ? 'بلا انتهاء'
        : expired
        ? 'منتهٍ'
        : trial
        ? 'تجربة'
        : 'فعّال';

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: Ui.r20,
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF3A2E1C), Ui.sidebar],
        ),
        boxShadow: Ui.shadowLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 14,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        txt(s['plan_name']),
                        style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(width: 10),
                      Badge2(status, color: color == Tone.green ? const Color(0xFF34D399) : color),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    platform
                        ? 'حساب صاحب المنصة — لا يحتاج اشتراكاً'
                        : '${txt(s['period_name'])} · ينتهي في ${txt(s['expires_at'])}',
                    style: const TextStyle(color: Ui.sidebarText, fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'رقم حسابك: ${s['tenant']}',
                        style: const TextStyle(color: Gold.c300, fontWeight: FontWeight.w700),
                      ),
                      IconButton(
                        tooltip: 'نسخ',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.copy_rounded, size: 16, color: Gold.c300),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: '${s['tenant']}'));
                          toast(context, 'نُسخ رقم الحساب');
                        },
                      ),
                    ],
                  ),
                ],
              ),
              if (!platform)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      expired ? 'منذ ${-left} يوم' : '$left',
                      style: TextStyle(
                        color: expired ? const Color(0xFFF87171) : Colors.white,
                        fontSize: expired ? 22 : 44,
                        fontWeight: FontWeight.w800,
                        fontFeatures: Ui.tabular,
                        height: 1,
                      ),
                    ),
                    Text(expired ? 'انتهى الاشتراك' : 'يوماً متبقياً', style: const TextStyle(color: Ui.sidebarText)),
                  ],
                ),
            ],
          ),
          if (!platform) ...[
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: Ui.r8,
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: const Color(0x22FFFFFF),
                color: color == Tone.green ? Gold.c400 : color,
              ),
            ),
            if (expired)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'حسابك الآن للعرض فقط: التقارير والطباعة متاحة، والإضافة والتعديل متوقفة حتى التجديد.',
                  style: TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Plans extends StatelessWidget {
  const _Plans({required this.s});
  final Map<String, dynamic> s;

  @override
  Widget build(BuildContext context) {
    final plans = asList(s['plans']);
    return Panel(
      title: 'الخطط والأسعار',
      icon: Icons.sell_outlined,
      child: LayoutBuilder(
        builder: (context, box) {
          final cols = box.maxWidth >= 700 ? plans.length.clamp(1, 3) : 1;
          final w = (box.maxWidth - 14 * (cols - 1)) / cols;
          return Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [for (final p in plans) SizedBox(width: w, child: _planCard(p))],
          );
        },
      ),
    );
  }

  Widget _planCard(Map<String, dynamic> p) {
    final current = s['plan'] == p['id'];
    final monthly = n(p['monthly']);
    final yearly = n(p['yearly']);
    final save = monthly * 12 - yearly;
    String lim(dynamic v, String unit) => n(v) == 0 ? '$unit بلا حد' : '${intStr(v)} $unit';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: current ? Gold.c50 : Ui.surface,
        borderRadius: Ui.r16,
        border: Border.all(color: current ? Gold.c400 : Ui.border, width: current ? 2 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(txt(p['name']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              if (current) const Badge2('خطتك الحالية', color: Gold.c600),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                money(monthly),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: Gold.c700,
                  fontFeatures: Ui.tabular,
                ),
              ),
              const SizedBox(width: 6),
              const Padding(
                padding: EdgeInsets.only(bottom: 5),
                child: Text('ريال / شهر', style: TextStyle(color: Tone.muted)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'أو ${money(yearly)} ريال / سنة${save > 0 ? ' — توفير ${money(save)}' : ''}',
            style: TextStyle(color: save > 0 ? Tone.green : Tone.muted, fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const Divider(height: 26),
          for (final f in [
            lim(p['max_warehouses'], 'مستودع'),
            lim(p['max_users'], 'مستخدم'),
            'كل الصفحات والتقارير',
            'طباعة PDF ونسخ للإكسل',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, size: 18, color: Tone.green),
                  const SizedBox(width: 8),
                  Text(f),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _HowToPay extends StatelessWidget {
  const _HowToPay({required this.s});
  final Map<String, dynamic> s;

  @override
  Widget build(BuildContext context) {
    final pay = asMap(s['pay']);
    final tenant = '${s['tenant']}';
    final hasBank = txt(pay['iban']).isNotEmpty;
    final wa = txt(pay['whatsapp']);

    Widget step(int i, String title, Widget body) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: const BoxDecoration(gradient: Ui.goldGradient, shape: BoxShape.circle),
            child: Text(
              '$i',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 6),
                body,
              ],
            ),
          ),
        ],
      ),
    );

    Widget copyRow(String k, String v) => Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: Ui.surfaceAlt,
        borderRadius: Ui.r10,
        border: Border.all(color: Ui.border),
      ),
      child: Row(
        children: [
          Text(k, style: const TextStyle(color: Tone.muted)),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(
              v,
              textDirection: k == 'الآيبان' ? TextDirection.ltr : null,
              style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: Ui.tabular),
            ),
          ),
          IconButton(
            tooltip: 'نسخ',
            icon: const Icon(Icons.copy_rounded, size: 18),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: v.replaceAll(' ', k == 'الآيبان' ? '' : ' ')));
              toast(context, 'نُسخ $k');
            },
          ),
        ],
      ),
    );

    return Panel(
      title: 'طريقة التجديد',
      icon: Icons.payments_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          step(
            1,
            'حوّل قيمة الخطة',
            hasBank
                ? Column(
                    children: [
                      if (txt(pay['bank_name']).isNotEmpty) copyRow('البنك', txt(pay['bank_name'])),
                      if (txt(pay['account_name']).isNotEmpty) copyRow('باسم', txt(pay['account_name'])),
                      copyRow('الآيبان', txt(pay['iban'])),
                    ],
                  )
                : const Text('تواصل معنا لمعرفة بيانات التحويل.', style: TextStyle(color: Tone.muted)),
          ),
          step(2, 'اكتب رقم حسابك في ملاحظة التحويل', copyRow('رقم الحساب', tenant)),
          step(
            3,
            'أرسل الإيصال',
            wa.isEmpty
                ? const Text(
                    'أرسل الإيصال للإدارة، ويُفعَّل اشتراكك خلال وقت قصير.',
                    style: TextStyle(color: Tone.muted),
                  )
                : Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
                      onPressed: () {
                        final msg = Uri.encodeComponent(
                          'السلام عليكم، أرغب في تجديد اشتراك MansourSoft.\nرقم الحساب: $tenant',
                        );
                        launchUrl(Uri.parse('https://wa.me/$wa?text=$msg'), mode: LaunchMode.externalApplication);
                      },
                      icon: const Icon(Icons.chat_rounded),
                      label: const Text('إرسال الإيصال عبر واتساب'),
                    ),
                  ),
          ),
          if (txt(pay['note']).isNotEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Gold.c50,
                borderRadius: Ui.r12,
                border: Border.all(color: Gold.c100),
              ),
              child: Text(txt(pay['note']), style: const TextStyle(color: Ui.textSoft, height: 1.6)),
            ),
        ],
      ),
    );
  }
}

/// شريط تنبيه أعلى الصفحات: قرب الانتهاء أو بعده
class SubscriptionBanner extends StatelessWidget {
  const SubscriptionBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.sub;
    if (s == null || s['is_platform'] == true || app.page == Pages.subscription) return const SizedBox.shrink();
    final left = app.subDaysLeft;
    if (left == null || (!app.subExpired && left > 7)) return const SizedBox.shrink();
    final expired = app.subExpired;
    final trial = s['plan'] == 'trial';
    final color = expired ? Tone.red : Tone.amber;
    final text = expired
        ? 'انتهى اشتراكك — الحساب للعرض فقط حتى التجديد'
        : left == 0
        ? '${trial ? 'التجربة المجانية' : 'اشتراكك'} ينتهي اليوم'
        : '${trial ? 'التجربة المجانية' : 'اشتراكك'} ينتهي بعد $left ${left <= 10 ? 'أيام' : 'يوماً'}';
    return Material(
      color: color.withValues(alpha: 0.1),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: color.withValues(alpha: 0.3))),
        ),
        child: Row(
          children: [
            Icon(expired ? Icons.lock_clock_rounded : Icons.schedule_rounded, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: color, fontWeight: FontWeight.w700),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: color),
              onPressed: () => app.go(Pages.subscription),
              child: const Text('جدّد الآن'),
            ),
          ],
        ),
      ),
    );
  }
}
