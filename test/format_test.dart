import 'package:flutter_test/flutter_test.dart';
import 'package:mansoursoft/core/format.dart';

void main() {
  test('تنسيق المبالغ والكميات', () {
    expect(money(1234.5), '1,234.50');
    expect(money('-0.001'), '0.00');
    expect(money(-2500), '-2,500.00');
    expect(qty(12), '12');
    expect(qty(1.5), '1.5');
    expect(qty(1234.125), '1,234.125');
    expect(n('abc'), 0);
    expect(n('3.5'), 3.5);
  });

  test('وسيلة الدفع', () {
    expect(isCredit('آجل'), true);
    expect(isCredit('اجل'), true);
    expect(payOf({'payment_method': 'شبكة'}), payBank);
    expect(payOf({'payment_method': '', 'status': 'معلقة'}), payCredit);
    expect(payOf({'payment_method': 'نقدي'}), payCash);
  });
}
