import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'cloud_sync.dart';

/// Yapay zekâ cevabı bildirme nedenleri (Google Play üretken yapay zekâ politikası).
const aiReportReasons = ['offensive', 'dangerous', 'wrong', 'other'];

/// Bildirimi Firestore'daki "ai_reports" koleksiyonuna yazar (yalnızca geliştirici okuyabilir).
/// İnternet yoksa telefonda sıraya alınır, bağlantı gelince gönderilir. Fotoğraf gönderilmez.
Future<void> sendAiReport({
  required String reason,
  required String note,
  required String answer,
  required String question,
  required bool hadPhoto,
  required String lang,
}) async {
  if (!CloudSync.instance.ready) throw StateError('Firebase hazır değil');
  String cut(String s, int n) => s.length > n ? s.substring(0, n) : s;
  final doc = FirebaseFirestore.instance.collection('ai_reports').doc();
  // Sunucu onayını bekleme: çevrimdışıyken de bildirim kaybolmaz
  doc.set({
    'reason': reason,
    'note': cut(note.trim(), 1000),
    'answer': cut(answer, 6000),
    'question': cut(question, 2000),
    'hadPhoto': hadPhoto,
    'lang': lang,
    'uid': FirebaseAuth.instance.currentUser?.uid,
    'createdAt': FieldValue.serverTimestamp(),
  }).catchError((_) {});
}
