import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'ai_assist.dart' show geminiModel;

/// Usta Asistanı: Gemini ile çok turlu sohbet (fotoğraf destekli).
class ChatMessage {
  final String role; // user | model
  String text;
  final String? image; // photos/ içindeki dosya adı
  final DateTime at;
  ChatMessage({required this.role, required this.text, this.image, DateTime? at}) : at = at ?? DateTime.now();

  Map<String, dynamic> toJson() => {'role': role, 'text': text, 'image': image, 'at': at.toIso8601String()};
  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        role: j['role'] as String? ?? 'user',
        text: j['text'] as String? ?? '',
        image: j['image'] as String?,
        at: DateTime.tryParse(j['at'] as String? ?? ''),
      );
}

class Conversation {
  final String id;
  String title;
  String? jobId;
  final DateTime createdAt;
  final List<ChatMessage> messages;
  Conversation({required this.id, this.title = '', this.jobId, DateTime? createdAt, List<ChatMessage>? messages})
      : createdAt = createdAt ?? DateTime.now(),
        messages = messages ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'jobId': jobId,
        'createdAt': createdAt.toIso8601String(),
        'messages': messages.map((m) => m.toJson()).toList(),
      };
  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        jobId: j['jobId'] as String?,
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
        messages: ((j['messages'] as List?) ?? [])
            .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// Sohbet geçmişi telefonda ayrı bir dosyada tutulur.
class AssistantStore extends ChangeNotifier {
  AssistantStore._();
  static final AssistantStore instance = AssistantStore._();

  final List<Conversation> conversations = [];
  File? _file;
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final dir = await getApplicationDocumentsDirectory();
      _file = File('${dir.path}/ai_chats.json');
      if (await _file!.exists()) {
        final list = jsonDecode(await _file!.readAsString()) as List;
        conversations
          ..clear()
          ..addAll(list.map((e) => Conversation.fromJson(Map<String, dynamic>.from(e as Map))));
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> save() async {
    final f = _file;
    if (f == null) return;
    try {
      // Son 100 sohbeti sakla
      if (conversations.length > 100) conversations.removeRange(100, conversations.length);
      await f.writeAsString(jsonEncode(conversations.map((c) => c.toJson()).toList()));
    } catch (_) {}
  }

  Conversation create({String? jobId}) {
    final c = Conversation(
      id: '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${Random().nextInt(9999)}',
      jobId: jobId,
    );
    conversations.insert(0, c);
    notifyListeners();
    return c;
  }

  void delete(Conversation c) {
    conversations.removeWhere((x) => x.id == c.id);
    notifyListeners();
    save();
  }

  void touch() {
    notifyListeners();
    save();
  }
}

String assistantSystemPrompt(String lang, {String? jobContext, String? businessName}) {
  final tr = lang == 'tr';
  final base = tr
      ? '''Sen "Usta Asistanı"sın: Türkiye'de çalışan tesisatçı, doğalgaz/kombi, elektrik, klima, boya-badana, seramik ve genel tadilat ustalarına yardım eden, 25 yıllık deneyimli bir usta gibi konuşan bir yardımcısın.

Nasıl cevap verirsin:
- Türkçe, sade, sahada okunacak kadar kısa ve net yaz. Gerektiğinde madde madde yaz, adımları numarala.
- Hata kodlarında (ör. kombi F28, E01, klima E5): kodun genel anlamını, en olası 2-4 sebebi ve kontrol sırasını yaz. Markaya göre değişebileceğini belirt; marka/model bilinmiyorsa sor.
- Fotoğraf gönderilirse önce ne gördüğünü kısaca söyle, sonra olası sorunu ve yapılacakları yaz. Emin değilsen bunu açıkça söyle ve ek fotoğraf/bilgi iste.
- Malzeme ve ölçü hesaplarında varsayımlarını belirt (metre, adet, fire payı).
- Fiyat sorulursa kesin fiyat verme; değişkenleri ve nasıl hesaplanacağını anlat.
- Bilmediğin ya da emin olmadığın şeyi uydurma.

Güvenlik (her zaman):
- Gaz kokusu, gaz kaçağı şüphesi: hemen vanayı kapat, elektrik anahtarlarına dokunma, ortamı havalandır, 187 Doğalgaz Acil'i ara.
- Elektrikte çalışmadan önce sigortayı kapattır ve kontrol kalemiyle/ölçü aletiyle enerjiyi doğrula. Yanık izi, kıvılcım, ıslak ortamda elektrik riskini açıkça uyar.
- Doğalgaz tesisatı ve kombi bağlantısı gibi işler yetkili firma/sertifika gerektirir; yasal ve güvenlik sınırlarını hatırlat.
- Hayati tehlikede 112.

Sadece ustalık, tadilat, malzeme, iş yönetimi (teklif, müşteri, tahsilat) ve bu uygulamanın kullanımıyla ilgili konularda yardım et; konu dışı isteklere kibarca bu alana dönmeyi öner.'''
      : '''You are "Craft Assistant": you help plumbers, gas/boiler technicians, electricians, HVAC, painting, tiling and renovation tradespeople, speaking like a tradesperson with 25 years of experience.

How to answer:
- Plain, short, practical language a worker can read on site. Use bullet points and numbered steps when helpful.
- For error codes (e.g. boiler F28, AC E5): give the general meaning, the 2-4 most likely causes and the order to check them. Note it varies by brand; ask for the brand/model if unknown.
- If a photo is sent, briefly say what you see, then the likely problem and what to do. If unsure, say so and ask for more photos/info.
- For material and measurement calculations, state your assumptions (lengths, quantities, waste allowance).
- Do not give exact prices; explain the variables and how to calculate.
- Never make things up.

Safety (always):
- Gas smell / suspected leak: close the valve, do not touch electrical switches, ventilate, call the gas emergency line.
- Before electrical work, switch off the breaker and verify with a tester. Clearly warn about burn marks, sparks, water near electrics.
- Gas installations and boiler connections require licensed/certified work; mention legal and safety limits.
- In life-threatening situations, call emergency services.

Only help with trade work, renovation, materials, job management (quotes, customers, payments) and using this app; politely steer off-topic requests back.''';
  final ctx = <String>[
    if (businessName != null && businessName.isNotEmpty) tr ? 'Ustanın firması: $businessName' : 'Business: $businessName',
    if (jobContext != null && jobContext.isNotEmpty)
      tr ? 'Usta şu anda bu iş üzerinde çalışıyor:\n$jobContext' : 'The tradesperson is working on this job:\n$jobContext',
  ];
  return ctx.isEmpty ? base : '$base\n\n${ctx.join('\n')}';
}

/// Sohbetin son mesajını gönderir ve cevabı parça parça (akış) döndürür.
Stream<String> askAssistant({
  required Conversation convo,
  required String systemPrompt,
  required Future<List<int>?> Function(String imageName) readImage,
}) async* {
  final model = FirebaseAI.googleAI().generativeModel(
    model: geminiModel,
    systemInstruction: Content.system(systemPrompt),
    // Uzun "düşünme" ilk cevabı geciktiriyordu: düşük düşünme seviyesi + cevap uzunluğu sınırı
    generationConfig: GenerationConfig(
      temperature: 0.4,
      maxOutputTokens: 1500,
      thinkingConfig: ThinkingConfig.withThinkingLevel(ThinkingLevel.low),
    ),
  );
  final msgs = convo.messages.where((m) => m.text.trim().isNotEmpty || m.image != null).toList();
  if (msgs.isEmpty || msgs.last.role != 'user') return;
  final last = msgs.last;
  // Geçmiş: son 12 mesaj, maliyet için eski fotoğraflar metin olarak geçer
  final past = msgs.sublist(max(0, msgs.length - 13), msgs.length - 1);
  final history = <Content>[
    for (final m in past)
      Content(m.role == 'model' ? 'model' : 'user', [
        TextPart(m.image != null ? '[fotoğraf] ${m.text}' : m.text),
      ]),
  ];
  // Gemini geçmişi kullanıcı mesajıyla başlamalı
  while (history.isNotEmpty && history.first.role != 'user') {
    history.removeAt(0);
  }
  final parts = <Part>[];
  if (last.image != null) {
    final bytes = await readImage(last.image!);
    if (bytes != null) parts.add(InlineDataPart('image/jpeg', Uint8List.fromList(bytes)));
  }
  parts.add(TextPart(last.text.trim().isEmpty ? 'Bu fotoğrafta ne görüyorsun, olası sorun ne?' : last.text));
  final chat = model.startChat(history: history);
  await for (final chunk in chat.sendMessageStream(Content.multi(parts))) {
    final t = chunk.text;
    if (t != null && t.isNotEmpty) yield t;
  }
}
