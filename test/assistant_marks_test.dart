import 'package:flutter_test/flutter_test.dart';
import 'package:usta_defteri/assistant.dart';

void main() {
  test('işaretler metinden ayrılır', () {
    const t = 'Röle (1) burada, sigorta (2) yanında.\n[[İŞARET|Röle K1|120,340,260,480]]\n[[İŞARET|Sigorta F1|600,100,700,180]]';
    final (clean, marks) = splitMarks(t);
    expect(clean, 'Röle (1) burada, sigorta (2) yanında.');
    expect(marks.length, 2);
    expect(marks[0].label, 'Röle K1');
    expect(marks[0].ymin, 120);
    expect(marks[0].xmax, 480);
  });

  test('yazılırken yarım kalan işaret gizlenir', () {
    final (clean, marks) = splitMarks('Cevap metni\n[[İŞARET|Rö');
    expect(clean, 'Cevap metni');
    expect(marks, isEmpty);
  });

  test('ters verilen ve 1000 üstü koordinatlar düzeltilir', () {
    final (_, marks) = splitMarks('[[MARK|x|500,900,100,1200]]');
    expect(marks.single.ymin, 100);
    expect(marks.single.ymax, 500);
    expect(marks.single.xmax, 1000);
  });

  test('soru fotoğrafı: sonraki soruda önceki fotoğraf kullanılır', () {
    final msgs = [
      ChatMessage(role: 'user', text: 'kart', image: 'ai_1.jpg'),
      ChatMessage(role: 'model', text: 'tamam'),
      ChatMessage(role: 'user', text: 'röle nerede?'),
    ];
    expect(activePhoto(msgs), 'ai_1.jpg');
  });

  test('güvenlik kartı: gaz ve elektrik algılanır, "fazla" kelimesi elektrik sayılmaz', () {
    expect(safetyKind('Kombide gaz kokusu var', ''), SafetyKind.gas);
    expect(safetyKind('Pano neden atıyor?', ''), SafetyKind.electric);
    expect(safetyKind('KAÇAK AKIM rölesi', ''), SafetyKind.electric);
    expect(safetyKind('Fazla boya aldım, ne yapayım?', ''), isNull);
    expect(safetyKind('Fayans fire oranı', 'Yüzde 10 ekleyin'), isNull);
  });
}
