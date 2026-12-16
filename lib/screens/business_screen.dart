import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../store.dart';
import '../trades.dart';
import '../widgets.dart';

/// Firma adı, usta adı, telefon, IBAN, para birimi ve teklif süresi.
class BusinessInfoScreen extends StatefulWidget {
  const BusinessInfoScreen({super.key});

  @override
  State<BusinessInfoScreen> createState() => _BusinessInfoScreenState();
}

class _BusinessInfoScreenState extends State<BusinessInfoScreen> {
  late final TextEditingController _business;
  late final TextEditingController _owner;
  late final TextEditingController _phone;
  late final TextEditingController _iban;
  late final TextEditingController _currency;
  late final TextEditingController _validity;
  late final TextEditingController _review;
  double _vatRate = 0;
  bool _vatIncluded = true;
  String _trade = '';

  @override
  void initState() {
    super.initState();
    final s = context.read<AppStore>().settings;
    _business = TextEditingController(text: s.businessName);
    _owner = TextEditingController(text: s.ownerName);
    _phone = TextEditingController(text: s.phone);
    _iban = TextEditingController(text: s.iban);
    _currency = TextEditingController(text: s.currencySymbol);
    _validity = TextEditingController(text: '${s.quoteValidityDays}');
    _review = TextEditingController(text: s.reviewLink);
    _vatRate = s.defaultVatRate;
    _vatIncluded = s.defaultVatIncluded;
    _trade = s.trade;
  }

  @override
  void dispose() {
    for (final c in [_business, _owner, _phone, _iban, _currency, _validity, _review]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final store = context.read<AppStore>();
    final s = store.settings;
    s
      ..businessName = _business.text.trim()
      ..ownerName = _owner.text.trim()
      ..phone = _phone.text.trim()
      ..iban = _iban.text.trim()
      ..currencySymbol = _currency.text.trim().isEmpty ? '₺' : _currency.text.trim()
      ..quoteValidityDays = int.tryParse(_validity.text.trim()) ?? s.quoteValidityDays
      ..defaultVatRate = _vatRate
      ..defaultVatIncluded = _vatIncluded
      ..reviewLink = _review.text.trim()
      ..trade = _trade;
    store.saveSettings();
    showSnack(context, context.l.t('saved'));
    Navigator.pop(context);
  }

  Widget _field(TextEditingController c, String label, IconData icon,
          {TextInputType? keyboard, TextCapitalization caps = TextCapitalization.none}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          textCapitalization: caps,
          decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('settingsBusiness')),
        actions: [
          TextButton.icon(
            style: appBarButtonStyle(),
            onPressed: _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(l.t('save')),
          ),
          const SizedBox(width: 4),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: Text(l.t('save')),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l.t('settingsBusinessHint'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          _field(_business, l.t('businessName'), Icons.storefront_outlined, caps: TextCapitalization.words),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: tradeById(_trade) == null ? '' : _trade,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.t('trade'), prefixIcon: const Icon(Icons.handyman_outlined)),
              items: [
                DropdownMenuItem(value: '', child: Text(l.t('tradeNone'))),
                for (final t in trades) DropdownMenuItem(value: t.id, child: Text(t.label(context.read<AppStore>().settings.languageCode))),
              ],
              onChanged: (v) => setState(() => _trade = v ?? ''),
            ),
          ),
          _field(_owner, l.t('ownerName'), Icons.person_outline, caps: TextCapitalization.words),
          _field(_phone, l.t('phone'), Icons.phone_outlined, keyboard: TextInputType.phone),
          _field(_iban, l.t('iban'), Icons.account_balance_outlined, caps: TextCapitalization.characters),
          _field(_currency, l.t('currency'), Icons.currency_lira),
          _field(_validity, l.t('quoteValidity'), Icons.timer_outlined, keyboard: TextInputType.number),
          DropdownButtonFormField<double>(
            initialValue: vatRates.contains(_vatRate) ? _vatRate : 0,
            decoration: InputDecoration(labelText: l.t('defaultVat'), prefixIcon: const Icon(Icons.percent)),
            items: vatRates
                .map((r) => DropdownMenuItem(value: r, child: Text(r == 0 ? l.t('vatNone') : '%${r.round()}')))
                .toList(),
            onChanged: (v) => setState(() => _vatRate = v ?? 0),
          ),
          const SizedBox(height: 12),
          _field(_review, l.t('reviewLink'), Icons.star_outline, keyboard: TextInputType.url),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(l.t('reviewLinkHint'), style: Theme.of(context).textTheme.bodySmall),
          ),
          if (_vatRate > 0)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.t('vatIncluded')),
              value: _vatIncluded,
              onChanged: (v) => setState(() => _vatIncluded = v),
            ),
        ],
      ),
    );
  }
}
