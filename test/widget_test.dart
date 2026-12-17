// يمنع «flutter create .» من توليد اختبار افتراضي يشير إلى MyApp غير موجود
import 'package:flutter_test/flutter_test.dart';
import 'package:mansoursoft/core/format.dart';

void main() {
  test('صافي الفاتورة', () {
    expect(money(n('150') - n('10.5')), '139.50');
  });
}
