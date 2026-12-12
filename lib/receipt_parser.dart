import 'voice_parser.dart' show trLower;

class ReceiptItem {
  String name;
  double qty;
  double unitPrice; // alış birim fiyatı
  bool include;

  ReceiptItem({required this.name, this.qty = 1, this.unitPrice = 0, this.include = true});

  double get total => qty * unitPrice;
}

class ReceiptResult {
  String vendor;
  DateTime? date;
  double? total; // fişte yazan toplam
  final List<ReceiptItem> items;

  ReceiptResult({this.vendor = '', this.date, this.total, List<ReceiptItem>? items}) : items = items ?? [];

  double get itemsSum => items.where((i) => i.include).fold(0.0, (s, i) => s + i.total);
}

final _price = RegExp(r'\*?\s*(\d{1,3}(?:\.\d{3})+,\d{2}|\d+,\d{2}|\d+\.\d{2})(?!\d)');
/// "2 AD X 180,00", "3 X 45,50", "2,000 KG X 30,00" — adet için mutlaka X/* ve birim fiyat aranır
/// (böylece "%20" KDV oranı ya da "20MM" ölçüsü adet sanılmaz).
final _qty = RegExp(
    r'(?<![%\d.,])(\d+(?:[.,]\d{1,3})?)\s*(?:ad\.?|adet|pk|paket|kg|mt|lt)?\s*[x\*]\s*(\d{1,3}(?:\.\d{3})+,\d{2}|\d+,\d{2})',
    caseSensitive: false);
final _date = RegExp(r'(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})');
const _skipWords = [
  'toplam', 'top', 'kdv', 'topkdv', 'nakit', 'kredi', 'kart', 'para üstü', 'paraüstü', 'fiş', 'fis', 'z no', 'ekü', 'eku',
  'mersis', 'vkn', 'vergi', 'tel', 'tarih', 'saat', 'ara toplam', 'indirim', 'iade', 'banka', 'onay', 'pos', 'no:', 'kasiyer',
  'teşekkür', 'tesekkur', 'www', 'adres', 'mah', 'cad', 'sok', 'v.d', 'vd.', 'ödeme', 'odeme', 'bakiye',
];

double _num(String s) {
  var t = s.replaceAll(' ', '');
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  }
  return double.tryParse(t) ?? 0;
}

bool _hasSkipWord(String low) {
  for (final w in _skipWords) {
    if (RegExp('(^|[^a-zçğıöşü])${RegExp.escape(w)}([^a-zçğıöşü]|\$)').hasMatch(low)) return true;
  }
  return false;
}

String _cleanName(String row) {
  var s = row.replaceAll(_qty, ' ');
  s = s.replaceAll(_price, ' ');
  s = s.replaceAll(RegExp(r'%\s*\d+'), ' ');
  s = s.replaceAll(RegExp(r'[*#=_|]+'), ' ');
  s = s.replaceAll(RegExp(r'\b\d{6,}\b'), ' '); // barkod
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s;
}

int _letters(String s) => RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]').allMatches(s).length;

/// Satırlara ayrılmış fiş metninden ürün, adet ve fiyatları çıkarır.
ReceiptResult parseReceipt(List<String> rows) {
  final res = ReceiptResult();
  double? pendingQty;
  double? pendingUnit;

  for (final raw in rows) {
    final row = raw.trim();
    if (row.isEmpty) continue;
    final low = trLower(row);

    // Tarih
    if (res.date == null) {
      final d = _date.firstMatch(row);
      if (d != null) {
        var y = int.parse(d.group(3)!);
        if (y < 100) y += 2000;
        final mo = int.parse(d.group(2)!), da = int.parse(d.group(1)!);
        if (mo >= 1 && mo <= 12 && da >= 1 && da <= 31) res.date = DateTime(y, mo, da);
      }
    }

    final prices = _price.allMatches(row).map((m) => _num(m.group(1)!)).toList();

    // Toplam satırı
    if (RegExp(r'(^|\s)(genel\s+)?top(lam)?(\s|:|\*|$)').hasMatch(low) && !low.contains('kdv') && !low.contains('ara')) {
      if (prices.isNotEmpty) res.total = prices.last;
      continue;
    }

    // Satıcı adı: ilk anlamlı satır
    if (res.vendor.isEmpty && prices.isEmpty && _letters(row) >= 3 && !_hasSkipWord(low)) {
      res.vendor = row;
      continue;
    }

    if (_hasSkipWord(low)) continue;

    // Ayrı satırda "2 AD X 45,00"
    final q = _qty.firstMatch(row);
    final nameOnly = _cleanName(row);
    if (q != null && _letters(nameOnly) < 2) {
      pendingQty = _num(q.group(1)!);
      pendingUnit = _num(q.group(2)!);
      continue;
    }

    if (prices.isEmpty || _letters(nameOnly) < 2) continue;
    final lineTotal = prices.last;
    var qty = 1.0;
    double? unit;
    if (q != null) {
      qty = _num(q.group(1)!);
      unit = _num(q.group(2)!);
    } else if (pendingQty != null) {
      qty = pendingQty;
      unit = pendingUnit;
    }
    if (qty <= 0) qty = 1;
    unit ??= lineTotal / qty;
    res.items.add(ReceiptItem(name: nameOnly, qty: qty, unitPrice: double.parse(unit.toStringAsFixed(2))));
    pendingQty = null;
    pendingUnit = null;
  }
  return res;
}
