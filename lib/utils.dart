import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart';

String formatMoney(double v, AppSettings s) {
  final whole = (v - v.roundToDouble()).abs() < 0.005;
  return NumberFormat.currency(
    locale: s.languageCode == 'tr' ? 'tr_TR' : 'en_US',
    symbol: s.currencySymbol,
    decimalDigits: whole ? 0 : 2,
  ).format(v);
}

String formatQty(double q) {
  if ((q - q.roundToDouble()).abs() < 0.0001) return q.round().toString();
  return q.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');
}

String formatDate(DateTime d, String lang) => DateFormat('d MMM y', lang).format(d);

String formatTime(DateTime d) => DateFormat('HH:mm').format(d);

/// İşin bir saati var mı (00:00 saatsiz kabul edilir).
bool hasTime(DateTime d) => d.hour != 0 || d.minute != 0;

/// Ayın başı ve bir sonraki ayın başı.
(DateTime, DateTime) monthRange(DateTime d) => (DateTime(d.year, d.month), DateTime(d.year, d.month + 1));

/// "1.250,50", "1250.50", "1250" gibi girişleri sayıya çevirir.
double? parseAmount(String raw) {
  var s = raw.trim().replaceAll(' ', '').replaceAll('₺', '');
  if (s.isEmpty) return null;
  if (s.contains(',') && s.contains('.')) {
    if (s.lastIndexOf(',') > s.lastIndexOf('.')) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '');
    }
  } else if (s.contains(',')) {
    s = s.replaceAll(',', '.');
  }
  return double.tryParse(s);
}

/// Telefonu WhatsApp'ın beklediği uluslararası biçime çevirir.
/// Varsayılan ülke kodu Türkiye (90).
String normalizePhone(String raw, {String defaultCountryCode = '90'}) {
  var d = raw.replaceAll(RegExp(r'[^0-9+]'), '');
  if (d.startsWith('+')) return d.substring(1).replaceAll('+', '');
  d = d.replaceAll('+', '');
  if (d.startsWith('00')) return d.substring(2);
  if (d.startsWith('0')) return defaultCountryCode + d.substring(1);
  if (d.length == 10 && d.startsWith('5')) return defaultCountryCode + d;
  return d;
}

Future<bool> openWhatsApp(String phone, String text) async {
  final p = normalizePhone(phone);
  final uri = Uri.parse('https://wa.me/$p?text=${Uri.encodeComponent(text)}');
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> openMaps(String address) async {
  final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}');
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> callPhone(String phone) async {
  try {
    return await launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')));
  } catch (_) {
    return false;
  }
}

Future<bool> openUrl(String url) async {
  try {
    return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}


/// Arama için metni sadeleştirir: Türkçe küçük harf + harf işaretleri kaldırılır
/// ("Şükrü IŞIK" → "sukru isik"), böylece "sukru" yazınca "Şükrü" bulunur.
String foldTr(String s) {
  const map = {
    'I': 'i', 'İ': 'i', 'ı': 'i', 'i': 'i',
    'Ş': 's', 'ş': 's', 'Ğ': 'g', 'ğ': 'g', 'Ü': 'u', 'ü': 'u',
    'Ö': 'o', 'ö': 'o', 'Ç': 'c', 'ç': 'c', 'Â': 'a', 'â': 'a', 'Î': 'i', 'î': 'i', 'Û': 'u', 'û': 'u',
  };
  final b = StringBuffer();
  for (final ch in s.split('')) {
    b.write(map[ch] ?? ch.toLowerCase());
  }
  return b.toString();
}

/// Sorgudaki her kelime alanlardan birinde geçiyorsa eşleşir ("ahmet kombi").
/// Telefon için boşluk/tire yok sayılır; "#12" ya da "12" iş numarasını bulur.
bool matchQuery(String query, Iterable<String?> fields) {
  final q = foldTr(query.trim());
  if (q.isEmpty) return true;
  final hay = fields.where((f) => f != null && f.isNotEmpty).map((f) => foldTr(f!)).join(' \u0001 ');
  final hayDigits = hay.replaceAll(RegExp(r'[^0-9\u0001]'), '');
  for (final token in q.split(RegExp(r'\s+'))) {
    if (token.isEmpty) continue;
    final digits = token.replaceAll(RegExp(r'[^0-9]'), '');
    final isNumber = digits.isNotEmpty && digits.length == token.replaceAll(RegExp(r'[#+()\-]'), '').length;
    if (hay.contains(token)) continue;
    if (isNumber && digits.length >= 3 && hayDigits.contains(digits)) continue;
    return false;
  }
  return true;
}
