import 'models.dart';

/// Sesli komuttan çıkarılan iş taslağı.
class VoiceDraft {
  String customerName;
  String? customerId;
  DateTime? date; // saat yoksa 00:00
  bool hasTime;
  String title;
  double? amount;
  final String raw;

  VoiceDraft({
    required this.raw,
    this.customerName = '',
    this.customerId,
    this.date,
    this.hasTime = false,
    this.title = '',
    this.amount,
  });
}

/// Türkçe büyük/küçük harf: İ→i, I→ı.
String trLower(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

String trUpperFirst(String s) {
  if (s.isEmpty) return s;
  final f = s[0];
  final up = f == 'i' ? 'İ' : (f == 'ı' ? 'I' : f.toUpperCase());
  return up + s.substring(1);
}

const _ones = {
  'sıfır': 0, 'bir': 1, 'iki': 2, 'üç': 3, 'dört': 4, 'beş': 5, 'altı': 6, 'yedi': 7, 'sekiz': 8, 'dokuz': 9,
};
const _tens = {
  'on': 10, 'yirmi': 20, 'otuz': 30, 'kırk': 40, 'elli': 50, 'altmış': 60, 'yetmiş': 70, 'seksen': 80, 'doksan': 90,
};
const _weekdays = [
  ('pazartesi', DateTime.monday),
  ('cumartesi', DateTime.saturday),
  ('salı', DateTime.tuesday),
  ('çarşamba', DateTime.wednesday),
  ('perşembe', DateTime.thursday),
  ('cuma', DateTime.friday),
  ('pazar', DateTime.sunday),
];
const _months = [
  'ocak', 'şubat', 'mart', 'nisan', 'mayıs', 'haziran', 'temmuz', 'ağustos', 'eylül', 'ekim', 'kasım', 'aralık',
];
const _honorifics = {
  'bey': 'Bey', 'beyin': 'Bey', 'beye': 'Bey', 'beyde': 'Bey', 'beyler': 'Bey',
  'hanım': 'Hanım', 'hanımın': 'Hanım', 'hanıma': 'Hanım', 'hanımda': 'Hanım',
  'abi': 'Abi', 'abinin': 'Abi', 'abiye': 'Abi', 'abla': 'Abla', 'ablanın': 'Abla', 'ablaya': 'Abla',
};
const _currency = {'lira', 'tl', '₺', 'liraya', 'liralık', 'lirası', 'liradan'};
const _priceWords = {'fiyat', 'fiyatı', 'ücret', 'ücreti', 'tutar', 'tutarı', 'toplam'};
const _stop = {
  'için', 'tane', 've', 'de', 'da', 'saat', 'saatte', 'lira', 'tl', 'bir', 'olarak', 'gelecek', 'gidilecek',
  'yapılacak', 'haftaya', 'sonra', 'gün', 'fiyat', 'fiyatı', 'ücret', 'ücreti', 'tutar', 'tutarı', 'toplam',
  'sabah', 'akşam', 'öğlen', 'öğleden', 'ayın', 'ki', 'şu', 'bu', 'kaydet', 'not', 'al', 'ekle',
};

bool _isDigits(String t) => RegExp(r'^\d+([.,]\d+)*$').hasMatch(t);
bool _isNumberWord(String t) => _ones.containsKey(t) || _tens.containsKey(t) || t == 'yüz' || t == 'bin';

double? _digitValue(String t) {
  if (!_isDigits(t)) return null;
  // 1.500 → 1500 ; 1.500,50 → 1500.5 ; 12,5 → 12.5
  var s = t;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  return double.tryParse(s);
}

/// "bin beş yüz" → 1500, "2 bin 500" → 2500
double? _numberFrom(List<String> toks) {
  double total = 0, current = 0;
  var any = false;
  for (final w in toks) {
    final d = _digitValue(w);
    if (d != null) {
      current += d;
      any = true;
    } else if (_ones.containsKey(w)) {
      current += _ones[w]!;
      any = true;
    } else if (_tens.containsKey(w)) {
      current += _tens[w]!;
      any = true;
    } else if (w == 'yüz') {
      current = (current == 0 ? 1 : current) * 100;
      any = true;
    } else if (w == 'bin') {
      total += (current == 0 ? 1 : current) * 1000;
      current = 0;
      any = true;
    } else {
      return null;
    }
  }
  return any ? total + current : null;
}

/// Ustanın sesli komutunu iş alanlarına ayırır.
/// Örnek: "Ahmet Bey yarın saat 10 kombi bakımı 1500 lira"
VoiceDraft parseVoice(String text, List<Customer> customers, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final draft = VoiceDraft(raw: text);
  final norm = trLower(text).replaceAll(RegExp(r"[!?;\n]"), ' ').replaceAll(RegExp(r',(?!\d)'), ' ');
  final toks = norm
      .split(RegExp(r'\s+'))
      .map((t) => t.replaceAll(RegExp(r"^[\.\-']+|[\.\-]+$"), ''))
      .where((t) => t.isNotEmpty)
      .toList();
  final used = List<bool>.filled(toks.length, false);

  // ---- Tutar: para biriminden geriye doğru sayı kelimeleri
  for (var i = 0; i < toks.length; i++) {
    final isCur = _currency.contains(toks[i]) || (toks[i] == 'türk' && i + 1 < toks.length && toks[i + 1].startsWith('lira'));
    if (!isCur) continue;
    var j = i - 1;
    while (j >= 0 && !used[j] && (_isDigits(toks[j]) || _isNumberWord(toks[j]))) {
      j--;
    }
    final nums = toks.sublist(j + 1, i);
    final v = _numberFrom(nums);
    if (v != null && v > 0) {
      draft.amount = v;
      for (var k = j + 1; k <= i; k++) {
        used[k] = true;
      }
      if (toks[i] == 'türk' && i + 1 < toks.length) used[i + 1] = true;
      break;
    }
  }
  // "fiyat 1500" gibi
  if (draft.amount == null) {
    for (var i = 0; i < toks.length - 1; i++) {
      if (!_priceWords.contains(toks[i])) continue;
      var j = i + 1;
      while (j < toks.length && (_isDigits(toks[j]) || _isNumberWord(toks[j]))) {
        j++;
      }
      final v = _numberFrom(toks.sublist(i + 1, j));
      if (v != null && v > 0) {
        draft.amount = v;
        for (var k = i; k < j; k++) {
          used[k] = true;
        }
        break;
      }
    }
  }

  // ---- Tarih
  DateTime? day;
  var nextWeek = false;
  for (var i = 0; i < toks.length; i++) {
    if (used[i]) continue;
    final t = toks[i];
    if (t == 'haftaya') {
      nextWeek = true;
      used[i] = true;
    } else if (t.startsWith('bugün')) {
      day = today;
      used[i] = true;
    } else if (t == 'yarından' && i + 1 < toks.length && toks[i + 1] == 'sonra') {
      day = today.add(const Duration(days: 2));
      used[i] = used[i + 1] = true;
    } else if (t == 'öbür' && i + 1 < toks.length && toks[i + 1].startsWith('gün')) {
      day = today.add(const Duration(days: 2));
      used[i] = used[i + 1] = true;
    } else if (t.startsWith('yarın')) {
      day = today.add(const Duration(days: 1));
      used[i] = true;
    } else if (t == 'ayın' && i + 1 < toks.length) {
      final n = int.tryParse(toks[i + 1].replaceAll(RegExp(r"\D"), ''));
      if (n != null && n >= 1 && n <= 31) {
        var d = DateTime(today.year, today.month, n);
        if (d.isBefore(DateTime(today.year, today.month, today.day))) d = DateTime(today.year, today.month + 1, n);
        day = d;
        used[i] = used[i + 1] = true;
      }
    } else {
      for (final w in _weekdays) {
        if (t.startsWith(w.$1)) {
          var diff = (w.$2 - today.weekday) % 7;
          if (diff == 0) diff = 7;
          day = today.add(Duration(days: diff));
          used[i] = true;
          break;
        }
      }
      if (day == null && i + 1 < toks.length) {
        final n = int.tryParse(t);
        final mi = _months.indexWhere((m) => toks[i + 1].startsWith(m));
        if (n != null && n >= 1 && n <= 31 && mi >= 0) {
          var d = DateTime(today.year, mi + 1, n);
          if (d.isBefore(DateTime(today.year, today.month, today.day))) d = DateTime(today.year + 1, mi + 1, n);
          day = d;
          used[i] = used[i + 1] = true;
        }
      }
    }
  }
  if (nextWeek) {
    final base = day ?? today;
    day = day != null && day.difference(today).inDays < 7 ? base.add(const Duration(days: 7)) : base;
    if (day == today) day = today.add(const Duration(days: 7));
  }

  // ---- Saat
  int? hour, minute;
  var pm = false, am = false;
  for (var i = 0; i < toks.length; i++) {
    final t = toks[i];
    if (t == 'akşam' || (t == 'öğleden' && i + 1 < toks.length && toks[i + 1] == 'sonra')) {
      pm = true;
      used[i] = true;
      if (t == 'öğleden') used[i + 1] = true;
    } else if (t == 'sabah') {
      am = true;
      used[i] = true;
    }
  }
  for (var i = 0; i < toks.length && hour == null; i++) {
    if (used[i]) continue;
    final t = toks[i];
    final hm = RegExp(r"^(\d{1,2})[:.](\d{2})(?:'?(?:da|de|ta|te))?$").firstMatch(t);
    final hda = RegExp(r"^(\d{1,2})'?(?:da|de|ta|te)$").firstMatch(t);
    if (hm != null) {
      hour = int.parse(hm.group(1)!);
      minute = int.parse(hm.group(2)!);
      used[i] = true;
    } else if (hda != null) {
      hour = int.parse(hda.group(1)!);
      minute = 0;
      used[i] = true;
    } else if (t == 'saat' && i + 1 < toks.length) {
      // "saat 10", "saat on", "saat on bir", "saat 10 buçuk"
      var j = i + 1;
      final parts = <String>[];
      while (j < toks.length && parts.length < 2 && (_isDigits(toks[j]) || _ones.containsKey(toks[j]) || _tens.containsKey(toks[j]))) {
        parts.add(toks[j]);
        j++;
      }
      final v = _numberFrom(parts);
      if (v != null && v >= 0 && v <= 24) {
        hour = v.floor();
        minute = ((v - v.floor()) * 100).round();
        used[i] = true;
        for (var k = i + 1; k < j; k++) {
          used[k] = true;
        }
        if (j < toks.length && toks[j].startsWith('buçuk')) {
          minute = 30;
          used[j] = true;
        }
      }
    } else if (t == 'öğlen' || t == 'öğle') {
      hour = 12;
      minute = 0;
      used[i] = true;
    }
  }
  if (hour != null) {
    if (pm && hour < 12) hour += 12;
    if (!pm && !am && hour >= 1 && hour <= 6) hour += 12; // ustalar gece 3'te işe gitmez
    if (minute == null || minute > 59) minute = 0;
    day ??= today;
  }
  if (day != null) {
    draft.date = DateTime(day.year, day.month, day.day, hour ?? 0, minute ?? 0);
    draft.hasTime = hour != null;
  }

  // ---- Müşteri: önce kayıtlı müşteriler
  for (final c in customers) {
    final parts = trLower(c.name).split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) continue;
    for (var i = 0; i + parts.length <= toks.length; i++) {
      var ok = true;
      for (var k = 0; k < parts.length; k++) {
        if (used[i + k] || !toks[i + k].startsWith(parts[k])) {
          ok = false;
          break;
        }
      }
      if (ok) {
        draft.customerId = c.id;
        draft.customerName = c.name;
        for (var k = 0; k < parts.length; k++) {
          used[i + k] = true;
        }
        if (i + parts.length < toks.length && _honorifics.containsKey(toks[i + parts.length])) {
          used[i + parts.length] = true;
        }
        break;
      }
    }
    if (draft.customerId != null) break;
  }
  // "Ahmet Bey" gibi: hitap kelimesinden önceki 1-2 kelime
  if (draft.customerId == null) {
    for (var i = 1; i < toks.length; i++) {
      final h = _honorifics[toks[i]];
      if (h == null || used[i]) continue;
      final nameIdx = <int>[];
      for (var j = i - 1; j >= 0 && nameIdx.length < 2; j--) {
        if (used[j] || !RegExp(r'^[a-zçğıöşü]+$').hasMatch(toks[j]) || _stop.contains(toks[j])) break;
        nameIdx.insert(0, j);
      }
      if (nameIdx.isEmpty) continue;
      final firstNames = nameIdx.map((k) => trUpperFirst(toks[k])).join(' ');
      // Kayıtlı müşteride aynı ad tek kişiyse onu seç
      final matches = customers.where((c) => trLower(c.name).startsWith(trLower(firstNames))).toList();
      if (matches.length == 1) {
        draft.customerId = matches.first.id;
        draft.customerName = matches.first.name;
      } else {
        draft.customerName = '$firstNames $h';
      }
      for (final k in nameIdx) {
        used[k] = true;
      }
      used[i] = true;
      break;
    }
  }

  // ---- Başlık: kalan kelimeler
  final rest = <String>[];
  for (var i = 0; i < toks.length; i++) {
    if (used[i] || _stop.contains(toks[i])) continue;
    rest.add(toks[i]);
  }
  draft.title = trUpperFirst(rest.join(' ').trim());
  return draft;
}
