import 'dart:math' as math;

/// Hesap makinesi ifadesi çözücü.
/// Desteklenenler: + − × ÷ ^ ( ) % √ ², ondalık için virgül veya nokta.
/// Yüzde, hesap makinesi gibi çalışır: 200+10% = 220, 200−10% = 180, 200×10% = 20, 50% = 0,5
class CalcParser {
  final String _s;
  int _i = 0;
  CalcParser._(this._s);

  /// İfadeyi hesaplar; geçersiz/eksik ifadede null döner.
  static double? evaluate(String input) {
    final src = input
        .replaceAll(' ', '')
        .replaceAll('×', '*')
        .replaceAll('x', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-')
        .replaceAll(',', '.');
    if (src.isEmpty) return null;
    try {
      final p = CalcParser._(src);
      final (v, _) = p._expr();
      if (p._i != src.length) return null;
      if (v.isNaN || v.isInfinite) return null;
      return v;
    } catch (_) {
      return null;
    }
  }

  String? get _peek => _i < _s.length ? _s[_i] : null;

  // expr := term (('+'|'-') term)*
  (double, bool) _expr() {
    var (v, pct) = _term();
    if (pct) v = v / 100;
    pct = false;
    while (_peek == '+' || _peek == '-') {
      final op = _s[_i++];
      final (r, rp) = _term();
      final rhs = rp ? v * r / 100 : r; // 200+10% → 200 + 20
      v = op == '+' ? v + rhs : v - rhs;
    }
    return (v, false);
  }

  // term := power (('*'|'/') power)*
  (double, bool) _term() {
    var (v, pct) = _power();
    var single = true;
    while (_peek == '*' || _peek == '/') {
      if (single && pct) v = v / 100;
      single = false;
      final op = _s[_i++];
      var (r, rp) = _power();
      if (rp) r = r / 100;
      if (op == '*') {
        v = v * r;
      } else {
        if (r == 0) throw StateError('0 ile bölme');
        v = v / r;
      }
    }
    return (v, single && pct);
  }

  // power := unary ('^' power)?
  (double, bool) _power() {
    var (v, pct) = _unary();
    if (_peek == '^') {
      _i++;
      if (pct) v = v / 100;
      final (e, ep) = _power();
      return (math.pow(v, ep ? e / 100 : e).toDouble(), false);
    }
    return (v, pct);
  }

  // unary := '-' unary | '+' unary | '√' unary | postfix
  (double, bool) _unary() {
    final c = _peek;
    if (c == '-') {
      _i++;
      final (v, p) = _unary();
      return (-v, p);
    }
    if (c == '+') {
      _i++;
      return _unary();
    }
    if (c == '√') {
      _i++;
      final (v, p) = _unary();
      final x = p ? v / 100 : v;
      if (x < 0) throw StateError('negatif kök');
      return (math.sqrt(x), false);
    }
    return _postfix();
  }

  // postfix := primary ('²' | '%')*
  (double, bool) _postfix() {
    var v = _primary();
    var pct = false;
    while (_peek == '²' || _peek == '%') {
      if (_s[_i++] == '²') {
        if (pct) v = v / 100;
        pct = false;
        v = v * v;
      } else {
        if (pct) v = v / 100;
        pct = true;
      }
    }
    return (v, pct);
  }

  double _primary() {
    if (_peek == '(') {
      _i++;
      final (v, _) = _expr();
      if (_peek == ')') _i++; // kapanmamış parantez sonda kabul edilir
      return v;
    }
    final start = _i;
    while (_i < _s.length && ('0123456789.'.contains(_s[_i]))) {
      _i++;
    }
    if (start == _i) throw const FormatException('sayı bekleniyor');
    return double.parse(_s.substring(start, _i));
  }
}

/// Metin alanındaki sayıyı okur ("1.250,5" / "1250.5" / "1250,5").
double? parseNum(String s) {
  var t = s.trim().replaceAll(' ', '');
  if (t.isEmpty) return null;
  if (t.contains(',') && t.contains('.')) {
    // Türkçe biçim: 1.250,50
    t = t.replaceAll('.', '').replaceAll(',', '.');
  } else {
    t = t.replaceAll(',', '.');
  }
  return double.tryParse(t);
}

// ---------------- Usta hesapları (saf formüller; test edilir) ----------------

class TradeCalc {
  /// KDV: tutar KDV hariç ise (kdv, toplam); KDV dahil ise (net, kdv).
  static (double, double) vatOnTop(double net, double rate) => (net * rate / 100, net * (1 + rate / 100));
  static (double, double) vatInside(double gross, double rate) {
    final net = gross / (1 + rate / 100);
    return (net, gross - net);
  }

  /// Alış + kâr % + iskonto % → (satış, iskontolu satış, net kâr, kâr marjı %)
  static (double, double, double, double) profit(double cost, double markupPct, double discountPct) {
    final sale = cost * (1 + markupPct / 100);
    final disc = sale * (1 - discountPct / 100);
    final net = disc - cost;
    return (sale, disc, net, disc == 0 ? 0 : net / disc * 100);
  }

  /// Oda: (zemin m², duvar m², çevre m)
  static (double, double, double) room(double w, double l, double h) => (w * l, 2 * (w + l) * h, 2 * (w + l));

  /// Fayans/seramik: (fireli m², kutu adedi)
  static (double, int) tiles(double area, double wastePct, double boxM2) {
    final need = area * (1 + wastePct / 100);
    return (need, boxM2 <= 0 ? 0 : (need / boxM2 - 1e-9).ceil());
  }

  /// Boya: litre
  static double paintLitres(double area, int coats, double m2PerLitre) => m2PerLitre <= 0 ? 0 : area * coats / m2PerLitre;

  /// Güç → akım (A). Tek faz: P/(V·cosφ); üç faz: P/(√3·V·cosφ)
  static double current(double watts, double volts, double cosPhi, int phases) {
    if (volts <= 0 || cosPhi <= 0) return 0;
    return phases == 3 ? watts / (math.sqrt(3) * volts * cosPhi) : watts / (volts * cosPhi);
  }

  /// Bakır kabloda tek faz gerilim düşümü: (ΔV volt, yüzde). L tek yön uzunluk (m), S kesit (mm²).
  static (double, double) voltageDrop(double amps, double lengthM, double sectionMm2, double volts) {
    if (sectionMm2 <= 0 || volts <= 0) return (0, 0);
    const rho = 0.0178; // bakır Ω·mm²/m
    final dv = 2 * lengthM * amps * rho / sectionMm2;
    return (dv, dv / volts * 100);
  }

  /// Boru içindeki su: litre (iç çap mm, uzunluk m)
  static double pipeLitres(double innerMm, double lengthM) => math.pi * math.pow(innerMm / 2000, 2) * lengthM * 1000;

  /// Beton/şap hacmi m³ (en m, boy m, kalınlık cm)
  static double volumeM3(double w, double l, double thicknessCm) => w * l * thicknessCm / 100;
}
