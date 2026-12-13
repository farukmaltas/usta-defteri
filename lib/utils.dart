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
