import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/app_state.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 56});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      gradient: Ui.goldGradient,
      borderRadius: BorderRadius.circular(size * 0.3),
      boxShadow: const [BoxShadow(color: Color(0x55B98B2C), blurRadius: 20, offset: Offset(0, 8))],
    ),
    child: Text(
      'M',
      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * 0.46),
    ),
  );
}

/// إطار صفحات الدخول: لوحة تعريفية على الشاشات الكبيرة + بطاقة النموذج
class _AuthFrame extends StatelessWidget {
  const _AuthFrame({required this.children, this.maxWidth = 420});
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 980;
    final form = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
            decoration: wide
                ? null
                : BoxDecoration(
                    color: Ui.surface,
                    borderRadius: Ui.r20,
                    border: Border.all(color: Ui.border),
                    boxShadow: Ui.shadowLg,
                  ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ),
    );

    if (!wide) {
      return Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Gold.c100, Gold.background],
            ),
          ),
          child: SafeArea(child: form),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Ui.surface,
      body: Row(
        children: [
          Expanded(child: form),
          Expanded(child: _BrandPanel()),
        ],
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    Widget feature(IconData icon, String title, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0x1AFFFFFF),
              borderRadius: Ui.r12,
              border: Border.all(color: const Color(0x22FFFFFF)),
            ),
            child: Icon(icon, color: Gold.c300, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5),
                ),
                const SizedBox(height: 3),
                Text(text, style: const TextStyle(color: Ui.sidebarText, fontSize: 13, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(28)),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF3A2E1C), Ui.sidebar, Color(0xFF14100B)],
        ),
      ),
      child: Stack(
        children: [
          // زخرفة دائرية خفيفة
          Positioned(
            top: -120,
            left: -80,
            child: Container(
              width: 340,
              height: 340,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Gold.c500.withValues(alpha: 0.14)),
            ),
          ),
          Positioned(
            bottom: -140,
            right: -60,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Gold.c400.withValues(alpha: 0.08)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Logo(size: 48),
                    SizedBox(width: 14),
                    Text(
                      'MansourSoft',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const Spacer(),
                const Text(
                  'أدر مستودعك بثقة',
                  style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, height: 1.3),
                ),
                const SizedBox(height: 10),
                const Text(
                  'المبيعات والمخزون والعملاء والموردون والتقارير — في مكان واحد، من أي جهاز.',
                  style: TextStyle(color: Ui.sidebarText, fontSize: 15.5, height: 1.7),
                ),
                const SizedBox(height: 36),
                feature(Icons.point_of_sale_rounded, 'فواتير بيع سريعة', 'بحث وباركود، كاش وبنكي وآجل، وطباعة فورية.'),
                feature(Icons.inventory_2_rounded, 'مخزون دقيق', 'تحديث تلقائي مع كل بيع وشراء ومرتجع.'),
                feature(Icons.insert_chart_rounded, 'تقارير واضحة', 'صافي الربح بعد المرتجعات والمصاريف يوماً بيوم.'),
                const Spacer(),
                const Text('© MansourSoft', style: TextStyle(color: Color(0xFF8C8170), fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _submitButton({required bool busy, required VoidCallback onPressed, required String label}) => SizedBox(
  height: 50,
  child: FilledButton(
    onPressed: busy ? null : onPressed,
    child: busy
        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
        : Text(label, style: const TextStyle(fontSize: 15.5)),
  ),
);

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _u = TextEditingController();
  final _p = TextEditingController();
  bool _busy = false;
  bool _show = false;
  String _err = '';

  @override
  void initState() {
    super.initState();
    // خطأ تحميل الحساب عند التشغيل (مثل انقطاع الإنترنت)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final e = AppScope.read(context).error;
      if (e.isNotEmpty && mounted) setState(() => _err = e);
    });
  }

  @override
  void dispose() {
    _u.dispose();
    _p.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_u.text.trim().isEmpty || _p.text.isEmpty) {
      setState(() => _err = 'أدخل اسم المستخدم وكلمة المرور');
      return;
    }
    setState(() {
      _busy = true;
      _err = '';
    });
    try {
      final user = await Api.I.login(_u.text.trim(), _p.text);
      if (!mounted) return;
      await AppScope.read(context).afterLogin(user);
    } on ApiException catch (e) {
      if (mounted) setState(() => _err = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 980;
    return _AuthFrame(
      children: [
        if (!wide) ...[const Center(child: Logo()), const SizedBox(height: 18)],
        const Text(
          'مرحباً بعودتك 👋',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Ui.text),
        ),
        const SizedBox(height: 6),
        const Text('سجّل الدخول إلى حسابك في MansourSoft', style: TextStyle(color: Tone.muted, fontSize: 14.5)),
        const SizedBox(height: 28),
        if (_err.isNotEmpty) ErrorBox(_err),
        Field(
          label: 'اسم المستخدم',
          controller: _u,
          ltr: true,
          autofocus: true,
          prefixIcon: Icons.person_outline_rounded,
        ),
        const SizedBox(height: 14),
        Field(
          label: 'كلمة المرور',
          controller: _p,
          obscure: !_show,
          prefixIcon: Icons.lock_outline_rounded,
          onSubmitted: (_) => _submit(),
          suffix: IconButton(
            icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
            onPressed: () => setState(() => _show = !_show),
          ),
        ),
        const SizedBox(height: 24),
        _submitButton(busy: _busy, onPressed: _submit, label: 'تسجيل الدخول'),
        const SizedBox(height: 22),
        const Divider(),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('ليس لديك حساب؟', style: TextStyle(color: Tone.muted)),
            TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RegisterPage())),
              child: const Text('أنشئ حساباً جديداً'),
            ),
          ],
        ),
      ],
    );
  }
}

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _name = TextEditingController();
  final _store = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String _err = '';

  @override
  void dispose() {
    for (final c in [_name, _store, _user, _pass, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _err = '');
    if (_name.text.trim().isEmpty || _user.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _err = 'أكمل الحقول المطلوبة');
      return;
    }
    if (_pass.text != _confirm.text) {
      setState(() => _err = 'كلمتا المرور غير متطابقتين');
      return;
    }
    setState(() => _busy = true);
    try {
      final user = await Api.I.signup({
        'name': _name.text.trim(),
        'store': _store.text.trim(),
        'username': _user.text.trim(),
        'password': _pass.text,
      });
      if (!mounted) return;
      final app = AppScope.read(context);
      Navigator.of(context).popUntil((r) => r.isFirst);
      await app.afterLogin(user);
    } on ApiException catch (e) {
      if (mounted) setState(() => _err = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 980;
    return _AuthFrame(
      maxWidth: 480,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            label: const Text('رجوع لتسجيل الدخول'),
          ),
        ),
        const SizedBox(height: 8),
        if (!wide) ...[const Center(child: Logo()), const SizedBox(height: 18)],
        const Text(
          'إنشاء حساب جديد',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Ui.text),
        ),
        const SizedBox(height: 6),
        const Text('حساب مستقل ببياناته ومستودعه الخاص', style: TextStyle(color: Tone.muted, fontSize: 14.5)),
        const SizedBox(height: 24),
        if (_err.isNotEmpty) ErrorBox(_err),
        Field(label: 'الاسم الكامل *', controller: _name, autofocus: true, prefixIcon: Icons.badge_outlined),
        const SizedBox(height: 14),
        Field(
          label: 'اسم المحل / المستودع',
          controller: _store,
          hint: 'مستودعي',
          prefixIcon: Icons.storefront_outlined,
        ),
        const SizedBox(height: 14),
        Field(
          label: 'اسم المستخدم (للدخول) *',
          controller: _user,
          ltr: true,
          hint: 'ahmed',
          prefixIcon: Icons.alternate_email_rounded,
        ),
        const Padding(
          padding: EdgeInsetsDirectional.only(top: 6, start: 4),
          child: Text('حروف إنجليزية وأرقام، 3 أحرف على الأقل', style: TextStyle(fontSize: 12, color: Tone.muted)),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Field(label: 'كلمة المرور *', controller: _pass, obscure: true),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Field(label: 'تأكيدها *', controller: _confirm, obscure: true, onSubmitted: (_) => _submit()),
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsetsDirectional.only(top: 6, start: 4),
          child: Text(
            '6 أحرف على الأقل — وهي أيضاً كلمة مرور قفل التعديل والحذف في حسابك',
            style: TextStyle(fontSize: 12, color: Tone.muted),
          ),
        ),
        const SizedBox(height: 24),
        _submitButton(busy: _busy, onPressed: _submit, label: 'إنشاء الحساب'),
      ],
    );
  }
}
