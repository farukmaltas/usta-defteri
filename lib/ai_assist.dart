import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';

/// Gemini (Firebase AI Logic) ile fotoğraftan arıza ve malzeme önerisi.
/// Sonuç her zaman ÖNERİDİR; usta onaylar veya düzeltir.
const geminiModel = 'gemini-3.8-flash';

/// Sohbet için düşük gecikmeli model (cevap birkaç saniyede başlar)
const geminiChatModel = 'gemini-3.5-flash-lite';

class AiMaterial {
  String name;
  double qty;
  String unit;
  bool include = true;
  AiMaterial(this.name, this.qty, this.unit);
}

class AiSuggestion {
  final String problem;
  final String confidence; // low | medium | high
  final List<String> steps;
  final List<AiMaterial> materials;
  final String safety;
  final double? laborEstimate;
  AiSuggestion({
    required this.problem,
    required this.confidence,
    required this.steps,
    required this.materials,
    required this.safety,
    this.laborEstimate,
  });
}

String _prompt(String lang, String note) {
  final tr = lang == 'tr';
  return '''
${tr ? 'Sen 20 yıllık deneyimli bir tesisat, doğalgaz ve elektrik ustasısın. Türkiye\'de çalışıyorsun.' : 'You are a tradesperson with 20 years of plumbing, gas and electrical experience.'}
${tr ? 'Fotoğraftaki arızayı/işi incele.' : 'Inspect the fault or job in the photo.'}
${note.trim().isEmpty ? '' : (tr ? 'Ustanın notu: $note' : 'Note from the tradesperson: $note')}
${tr ? 'Yalnızca şu JSON ile, Türkçe cevap ver:' : 'Answer only with this JSON, in English:'}
{"problem": "olası sorun, 1-2 cümle",
 "confidence": "low|medium|high",
 "steps": ["yapılacak iş adımları, en fazla 6"],
 "materials": [{"name": "malzeme adı", "qty": 1, "unit": "pcs|m|m2|kg|lt|pack|set"}],
 "labor_estimate_try": 0,
 "safety": "varsa güvenlik uyarısı, yoksa boş"}
${tr ? 'Kurallar: Emin değilsen confidence=low yaz ve bunu problem içinde belirt. Kesin teşhis koyma, olasılık olarak yaz. Gaz kokusu, yanık izi, kıvılcım, su ile elektrik teması gibi tehlike görürsen safety alanında açıkça uyar (doğalgaz kaçağında 187 Doğalgaz Acil). Fotoğraf bir arıza/iş göstermiyorsa problem alanına bunu yaz ve materials boş olsun. labor_estimate_try bilmiyorsan 0.' : 'Rules: if unsure use confidence=low and say so. Do not give a definitive diagnosis. Flag hazards (gas smell, burn marks, sparks, water near electrics) clearly in safety. If the photo shows no fault or job, say so and leave materials empty. labor_estimate_try 0 if unknown.'}
''';
}

Future<AiSuggestion> suggestFromPhoto(Uint8List jpeg, {String note = '', String lang = 'tr'}) async {
  final model = FirebaseAI.googleAI().generativeModel(
    model: geminiModel,
    generationConfig: GenerationConfig(
      responseMimeType: 'application/json',
      temperature: 0.3,
      thinkingConfig: ThinkingConfig.withThinkingLevel(ThinkingLevel.minimal),
    ),
  );
  final res = await model.generateContent([
    Content.multi([TextPart(_prompt(lang, note)), InlineDataPart('image/jpeg', jpeg)]),
  ]);
  var text = (res.text ?? '').trim();
  // Model bazen ```json ... ``` ile sarabilir
  text = text.replaceAll(RegExp(r'^```(json)?', multiLine: true), '').replaceAll('```', '').trim();
  final m = jsonDecode(text) as Map<String, dynamic>;
  double n(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
  return AiSuggestion(
    problem: '${m['problem'] ?? ''}',
    confidence: '${m['confidence'] ?? 'low'}',
    steps: ((m['steps'] as List?) ?? []).map((e) => '$e').toList(),
    materials: ((m['materials'] as List?) ?? [])
        .whereType<Map>()
        .map((e) => AiMaterial('${e['name'] ?? ''}', n(e['qty']) <= 0 ? 1 : n(e['qty']), '${e['unit'] ?? 'pcs'}'))
        .where((x) => x.name.isNotEmpty)
        .toList(),
    safety: '${m['safety'] ?? ''}',
    laborEstimate: n(m['labor_estimate_try']) > 0 ? n(m['labor_estimate_try']) : null,
  );
}
