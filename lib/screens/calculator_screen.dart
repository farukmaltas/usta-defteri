import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../calc.dart';
import '../store.dart';
import '../trades.dart';
import '../widgets.dart';

/// Çok fonksiyonlu hesap makinesi: standart hesap makinesi + usta hesapları.
class CalculatorScreen extends StatelessWidget {
  const CalculatorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tr = context.watch<AppStore>().settings.languageCode != 'en';
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr ? 'Hesap makinesi' : 'Calculator'),
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: AppColors.amber,
            tabs: [
              Tab(icon: const Icon(Icons.calculate_outlined), text: tr ? 'Hesap makinesi' : 'Calculator'),
              Tab(icon: const Icon(Icons.handyman_outlined), text: tr ? 'Usta hesapları' : 'Trade tools'),
            ],
          ),
        ),
        body: TabBarView(children: [_BasicCalc(tr: tr), _TradeTools(tr: tr)]),
      ),
    );
  }
}

String fmtNum(double v, bool tr, {int digits = 8}) {
  final f = NumberFormat.decimalPattern(tr ? 'tr_TR' : 'en_US')..maximumFractionDigits = digits;
  return f.format(v);
}

// ===================================================================
// Standart hesap makinesi
// ===================================================================
class _BasicCalc extends StatefulWidget {
  final bool tr;
  const _BasicCalc({required this.tr});
  @override
  State<_BasicCalc> createState() => _BasicCalcState();
}

class _BasicCalcState extends State<_BasicCalc> with AutomaticKeepAliveClientMixin {
  String _expr = '';
  bool _justEvaluated = false;
  final List<(String, String)> _history = [];
  double _memory = 0;

  @override
  bool get wantKeepAlive => true;

  String get _dec => widget.tr ? ',' : '.';

  void _press(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      switch (k) {
        case 'C':
          _expr = '';
        case '⌫':
          if (_expr.isNotEmpty) _expr = _expr.substring(0, _expr.length - 1);
        case '=':
          final v = CalcParser.evaluate(_expr);
          if (v != null) {
            final res = fmtNum(v, widget.tr).replaceAll(widget.tr ? '.' : ',', '');
            _history.insert(0, (_expr, res));
            if (_history.length > 30) _history.removeLast();
            _expr = res;
            _justEvaluated = true;
            return;
          }
        case 'x²':
          _expr += '²';
        case 'MC':
          _memory = 0;
        case 'M+':
          _memory += CalcParser.evaluate(_expr) ?? 0;
        case 'M−':
          _memory -= CalcParser.evaluate(_expr) ?? 0;
        case 'MR':
          final m = fmtNum(_memory, widget.tr).replaceAll(widget.tr ? '.' : ',', '');
          _expr = _justEvaluated ? m : '$_expr${_memory < 0 ? '($m)' : m}';
        case ',':
          _expr += _dec;
        default:
          // Sonuçtan sonra rakam yazılırsa yeni hesap başlar, işlem yazılırsa sonuçla devam eder
          if (_justEvaluated && RegExp(r'^[0-9√(]$').hasMatch(k)) _expr = '';
          _expr += k;
      }
      _justEvaluated = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final preview = CalcParser.evaluate(_expr);
    final keys = [
      ['MC', 'MR', 'M−', 'M+', '^'],
      ['C', '(', ')', '%', '÷'],
      ['√', '7', '8', '9', '×'],
      ['x²', '4', '5', '6', '−'],
      ['⌫', '1', '2', '3', '+'],
      ['00', '0', ',', '='],
    ];
    return Column(children: [
      // Geçmiş
      Expanded(
        child: _history.isEmpty
            ? Center(
                child: Text(widget.tr ? 'Geçmiş hesaplar burada görünür' : 'Your calculations appear here',
                    style: theme.textTheme.bodySmall))
            : ListView.builder(
                reverse: true,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: _history.length,
                itemBuilder: (_, i) => InkWell(
                  onTap: () => setState(() {
                    _expr = _history[i].$2;
                    _justEvaluated = true;
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('${_history[i].$1} = ${_history[i].$2}',
                        textAlign: TextAlign.right, style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
                  ),
                ),
              ),
      ),
      // Ekran
      GestureDetector(
        onLongPress: () {
          final t = preview == null ? _expr : fmtNum(preview, widget.tr);
          Clipboard.setData(ClipboardData(text: t));
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(widget.tr ? 'Kopyalandı: $t' : 'Copied: $t')));
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (_memory != 0)
              Text('M = ${fmtNum(_memory, widget.tr)}', style: theme.textTheme.labelSmall?.copyWith(color: AppColors.amber)),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Text(_expr.isEmpty ? '0' : _expr,
                  style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 4),
            Text(
              preview == null || _justEvaluated ? ' ' : '= ${fmtNum(preview, widget.tr)}',
              style: theme.textTheme.titleLarge?.copyWith(color: theme.hintColor),
            ),
          ]),
        ),
      ),
      // Tuşlar
      Container(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        padding: EdgeInsets.fromLTRB(6, 6, 6, 6 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          children: [
            for (final row in keys)
              Row(children: [
                for (final k in row)
                  Expanded(
                    flex: k == '=' ? 2 : 1,
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: _Key(label: k, onTap: () => _press(k)),
                    ),
                  ),
              ]),
          ],
        ),
      ),
    ]);
  }
}

class _Key extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Key({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final isOp = '÷×−+^%()√x²'.contains(label) && label.isNotEmpty && !'0123456789'.contains(label);
    final isMem = label.startsWith('M');
    Color bg;
    Color fg;
    if (label == '=') {
      bg = AppColors.amber;
      fg = Colors.black;
    } else if (label == 'C' || label == '⌫') {
      bg = AppColors.red.withValues(alpha: 0.15);
      fg = AppColors.red;
    } else if (isMem) {
      bg = Colors.transparent;
      fg = dark ? Colors.white70 : AppColors.navy;
    } else if (isOp) {
      bg = (dark ? const Color(0xFF3D73C2) : AppColors.navy).withValues(alpha: 0.15);
      fg = dark ? const Color(0xFF8DB4F0) : AppColors.navy;
    } else {
      bg = dark ? Colors.white.withValues(alpha: 0.08) : Colors.white;
      fg = dark ? Colors.white : Colors.black87;
    }
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          height: isMem ? 40 : 58,
          child: Center(
            child: label == '⌫'
                ? Icon(Icons.backspace_outlined, color: fg)
                : Text(label,
                    style: TextStyle(fontSize: isMem ? 15 : 24, fontWeight: FontWeight.w600, color: fg, fontFamily: 'Roboto')),
          ),
        ),
      ),
    );
  }
}

// ===================================================================
// Usta hesapları
// ===================================================================
class _Field {
  final String key;
  final String label;
  final String init;
  const _Field(this.key, this.label, [this.init = '']);
}

final _toolIds = <IconData, String>{
  Icons.receipt_long_outlined: 'vat',
  Icons.trending_up: 'markup',
  Icons.square_foot: 'room',
  Icons.grid_view: 'tiles',
  Icons.format_paint_outlined: 'paint',
  Icons.layers_outlined: 'concrete',
  Icons.bolt: 'power',
  Icons.cable: 'vdrop',
  Icons.water_drop_outlined: 'pipe',
  Icons.swap_horiz: 'units',
};

class _Tool {
  final IconData icon;
  final Color color;
  final String title;
  final String hint;
  final List<_Field> fields;
  /// Sonuç satırları (etiket, değer); eksik girişte boş liste
  final List<(String, String)> Function(Map<String, double>) compute;
  final String? note;
  const _Tool(this.icon, this.color, this.title, this.hint, this.fields, this.compute, {this.note});
}

class _TradeTools extends StatelessWidget {
  final bool tr;
  const _TradeTools({required this.tr});

  @override
  Widget build(BuildContext context) {
    String n(double v, [int d = 2]) => fmtNum(v, tr, digits: d);
    final cur = context.read<AppStore>().settings.currencySymbol;
    String m(double v) => '${n(v)} $cur';
    bool has(Map<String, double> v, List<String> ks) => ks.every(v.containsKey);

    final tools = <_Tool>[
      _Tool(Icons.receipt_long_outlined, AppColors.blue, tr ? 'KDV hesapla' : 'VAT', tr ? 'KDV ekle veya ayır' : 'Add or extract VAT', [
        _Field('a', tr ? 'Tutar' : 'Amount'),
        _Field('r', tr ? 'KDV oranı (%)' : 'VAT rate (%)', '20'),
      ], (v) {
        if (!has(v, ['a', 'r'])) return [];
        final (kdv, total) = TradeCalc.vatOnTop(v['a']!, v['r']!);
        final (net, kdv2) = TradeCalc.vatInside(v['a']!, v['r']!);
        return [
          (tr ? 'Tutar KDV HARİÇ ise' : 'If amount EXCLUDES VAT', ''),
          (tr ? '  KDV' : '  VAT', m(kdv)),
          (tr ? '  Toplam (KDV dahil)' : '  Total incl. VAT', m(total)),
          (tr ? 'Tutar KDV DAHİL ise' : 'If amount INCLUDES VAT', ''),
          (tr ? '  KDV hariç tutar' : '  Net amount', m(net)),
          (tr ? '  İçindeki KDV' : '  VAT inside', m(kdv2)),
        ];
      }),
      _Tool(Icons.trending_up, AppColors.green, tr ? 'Kâr ve iskonto' : 'Markup and discount',
          tr ? 'Alış fiyatından satış fiyatı' : 'Sale price from cost', [
        _Field('c', tr ? 'Alış fiyatı' : 'Cost price'),
        _Field('k', tr ? 'Kâr oranı (%)' : 'Markup (%)', '30'),
        _Field('i', tr ? 'Müşteriye iskonto (%)' : 'Discount (%)', '0'),
      ], (v) {
        if (!has(v, ['c', 'k', 'i'])) return [];
        final (sale, disc, net, margin) = TradeCalc.profit(v['c']!, v['k']!, v['i']!);
        return [
          (tr ? 'Satış fiyatı' : 'Sale price', m(sale)),
          (tr ? 'İskontolu fiyat' : 'After discount', m(disc)),
          (tr ? 'Net kâr' : 'Net profit', m(net)),
          (tr ? 'Kâr marjı' : 'Margin', '%${n(margin, 1)}'),
        ];
      }),
      _Tool(Icons.square_foot, AppColors.navy, tr ? 'Oda ölçüsü' : 'Room size', tr ? 'Zemin, duvar ve süpürgelik' : 'Floor, walls, skirting', [
        _Field('w', tr ? 'En (m)' : 'Width (m)'),
        _Field('l', tr ? 'Boy (m)' : 'Length (m)'),
        _Field('h', tr ? 'Yükseklik (m)' : 'Height (m)', '2,7'),
      ], (v) {
        if (!has(v, ['w', 'l', 'h'])) return [];
        final (floor, walls, per) = TradeCalc.room(v['w']!, v['l']!, v['h']!);
        return [
          (tr ? 'Zemin / tavan alanı' : 'Floor / ceiling', '${n(floor)} m²'),
          (tr ? 'Duvar alanı (kapı/pencere dahil)' : 'Wall area (incl. openings)', '${n(walls)} m²'),
          (tr ? 'Çevre (süpürgelik)' : 'Perimeter (skirting)', '${n(per)} m'),
        ];
      }),
      _Tool(Icons.grid_view, AppColors.teal, tr ? 'Fayans / seramik' : 'Tiles', tr ? 'Fireli metrekare ve kutu sayısı' : 'Area with waste, boxes', [
        _Field('a', tr ? 'Alan (m²)' : 'Area (m²)'),
        _Field('f', tr ? 'Fire (%)' : 'Waste (%)', '10'),
        _Field('b', tr ? 'Bir kutu kaç m²' : 'm² per box', '1,44'),
      ], (v) {
        if (!has(v, ['a', 'f', 'b'])) return [];
        final (need, boxes) = TradeCalc.tiles(v['a']!, v['f']!, v['b']!);
        return [
          (tr ? 'Gereken alan' : 'Needed area', '${n(need)} m²'),
          (tr ? 'Kutu adedi' : 'Boxes', '$boxes'),
        ];
      }),
      _Tool(Icons.format_paint_outlined, AppColors.purple, tr ? 'Boya' : 'Paint', tr ? 'Kaç litre boya gerekir' : 'Litres of paint needed', [
        _Field('a', tr ? 'Boyanacak alan (m²)' : 'Area (m²)'),
        _Field('k', tr ? 'Kat sayısı' : 'Coats', '2'),
        _Field('s', tr ? 'Sarfiyat (m²/litre)' : 'Coverage (m²/litre)', '10'),
      ], (v) {
        if (!has(v, ['a', 'k', 's'])) return [];
        final lt = TradeCalc.paintLitres(v['a']!, v['k']!.round(), v['s']!);
        return [
          (tr ? 'Gereken boya' : 'Paint needed', '${n(lt, 1)} lt'),
          (tr ? '2,5 lt kutu' : '2.5 L cans', '${(lt / 2.5 - 1e-9).ceil()}'),
          (tr ? '15 lt kova' : '15 L buckets', '${(lt / 15 - 1e-9).ceil()}'),
        ];
      }, note: tr ? 'Sarfiyat boyanın kutusunda yazar; değiştirebilirsiniz.' : 'Coverage is printed on the can.'),
      _Tool(Icons.layers_outlined, Colors.brown, tr ? 'Beton / şap hacmi' : 'Concrete / screed', tr ? 'Metreküp hesabı' : 'Volume in m³', [
        _Field('w', tr ? 'En (m)' : 'Width (m)'),
        _Field('l', tr ? 'Boy (m)' : 'Length (m)'),
        _Field('t', tr ? 'Kalınlık (cm)' : 'Thickness (cm)', '5'),
      ], (v) {
        if (!has(v, ['w', 'l', 't'])) return [];
        final m3 = TradeCalc.volumeM3(v['w']!, v['l']!, v['t']!);
        return [(tr ? 'Hacim' : 'Volume', '${n(m3, 3)} m³')];
      }),
      _Tool(Icons.bolt, AppColors.amber, tr ? 'Güç → akım' : 'Power → current', tr ? 'Watt kaç amper çeker' : 'Amps drawn by a load', [
        _Field('p', tr ? 'Güç (W)' : 'Power (W)'),
        _Field('v', tr ? 'Gerilim (V)' : 'Voltage (V)', '230'),
        _Field('c', 'cos φ', '1'),
        _Field('f', tr ? 'Faz (1 veya 3)' : 'Phases (1 or 3)', '1'),
      ], (v) {
        if (!has(v, ['p', 'v', 'c', 'f'])) return [];
        final ph = v['f']!.round() == 3 ? 3 : 1;
        final a = TradeCalc.current(v['p']!, v['v']!, v['c']!, ph);
        return [(tr ? 'Akım' : 'Current', '${n(a)} A')];
      }, note: tr ? 'Üç fazda gerilimi 400 V girin.' : 'Use 400 V for three-phase.'),
      _Tool(Icons.cable, AppColors.red, tr ? 'Kablo gerilim düşümü' : 'Cable voltage drop',
          tr ? 'Bakır kablo, tek faz' : 'Copper cable, single phase', [
        _Field('i', tr ? 'Akım (A)' : 'Current (A)'),
        _Field('l', tr ? 'Kablo uzunluğu, tek yön (m)' : 'Cable length, one way (m)'),
        _Field('s', tr ? 'Kesit (mm²)' : 'Section (mm²)', '2,5'),
        _Field('v', tr ? 'Gerilim (V)' : 'Voltage (V)', '230'),
      ], (v) {
        if (!has(v, ['i', 'l', 's', 'v'])) return [];
        final (dv, pct) = TradeCalc.voltageDrop(v['i']!, v['l']!, v['s']!, v['v']!);
        return [
          (tr ? 'Gerilim düşümü' : 'Voltage drop', '${n(dv)} V'),
          (tr ? 'Yüzde' : 'Percent', '%${n(pct)}'),
        ];
      },
          note: tr
              ? 'Yaklaşık hesaptır (cos φ = 1). Kablo kesitini yönetmelik ve sigorta değerine göre seçin.'
              : 'Approximate (cos φ = 1). Size cables per regulations and breaker rating.'),
      _Tool(Icons.water_drop_outlined, Colors.lightBlue, tr ? 'Borudaki su' : 'Water in pipe',
          tr ? 'Tesisat kaç litre su alır' : 'Litres in a pipe run', [
        _Field('d', tr ? 'Boru iç çapı (mm)' : 'Inner diameter (mm)', '16'),
        _Field('l', tr ? 'Uzunluk (m)' : 'Length (m)'),
      ], (v) {
        if (!has(v, ['d', 'l'])) return [];
        return [(tr ? 'Su miktarı' : 'Water', '${n(TradeCalc.pipeLitres(v['d']!, v['l']!), 2)} lt')];
      }),
      _Tool(Icons.swap_horiz, Colors.blueGrey, tr ? 'Birim çevirici' : 'Unit converter',
          tr ? 'İnç, bar, BTU, ft²…' : 'Inch, bar, BTU, ft²…', [
        _Field('x', tr ? 'Değer' : 'Value'),
      ], (v) {
        if (!has(v, ['x'])) return [];
        final x = v['x']!;
        return [
          (tr ? 'inç → mm' : 'in → mm', n(x * 25.4)),
          (tr ? 'mm → inç' : 'mm → in', n(x / 25.4, 3)),
          ('bar → psi', n(x * 14.5038)),
          ('psi → bar', n(x / 14.5038, 3)),
          ('kW → BTU/h', n(x * 3412.14, 0)),
          ('BTU/h → kW', n(x / 3412.14, 3)),
          ('m² → ft²', n(x * 10.7639)),
          ('ft² → m²', n(x / 10.7639, 3)),
          ('°C → °F', n(x * 9 / 5 + 32, 1)),
          ('kg → lb', n(x * 2.20462)),
        ];
      }),
    ];
    // Seçilen mesleğe göre ilgili hesaplar öne alınır (KDV ve kâr her zaman en üstte kalır)
    String idOf(_Tool t) => _toolIds[t.icon] ?? '';
    final pref = tradeById(context.read<AppStore>().settings.trade)?.tools ?? const <String>[];
    int rank(_Tool t) {
      final id = idOf(t);
      if (id == 'vat' || id == 'markup') return -1;
      final i = pref.indexOf(id);
      return i < 0 ? 100 : i;
    }
    final ordered = [...tools.asMap().entries]
      ..sort((a, b) {
        final c = rank(a.value).compareTo(rank(b.value));
        return c != 0 ? c : a.key.compareTo(b.key);
      });

    return ListView(
      padding: EdgeInsets.fromLTRB(12, 12, 12, 24 + MediaQuery.paddingOf(context).bottom),
      children: [for (final e in ordered) _ToolCard(key: ValueKey(e.key), tool: e.value, tr: tr)],
    );
  }
}

class _ToolCard extends StatefulWidget {
  final _Tool tool;
  final bool tr;
  const _ToolCard({super.key, required this.tool, required this.tr});
  @override
  State<_ToolCard> createState() => _ToolCardState();
}

class _ToolCardState extends State<_ToolCard> with AutomaticKeepAliveClientMixin {
  late final Map<String, TextEditingController> _c = {
    for (final f in widget.tool.fields) f.key: TextEditingController(text: f.init),
  };

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = widget.tool;
    final theme = Theme.of(context);
    final values = <String, double>{};
    _c.forEach((k, c) {
      final v = parseNum(c.text);
      if (v != null) values[k] = v;
    });
    final rows = t.compute(values);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: IconBadge(t.icon, t.color),
        title: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(t.hint),
        childrenPadding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        expandedAlignment: Alignment.centerLeft,
        children: [
          LayoutBuilder(builder: (context, box) => Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final f in t.fields)
                SizedBox(
                  // İki sütun; tek alanlı araçta tam genişlik
                  width: t.fields.length == 1 ? box.maxWidth : (box.maxWidth - 10) / 2,
                  child: TextField(
                    controller: _c[f.key],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
                    decoration: InputDecoration(labelText: f.label, isDense: true, border: const OutlineInputBorder()),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
            ],
          )),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(widget.tr ? 'Değerleri girin, sonuç burada görünür.' : 'Enter values to see the result.',
                  style: theme.textTheme.bodySmall),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(children: [
                for (final (label, value) in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(
                        child: Text(label,
                            style: value.isEmpty ? const TextStyle(fontWeight: FontWeight.w700) : theme.textTheme.bodyMedium),
                      ),
                      if (value.isNotEmpty)
                        GestureDetector(
                          onLongPress: () {
                            Clipboard.setData(ClipboardData(text: value));
                            ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(widget.tr ? 'Kopyalandı: $value' : 'Copied: $value')));
                          },
                          child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        ),
                    ]),
                  ),
              ]),
            ),
          if (t.note != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(t.note!, style: theme.textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}
