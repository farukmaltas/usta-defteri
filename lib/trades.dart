import 'package:flutter/material.dart';

/// Meslek profili: ilk kurulumda seçilir; usta hesaplarının sırası ve asistanın bağlamı buna göre ayarlanır.
class Trade {
  final String id;
  final IconData icon;
  final String tr;
  final String en;
  /// Bu meslekte öne çıkacak usta hesapları (calculator_screen araç kimlikleri)
  final List<String> tools;
  const Trade(this.id, this.icon, this.tr, this.en, this.tools);
  String label(String lang) => lang == 'en' ? en : tr;
}

const trades = <Trade>[
  Trade('electric', Icons.electrical_services, 'Elektrikçi', 'Electrician', ['power', 'vdrop', 'room', 'units']),
  Trade('plumbing', Icons.plumbing, 'Tesisatçı', 'Plumber', ['pipe', 'units', 'room']),
  Trade('boiler', Icons.local_fire_department_outlined, 'Kombi / doğalgaz', 'Boiler / gas', ['pipe', 'units', 'power']),
  Trade('hvac', Icons.ac_unit, 'Klima servisi', 'HVAC / air-con', ['units', 'power', 'room']),
  Trade('paint', Icons.format_paint_outlined, 'Boyacı', 'Painter', ['room', 'paint']),
  Trade('tile', Icons.grid_view, 'Fayans / seramik', 'Tiler', ['room', 'tiles']),
  Trade('carpentry', Icons.carpenter, 'Marangoz', 'Carpenter', ['room', 'units']),
  Trade('welding', Icons.hardware, 'Kaynakçı / demirci', 'Welder', ['units', 'power']),
  Trade('auto', Icons.car_repair, 'Oto tamir', 'Auto repair', ['units']),
  Trade('appliance', Icons.kitchen_outlined, 'Beyaz eşya / teknik servis', 'Appliance repair', ['power', 'units']),
  Trade('construction', Icons.foundation, 'İnşaat / tadilat', 'Construction', ['concrete', 'room', 'tiles', 'paint']),
  Trade('other', Icons.handyman_outlined, 'Diğer', 'Other', []),
];

Trade? tradeById(String id) {
  for (final t in trades) {
    if (t.id == id) return t;
  }
  return null;
}
