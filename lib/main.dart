import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'core/app_state.dart';
import 'pages/login_page.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.isConfigured) {
    await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
  }
  final state = AppState();
  await state.boot();
  runApp(MansourSoftApp(state: state));
}

class MansourSoftApp extends StatelessWidget {
  const MansourSoftApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'MansourSoft',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const _Root(),
      ),
    );
  }
}

/// يعرض شاشة الدخول أو النظام حسب حالة الجلسة
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!AppConfig.isConfigured) return const _NotConfigured();
    if (app.user == null) {
      if (app.loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      return const LoginPage();
    }
    return const Shell();
  }
}

class _NotConfigured extends StatelessWidget {
  const _NotConfigured();
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'اضبط رابط مشروع Supabase والمفتاح العام في الملف lib/config.dart\n'
            'ثم أعد تشغيل التطبيق.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, height: 1.8),
          ),
        ),
      ),
    );
  }
}
