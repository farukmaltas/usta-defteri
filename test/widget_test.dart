import 'package:flutter_test/flutter_test.dart';
import 'package:usta_defteri/utils.dart';

void main() {
  test('telefon normalleştirme', () {
    expect(normalizePhone('0532 123 45 67'), '905321234567');
    expect(normalizePhone('+49 151 2345678'), '491512345678');
    expect(normalizePhone('5321234567'), '905321234567');
  });

  test('tutar okuma', () {
    expect(parseAmount('1.250,50'), 1250.5);
    expect(parseAmount('1250.50'), 1250.5);
    expect(parseAmount('750'), 750);
    expect(parseAmount('abc'), null);
  });
}
