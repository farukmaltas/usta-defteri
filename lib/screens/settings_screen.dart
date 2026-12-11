import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../store.dart';
import '../widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _business;
  late final TextEditingController _owner;
  late final TextEditingController _phone;
  late final TextEditingController _iban;
  late final TextEditingController _currency;
  late final TextEditingController _validity;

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
  }

  @override
  void dispose() {
    for (final c in [_business, _owner, _phone, _iban, _currency, _validity]) {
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
      ..quoteValidityDays = int.tryParse(_validity.text.trim()) ?? s.quoteValidityDays;
    store.saveSettings();
    FocusScope.of(context).unfocus();
    showSnack(context, context.l.t('saved'));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('navSettings')),
        actions: [TextButton(onPressed: _save, child: Text(l.t('save')))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionTitle(l.t('settingsBusiness')),
          Text(l.t('settingsBusinessHint'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(controller: _business, decoration: InputDecoration(labelText: l.t('businessName'))),
          const SizedBox(height: 12),
          TextField(controller: _owner, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: l.t('ownerName'))),
          const SizedBox(height: 12),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: l.t('phone'))),
          const SizedBox(height: 12),
          TextField(controller: _iban, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(labelText: l.t('iban'))),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: TextField(controller: _currency, decoration: InputDecoration(labelText: l.t('currency')))),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _validity,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l.t('quoteValidity')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _save, child: Text(l.t('save'))),
          const Divider(height: 32),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.language),
            title: Text(l.t('language')),
            trailing: DropdownButton<String>(
              value: s.languageCode,
              items: L10n.supported
                  .map((c) => DropdownMenuItem(value: c, child: Text(L10n.languageNames[c] ?? c)))
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                s.languageCode = v;
                store.saveSettings();
              },
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.dark_mode_outlined),
            title: Text(l.t('theme')),
            trailing: DropdownButton<String>(
              value: s.themeMode,
              items: [
                DropdownMenuItem(value: 'system', child: Text(l.t('themeSystem'))),
                DropdownMenuItem(value: 'light', child: Text(l.t('themeLight'))),
                DropdownMenuItem(value: 'dark', child: Text(l.t('themeDark'))),
              ],
              onChanged: (v) {
                if (v == null) return;
                s.themeMode = v;
                store.saveSettings();
              },
            ),
          ),
          const Divider(height: 32),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.workspace_premium),
            title: Text(l.t('proTitle')),
            subtitle: Text(s.isPro ? l.t('proActive') : l.t('proFree')),
            onTap: () => showProDialog(context),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.t('proTestMode')),
            value: s.isPro,
            onChanged: (v) {
              s.isPro = v;
              store.saveSettings();
            },
          ),
          const SizedBox(height: 16),
          Text(l.t('about'), style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
