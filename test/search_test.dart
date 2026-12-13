import 'package:flutter_test/flutter_test.dart';
import 'package:usta_defteri/utils.dart';

void main() {
  test('Türkçe harf duyarsız', () {
    expect(foldTr('Şükrü IŞIK'), 'sukru isik');
    expect(matchQuery('sukru', ['Şükrü Yılmaz']), isTrue);
    expect(matchQuery('ISIK', ['Ahmet Işık']), isTrue);
    expect(matchQuery('çağrı', ['Cagri Usta']), isTrue);
  });

  test('çok kelimeli arama: her kelime bir alanda geçmeli', () {
    expect(matchQuery('ahmet kombi', ['Ahmet Bey', 'Kombi bakımı']), isTrue);
    expect(matchQuery('ahmet klima', ['Ahmet Bey', 'Kombi bakımı']), isFalse);
  });

  test('telefon boşluk ve tire fark etmez', () {
    expect(matchQuery('0532 123', ['Ali', '05321234567']), isTrue);
    expect(matchQuery('532-123-45', ['Ali', '0532 123 45 67']), isTrue);
  });

  test('iş numarası', () {
    expect(matchQuery('#12', ['#12', 'Banyo']), isTrue);
    expect(matchQuery('', ['x']), isTrue);
  });
}
