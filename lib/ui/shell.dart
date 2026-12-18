import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../pages/archive_page.dart';
import '../pages/customers_page.dart';
import '../pages/dashboard_page.dart';
import '../pages/expenses_page.dart';
import '../pages/owner_page.dart';
import '../pages/pos_page.dart';
import '../pages/products_page.dart';
import '../pages/purchases_page.dart';
import '../pages/reports_page.dart';
import '../pages/returns_page.dart';
import '../pages/sales_page.dart';
import '../pages/settings_page.dart';
import '../pages/subscription_page.dart';
import 'theme.dart';
import 'widgets.dart';

class NavItem {
  const NavItem(this.label, this.icon, this.activeIcon, this.builder);
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final Widget Function() builder;
}

/// ترتيب القائمة (نفس نسخة الويب)
class Pages {
  static const dashboard = 0;
  static const pos = 1;
  static const sales = 2;
  static const products = 3;
  static const customers = 4;
  static const purchases = 5;
  static const returns = 6;
  static const expenses = 7;
  static const reports = 8;
  static const archive = 9;
  static const settings = 10;
  static const subscription = 11;
  static const owner = 12;
}

final navItems = <NavItem>[
  NavItem('لوحة التحكم', Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, () => const DashboardPage()),
  NavItem('فاتورة بيع جديدة', Icons.add_shopping_cart_outlined, Icons.add_shopping_cart_rounded, () => const PosPage()),
  NavItem('المبيعات', Icons.receipt_long_outlined, Icons.receipt_long_rounded, () => const SalesPage()),
  NavItem('المنتجات والمخزون', Icons.inventory_2_outlined, Icons.inventory_2_rounded, () => const ProductsPage()),
  NavItem('العملاء والمديونيات', Icons.people_alt_outlined, Icons.people_alt_rounded, () => const CustomersPage()),
  NavItem(
    'المشتريات والموردون',
    Icons.local_shipping_outlined,
    Icons.local_shipping_rounded,
    () => const PurchasesPage(),
  ),
  NavItem('المرتجعات', Icons.assignment_return_outlined, Icons.assignment_return_rounded, () => const ReturnsPage()),
  NavItem(
    'المصاريف',
    Icons.account_balance_wallet_outlined,
    Icons.account_balance_wallet_rounded,
    () => const ExpensesPage(),
  ),
  NavItem('التقارير', Icons.insert_chart_outlined_rounded, Icons.insert_chart_rounded, () => const ReportsPage()),
  NavItem('الأرشيف', Icons.archive_outlined, Icons.archive_rounded, () => const ArchivePage()),
  NavItem('الإعدادات', Icons.settings_outlined, Icons.settings_rounded, () => const SettingsPage()),
  NavItem('اشتراكي', Icons.workspace_premium_outlined, Icons.workspace_premium_rounded, () => const SubscriptionPage()),
  NavItem(
    'لوحة المالك',
    Icons.admin_panel_settings_outlined,
    Icons.admin_panel_settings_rounded,
    () => const OwnerPage(),
  ),
];

/// مجموعات القائمة الجانبية
const _groups = <(String, List<int>)>[
  ('الرئيسية', [Pages.dashboard, Pages.pos]),
  ('المبيعات والعملاء', [Pages.sales, Pages.customers, Pages.returns]),
  ('المخزون والمشتريات', [Pages.products, Pages.purchases]),
  ('المالية', [Pages.expenses, Pages.reports, Pages.archive]),
  ('النظام', [Pages.settings, Pages.subscription, Pages.owner]),
];

/// لوحة المالك تظهر لصاحب المنصة فقط
bool _visible(AppState app, int i) => i != Pages.owner || app.isPlatformOwner;

class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.error.isNotEmpty && app.warehouses.isEmpty) {
      return _Message(
        icon: Icons.cloud_off_rounded,
        title: 'تعذّر تحميل النظام',
        text: app.error,
        button: 'إعادة المحاولة',
        onPressed: app.loadAccount,
      );
    }
    if (app.loading && app.wid == 0) return const Scaffold(body: LoadingView());
    if (app.warehouses.isEmpty) {
      return _Message(
        icon: Icons.warehouse_outlined,
        title: 'لا يوجد مستودع في حسابك',
        text: 'اطلب من صاحب الحساب إضافة مستودع.',
        button: 'خروج',
        onPressed: app.logout,
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    final full = width >= 1200; // قائمة كاملة
    final rail = width >= 900 && !full; // أيقونات فقط
    final page = _visible(app, app.page) ? app.page : Pages.dashboard;
    final body = KeyedSubtree(key: ValueKey('$page-${app.wid}'), child: navItems[page].builder());

    return Scaffold(
      drawer: full || rail
          ? null
          : Drawer(
              backgroundColor: Ui.sidebar,
              shape: const RoundedRectangleBorder(),
              child: _SideNav(onPicked: () => Navigator.pop(context)),
            ),
      body: Row(
        children: [
          if (full) const SizedBox(width: 264, child: _SideNav()),
          if (rail) const _Rail(),
          Expanded(
            child: Column(
              children: [
                _TopBar(showMenu: !full && !rail),
                const SubscriptionBanner(),
                Expanded(child: body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════ الشريط العلوي ═══════════
class _TopBar extends StatelessWidget {
  const _TopBar({required this.showMenu});
  final bool showMenu;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final phone = isPhone(context);
    final item = navItems[_visible(app, app.page) ? app.page : Pages.dashboard];
    return Material(
      color: Ui.surface,
      child: SafeArea(
        bottom: false,
        child: Container(
          height: 64,
          padding: EdgeInsets.symmetric(horizontal: phone ? 8 : 20),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Ui.border)),
          ),
          child: Row(
            children: [
              if (showMenu)
                Builder(
                  builder: (c) => IconButton(
                    onPressed: () => Scaffold.of(c).openDrawer(),
                    icon: const Icon(Icons.menu_rounded),
                    style: IconButton.styleFrom(backgroundColor: Ui.surfaceAlt),
                  ),
                ),
              if (showMenu) const SizedBox(width: 8),
              if (!phone) ...[
                Icon(item.activeIcon, color: Gold.c600, size: 22),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    item.label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Ui.text),
                  ),
                ),
                const SizedBox(width: 16),
              ],
              if (phone) Expanded(child: _WarehousePicker()) else _WarehousePicker(),
              if (!phone) const Spacer(),
              if (MediaQuery.sizeOf(context).width >= 1000) ...[_DateChip(), const SizedBox(width: 10)],
              const SizedBox(width: 6),
              _UserMenu(compact: phone),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final d = DateTime.now();
    const days = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Ui.surfaceAlt,
        borderRadius: Ui.r10,
        border: Border.all(color: Ui.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.calendar_today_rounded, size: 16, color: Tone.muted),
          const SizedBox(width: 8),
          Text(
            '${days[d.weekday - 1]} ${d.day} ${arabicMonths[d.month - 1]} ${d.year}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Ui.textSoft),
          ),
        ],
      ),
    );
  }
}

class _WarehousePicker extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Container(
      constraints: const BoxConstraints(maxWidth: 280, minWidth: 140),
      height: 42,
      padding: const EdgeInsetsDirectional.only(start: 10, end: 6),
      decoration: BoxDecoration(
        color: Gold.c50,
        borderRadius: Ui.r10,
        border: Border.all(color: Gold.c200),
      ),
      child: Row(
        children: [
          const Icon(Icons.warehouse_rounded, size: 18, color: Gold.c600),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: app.wid,
                isExpanded: true,
                borderRadius: Ui.r12,
                dropdownColor: Ui.surface,
                icon: const Icon(Icons.unfold_more_rounded, size: 18, color: Gold.c700),
                style: const TextStyle(
                  fontFamily: Ui.font,
                  fontWeight: FontWeight.w700,
                  color: Gold.c900,
                  fontSize: 14,
                ),
                items: [
                  for (final w in app.warehouses)
                    DropdownMenuItem(
                      value: w['id'] as int,
                      child: Text('${w['name']}', overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) app.setWarehouse(v);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.name, {this.size = 38});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(gradient: Ui.goldGradient, shape: BoxShape.circle),
    child: Text(
      name.trim().isEmpty ? 'M' : name.trim().characters.first,
      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.42),
    ),
  );
}

class _UserMenu extends StatelessWidget {
  const _UserMenu({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return PopupMenuButton<String>(
      tooltip: 'الحساب',
      offset: const Offset(0, 52),
      onSelected: (v) async {
        if (v == 'settings') app.go(Pages.settings);
        if (v == 'logout' && await confirmDialog(context, 'تسجيل الخروج؟')) app.logout();
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                app.userName,
                style: const TextStyle(fontWeight: FontWeight.w800, color: Ui.text),
              ),
              Text(
                '${app.isAdmin ? 'مشرف' : 'مستخدم'} · رقم الحساب ${app.user?['tenant'] ?? ''}',
                style: const TextStyle(fontSize: 12, color: Tone.muted),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'settings',
          child: Row(children: [Icon(Icons.settings_outlined, size: 20), SizedBox(width: 10), Text('الإعدادات')]),
        ),
        const PopupMenuItem(
          value: 'logout',
          child: Row(
            children: [
              Icon(Icons.logout_rounded, size: 20, color: Tone.red),
              SizedBox(width: 10),
              Text('تسجيل الخروج', style: TextStyle(color: Tone.red)),
            ],
          ),
        ),
      ],
      child: Container(
        padding: EdgeInsets.all(compact ? 2 : 4),
        decoration: BoxDecoration(
          borderRadius: Ui.r12,
          border: Border.all(color: compact ? Colors.transparent : Ui.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Avatar(app.userName, size: compact ? 36 : 34),
            if (!compact) ...[
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(app.userName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  Text(app.isAdmin ? 'مشرف' : 'مستخدم', style: const TextStyle(fontSize: 11.5, color: Tone.muted)),
                ],
              ),
              const SizedBox(width: 6),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Tone.muted),
              const SizedBox(width: 4),
            ],
          ],
        ),
      ),
    );
  }
}

// ═══════════ القائمة الجانبية ═══════════
class _Brand extends StatelessWidget {
  const _Brand({this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final logo = Container(
      width: 40,
      height: 40,
      decoration: const BoxDecoration(
        borderRadius: Ui.r10,
        boxShadow: [BoxShadow(color: Color(0x55B98B2C), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: Image.asset('assets/images/logo.png', width: 40, height: 40, filterQuality: FilterQuality.medium),
    );
    if (compact) return logo;
    return Row(
      children: [
        logo,
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MansourSoft',
                textDirection: TextDirection.ltr,
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17, letterSpacing: 0.3),
              ),
              Text('نظام إدارة المستودعات', style: TextStyle(color: Gold.c300, fontSize: 11.5)),
            ],
          ),
        ),
      ],
    );
  }
}

class _SideNav extends StatelessWidget {
  const _SideNav({this.onPicked});
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Ui.sidebar2, Ui.sidebar],
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(padding: EdgeInsets.fromLTRB(18, 20, 18, 18), child: _Brand()),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final g in _groups) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
                      child: Text(
                        g.$1,
                        style: const TextStyle(
                          color: Color(0xFF8C8170),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    for (final i in g.$2.where((i) => _visible(app, i)))
                      _NavTile(
                        item: navItems[i],
                        active: app.page == i,
                        onTap: () {
                          app.go(i);
                          onPicked?.call();
                        },
                      ),
                  ],
                  const SizedBox(height: 12),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0x14FFFFFF),
                borderRadius: Ui.r12,
                border: Border.all(color: const Color(0x14FFFFFF)),
              ),
              child: Row(
                children: [
                  _Avatar(app.userName, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.userName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        Text(
                          'رقم الحساب ${app.user?['tenant'] ?? ''}',
                          style: const TextStyle(color: Ui.sidebarText, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'تسجيل الخروج',
                    onPressed: () async {
                      if (await confirmDialog(context, 'تسجيل الخروج؟')) app.logout();
                    },
                    icon: const Icon(Icons.logout_rounded, color: Ui.sidebarText, size: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.item, required this.active, required this.onTap});
  final NavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: Ui.r10,
          hoverColor: const Color(0x12FFFFFF),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              gradient: active ? Ui.goldGradient : null,
              borderRadius: Ui.r10,
              boxShadow: active
                  ? const [BoxShadow(color: Color(0x40B98B2C), blurRadius: 12, offset: Offset(0, 4))]
                  : null,
            ),
            child: Row(
              children: [
                Icon(active ? item.activeIcon : item.icon, size: 20, color: active ? Colors.white : Ui.sidebarText),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? Colors.white : Ui.sidebarText,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// قائمة أيقونات مضغوطة للشاشات المتوسطة
class _Rail extends StatelessWidget {
  const _Rail();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Container(
      width: 78,
      color: Ui.sidebar,
      child: SafeArea(
        child: Column(
          children: [
            const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: _Brand(compact: true)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (var i = 0; i < navItems.length; i++)
                    if (_visible(app, i))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Tooltip(
                          message: navItems[i].label,
                          preferBelow: false,
                          child: InkWell(
                            borderRadius: Ui.r12,
                            onTap: () => app.go(i),
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(
                                gradient: app.page == i ? Ui.goldGradient : null,
                                borderRadius: Ui.r12,
                              ),
                              child: Icon(
                                app.page == i ? navItems[i].activeIcon : navItems[i].icon,
                                color: app.page == i ? Colors.white : Ui.sidebarText,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.text,
    required this.button,
    required this.onPressed,
  });
  final IconData icon;
  final String title;
  final String text;
  final String button;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(28),
          decoration: Ui.card().copyWith(boxShadow: Ui.shadowLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconChip(icon, filled: true, size: 56),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Ui.text),
              ),
              const SizedBox(height: 8),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Tone.muted, height: 1.6),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: onPressed, child: Text(button)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// غلاف الصفحة: تمرير + هوامش + عرض أقصى
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.onRefresh});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final pad = w < 600 ? 14.0 : (w < 1200 ? 22.0 : 28.0);
    final list = ListView(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, pad + 12),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1480),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    );
    if (onRefresh == null) return list;
    return RefreshIndicator(color: Gold.c500, onRefresh: onRefresh!, child: list);
  }
}
