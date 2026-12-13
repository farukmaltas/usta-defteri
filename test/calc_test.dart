import 'package:flutter_test/flutter_test.dart';
import 'package:usta_defteri/calc.dart';

void main() {
  double? e(String s) => CalcParser.evaluate(s);

  test('dört işlem ve öncelik', () {
    expect(e('2+3×4'), 14);
    expect(e('(2+3)×4'), 20);
    expect(e('10÷4'), 2.5);
    expect(e('7−10'), -3);
    expect(e('2^10'), 1024);
    expect(e('√16+3²'), 13);
    expect(e('1,5+1,5'), 3);
  });

  test('yüzde hesap makinesi gibi', () {
    expect(e('200+10%'), 220);
    expect(e('200−10%'), 180);
    expect(e('200×10%'), 20);
    expect(e('50%'), 0.5);
    expect(e('1250+20%'), 1500);
  });

  test('hatalı ifade null', () {
    expect(e(''), isNull);
    expect(e('5÷0'), isNull);
    expect(e('3+'), isNull);
    expect(e('√-4'), isNull);
  });

  test('sayı okuma', () {
    expect(parseNum('1.250,5'), 1250.5);
    expect(parseNum('2,7'), 2.7);
    expect(parseNum('16'), 16);
  });

  test('usta formülleri', () {
    expect(TradeCalc.vatOnTop(1000, 20), (200, 1200));
    final (net, kdv) = TradeCalc.vatInside(1200, 20);
    expect(net, closeTo(1000, 1e-9));
    expect(kdv, closeTo(200, 1e-9));
    expect(TradeCalc.tiles(24, 10, 1.44).$2, 19); // 26,4 m² / 1,44 = 18,33 → 19 kutu
    expect(TradeCalc.room(3, 4, 2.5), (12, 35, 14));
    expect(TradeCalc.current(2300, 230, 1, 1), closeTo(10, 1e-9));
    expect(TradeCalc.voltageDrop(16, 25, 2.5, 230).$1, closeTo(5.696, 1e-3));
    expect(TradeCalc.pipeLitres(16, 10), closeTo(2.0106, 1e-3));
    expect(TradeCalc.paintLitres(50, 2, 10), 10);
  });
}
