import 'package:flutter/widgets.dart';

import 'api.dart';

/// حالة التطبيق: المستخدم الحالي، مستودعات حسابه، والمستودع المختار
class AppState extends ChangeNotifier {
  Map<String, dynamic>? user;
  List<Map<String, dynamic>> warehouses = [];
  int wid = 0;
  bool loading = false;
  String error = '';

  /// الصفحة المفتوحة في القائمة الجانبية
  int page = 0;

  /// اشتراك الحساب (من عملية mySubscription)
  Map<String, dynamic>? sub;

  bool get isPlatformOwner => sub?['is_owner'] == true;
  bool get subExpired => sub?['expired'] == true;
  int? get subDaysLeft => sub?['days_left'] is num ? (sub!['days_left'] as num).toInt() : null;

  bool get loggedIn => Api.I.token != null && user != null;
  bool get isAdmin => user?['role'] == 'admin';
  String get userName => (user?['name'] ?? user?['username'] ?? '').toString();
  String get warehouseName =>
      warehouses.firstWhere((w) => w['id'] == wid, orElse: () => const {})['name']?.toString() ?? '';

  Map<String, dynamic>? warehouseById(dynamic id) {
    for (final w in warehouses) {
      if (w['id'] == id) return w;
    }
    return null;
  }

  /// بعد تشغيل التطبيق: إن وُجدت جلسة محفوظة نحمّل الحساب
  Future<void> boot() async {
    await Api.I.restore();
    Api.I.onAuthLost = () {
      user = null;
      warehouses = [];
      wid = 0;
      sub = null;
      notifyListeners();
    };
    Api.I.onSubscriptionBlocked = loadSubscription;
    if (Api.I.token != null) await loadAccount();
  }

  Future<void> loadAccount() async {
    loading = true;
    error = '';
    notifyListeners();
    try {
      user = asMap(await Api.I.call('me'));
      await loadWarehouses();
      await loadSubscription();
    } on ApiException catch (e) {
      if (!e.auth) error = e.message;
      if (e.auth) user = null;
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> loadWarehouses() async {
    warehouses = asList(await Api.I.call('warehouses'));
    final saved = await Api.I.savedWarehouse();
    final ids = warehouses.map((w) => w['id'] as int).toList();
    final pick = ids.contains(saved) ? saved! : (ids.isNotEmpty ? ids.first : 0);
    wid = pick;
    Api.I.warehouseId = pick == 0 ? null : pick;
    notifyListeners();
  }

  void setSub(Map<String, dynamic> s) {
    sub = s;
    notifyListeners();
  }

  /// تحديث بيانات الاشتراك (لا يوقف التطبيق إن فشل)
  Future<void> loadSubscription() async {
    try {
      sub = asMap(await Api.I.call('mySubscription'));
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setWarehouse(int id) async {
    wid = id;
    await Api.I.saveWarehouse(id);
    notifyListeners();
  }

  void go(int index) {
    page = index;
    notifyListeners();
  }

  Future<void> afterLogin(Map<String, dynamic> u) async {
    user = u;
    page = 0;
    await loadAccount();
  }

  Future<void> logout() async {
    await Api.I.logout();
    user = null;
    warehouses = [];
    wid = 0;
    page = 0;
    sub = null;
    notifyListeners();
  }
}

/// يوصل AppState لكل الصفحات: AppScope.of(context)
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// بدون الاشتراك في التحديثات (داخل الدوال والأزرار)
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
