// إعدادات الاتصال بمشروع Supabase
// ضع القيم من: Supabase ← Project Settings ← API (أو زر Connect)
//   - Project URL
//   - anon / publishable key  (المفتاح العام — آمن داخل التطبيق)
// أو مرّرها وقت التشغيل:
//   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=...
class AppConfig {
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://yjbcyqblykfjxryfimge.supabase.co',
  );

  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_qBjeTxXLS9lc48hfCoqMrw_eR1-SeBL',
  );

  /// اسم الـ Edge Function التي تحمل منطق البرنامج
  static const functionName = 'api';

  static bool get isConfigured =>
      !supabaseUrl.contains('YOUR-PROJECT-REF') && !supabaseAnonKey.contains('YOUR-SUPABASE');
}
