import 'package:flutter_test/flutter_test.dart';
import 'package:usta_defteri/receipt_parser.dart';

void main() {
  test('tipik toptancı fişi', () {
    final r = parseReceipt([
      'ÖZKAN YAPI MARKET',
      'Kadıköy / İSTANBUL',
      'TARİH: 12.12.2026   SAAT: 10:42',
      'FİŞ NO: 0045',
      'PPR BORU 20MM        %20   *425,00',
      '2 AD X 180,00',
      'SIFON SPİRAL         %20   *360,00',
      'ANKASTRE BATARYA     %20 *2.400,00',
      'TOPKDV                     *530,83',
      'TOPLAM                   *3.185,00',
      'NAKİT                    *3.185,00',
    ]);
    expect(r.vendor, 'ÖZKAN YAPI MARKET');
    expect(r.date, DateTime(2026, 12, 12));
    expect(r.total, 3185);
    expect(r.items.length, 3);
    expect(r.items[0].name, 'PPR BORU 20MM');
    expect(r.items[0].qty, 1);
    expect(r.items[0].unitPrice, 425);
    expect(r.items[1].name, 'SIFON SPİRAL');
    expect(r.items[1].qty, 2);
    expect(r.items[1].unitPrice, 180);
    expect(r.items[2].unitPrice, 2400);
    expect(r.itemsSum, 3185);
  });

  test('aynı satırda adet', () {
    final r = parseReceipt([
      'YILDIZ ELEKTRİK',
      'NYA KABLO 2,5MM 3 AD X 45,50  136,50',
      'TOPLAM 136,50',
    ]);
    expect(r.items.single.qty, 3);
    expect(r.items.single.unitPrice, 45.5);
    expect(r.total, 136.5);
  });
}
