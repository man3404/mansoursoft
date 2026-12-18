import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

/// خطأ قادم من الخادم برسالة عربية جاهزة للعرض
class ApiException implements Exception {
  ApiException(this.message, {this.auth = false, this.subscription = false});
  final String message;

  /// انتهى الاشتراك — العملية مرفوضة (العرض مسموح)
  final bool subscription;

  /// انتهت الجلسة أو حُذف الحساب ← يجب تسجيل الدخول من جديد
  final bool auth;

  @override
  String toString() => message;
}

/// كل عمليات البيانات تمر عبر Edge Function واحدة اسمها «api» على Supabase
/// (نفس نقطة /api/rpc في نسخة الويب).
class Api {
  Api._();
  static final Api I = Api._();

  static const _tokenKey = 'ms_session';
  static const _widKey = 'ms_wid';

  String? token;

  /// المستودع الحالي — يُرسل مع كل طلب
  int? warehouseId;

  /// يُستدعى عند انتهاء الجلسة (يعيد التطبيق لشاشة الدخول)
  void Function()? onAuthLost;

  /// يُستدعى عند رفض عملية بسبب انتهاء الاشتراك
  void Function()? onSubscriptionBlocked;

  Future<void> restore() async {
    final p = await SharedPreferences.getInstance();
    token = p.getString(_tokenKey);
  }

  Future<int?> savedWarehouse() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_widKey);
  }

  Future<void> saveWarehouse(int id) async {
    warehouseId = id;
    final p = await SharedPreferences.getInstance();
    await p.setInt(_widKey, id);
  }

  Future<void> _saveToken(String? t) async {
    token = t;
    final p = await SharedPreferences.getInstance();
    if (t == null) {
      await p.remove(_tokenKey);
    } else {
      await p.setString(_tokenKey, t);
    }
  }

  Future<dynamic> _invoke(String fn, Map<String, dynamic> args) async {
    if (!AppConfig.isConfigured) {
      throw ApiException('لم تُضبط بيانات Supabase بعد — عدّل الملف lib/config.dart');
    }
    FunctionResponse res;
    try {
      res = await Supabase.instance.client.functions.invoke(
        AppConfig.functionName,
        body: {'fn': fn, 'args': args},
        headers: {'x-session': token ?? ''},
      );
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map && d['error'] != null) throw ApiException(d['error'].toString());
      if (e.status == 404) {
        throw ApiException('الدالة «api» غير منشورة على Supabase — نفّذ: supabase functions deploy api');
      }
      throw ApiException('خطأ من الخادم (${e.status}) ${e.reasonPhrase ?? ''}'.trim());
    } catch (e) {
      throw ApiException('تعذّر الاتصال بالخادم — تحقق من الإنترنت ($e)');
    }
    dynamic data = res.data;
    if (data is String) {
      try {
        data = jsonDecode(data);
      } catch (_) {
        throw ApiException('رد غير متوقع من الخادم');
      }
    }
    if (data is! Map) throw ApiException('رد غير متوقع من الخادم');
    if (data['error'] != null) {
      final auth = data['auth'] == true;
      if (auth) {
        await _saveToken(null);
        onAuthLost?.call();
      }
      final sub = data['subscription'] == true;
      if (sub) onSubscriptionBlocked?.call();
      throw ApiException(data['error'].toString(), auth: auth, subscription: sub);
    }
    return data['data'];
  }

  /// استدعاء عملية — المستودع الحالي يُضاف تلقائياً (ويمكن تجاوزه بتمرير warehouse_id)
  Future<dynamic> call(String fn, [Map<String, dynamic> args = const {}]) {
    return _invoke(fn, {'warehouse_id': warehouseId, ...args});
  }

  Future<Map<String, dynamic>> login(String username, String password) async {
    final d = await _invoke('login', {'username': username, 'password': password});
    await _saveToken(d['token'] as String?);
    return Map<String, dynamic>.from(d['user'] as Map);
  }

  Future<Map<String, dynamic>> signup(Map<String, dynamic> form) async {
    final d = await _invoke('signup', form);
    await _saveToken(d['token'] as String?);
    return Map<String, dynamic>.from(d['user'] as Map);
  }

  Future<void> logout() => _saveToken(null);
}

/// اختصار: api('products') بدل Api.I.call('products')
Future<dynamic> api(String fn, [Map<String, dynamic> args = const {}]) => Api.I.call(fn, args);

/// تحويل آمن لقائمة خرائط
List<Map<String, dynamic>> asList(dynamic v) => v is List
    ? [
        for (final e in v)
          if (e is Map) Map<String, dynamic>.from(e),
      ]
    : <Map<String, dynamic>>[];

/// تحويل آمن لخريطة (أي قيمة أخرى مثل true أو null تصبح خريطة فارغة)
Map<String, dynamic> asMap(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
