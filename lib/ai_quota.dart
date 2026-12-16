import 'package:cloud_firestore/cloud_firestore.dart';

import 'cloud_sync.dart';

/// Yapay zekâ günlük kullanım hakkının bulutta tutulan kopyası.
///
/// Telefondaki sayaç uygulama verisi silinince sıfırlanabildiği için, Google ile giriş
/// yapılmışsa kullanım ayrıca users/{uid}/meta/ai belgesinde sayılır. Firestore kuralları
/// sayacın sadece 1 artmasına, günün sunucu saatine göre olmasına ve günlük üst sınıra izin verir.
/// Giriş yapılmamışsa yalnızca telefondaki sayaç geçerlidir.
class AiQuota {
  /// Sunucu kuralıyla aynı gün tanımı: UTC gün numarası
  static int today() => DateTime.now().toUtc().millisecondsSinceEpoch ~/ 86400000;

  static DocumentReference<Map<String, dynamic>>? _doc() {
    final u = CloudSync.instance.user;
    if (u == null) return null;
    return FirebaseFirestore.instance.collection('users').doc(u.uid).collection('meta').doc('ai');
  }

  /// Bulut sayacına göre hak kaldı mı? (Bulut yoksa ya da okunamazsa engellemez.)
  static Future<bool> hasLeft(int limit) async {
    final ref = _doc();
    if (ref == null) return true;
    try {
      final snap = await ref.get().timeout(const Duration(seconds: 4));
      final d = snap.data();
      if (d == null || d['day'] != today()) return true;
      return ((d['count'] as num?) ?? 0) < limit;
    } catch (_) {
      return true;
    }
  }

  /// Başarılı bir istekten sonra bulut sayacını bir artırır.
  static Future<void> commit() async {
    final ref = _doc();
    if (ref == null) return;
    try {
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final d = snap.data();
        final day = today();
        final count = (d != null && d['day'] == day) ? ((d['count'] as num?)?.toInt() ?? 0) + 1 : 1;
        tx.set(ref, {'day': day, 'count': count});
      }).timeout(const Duration(seconds: 8));
    } catch (_) {
      // Sayaç yazılamadıysa (çevrimdışı, kural) cevap yine gösterilir; telefondaki sayaç geçerlidir.
    }
  }
}
