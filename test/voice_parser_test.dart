import 'package:flutter_test/flutter_test.dart';
import 'package:usta_defteri/models.dart';
import 'package:usta_defteri/voice_parser.dart';

void main() {
  // 12 Aralık 2026 Cumartesi, saat 18:00
  final now = DateTime(2026, 12, 12, 18);
  final customers = [
    Customer(id: 'c1', name: 'Ayşe Çelik'),
    Customer(id: 'c2', name: 'Mehmet Demir'),
  ];

  test('Ahmet Bey yarın saat 10 kombi bakımı 1500 lira', () {
    final d = parseVoice('Ahmet Bey, yarın saat 10, kombi bakımı, 1500 lira', customers, now: now);
    expect(d.customerName, 'Ahmet Bey');
    expect(d.customerId, isNull);
    expect(d.date, DateTime(2026, 12, 13, 10, 0));
    expect(d.hasTime, isTrue);
    expect(d.title, 'Kombi bakımı');
    expect(d.amount, 1500);
  });

  test('kayıtlı müşteri, gün adı, saat:dakika, "2 bin" tutar', () {
    final d = parseVoice('ayşe çelik pazartesi 14:30 su kaçağı tespiti 2 bin lira', customers, now: now);
    expect(d.customerId, 'c1');
    expect(d.date, DateTime(2026, 12, 14, 14, 30));
    expect(d.title, 'Su kaçağı tespiti');
    expect(d.amount, 2000);
  });

  test('yazıyla tutar ve öğleden sonra', () {
    final d = parseVoice('Mehmet bey cuma öğleden sonra saat 3 lavabo değişimi bin beş yüz lira', customers, now: now);
    expect(d.customerId, 'c2');
    expect(d.date, DateTime(2026, 12, 18, 15, 0));
    expect(d.title, 'Lavabo değişimi');
    expect(d.amount, 1500);
  });

  test('tarih ve tutar yoksa sadece başlık', () {
    final d = parseVoice('Petek temizliği', customers, now: now);
    expect(d.date, isNull);
    expect(d.amount, isNull);
    expect(d.title, 'Petek temizliği');
  });

  test('15 ocak ve 10da', () {
    final d = parseVoice('Zeynep hanım 15 ocak 10da klima montajı fiyat 3500', customers, now: now);
    expect(d.customerName, 'Zeynep Hanım');
    expect(d.date, DateTime(2027, 1, 15, 10, 0));
    expect(d.title, 'Klima montajı');
    expect(d.amount, 3500);
  });
}
