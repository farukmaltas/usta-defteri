import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../actions.dart';
import '../l10n.dart';
import '../store.dart';
import '../notifications.dart';
import '../widgets.dart';
import 'catalog_screen.dart';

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
        actions: [TextButton.icon(style: appBarButtonStyle(), onPressed: _save, icon: const Icon(Icons.save_outlined), label: Text(l.t('save'))), const SizedBox(width: 4)],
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
          const Divider(height: 32),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconBadge(Icons.language, AppColors.blue),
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
            leading: const IconBadge(Icons.dark_mode_outlined, AppColors.navy),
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
            leading: const IconBadge(Icons.workspace_premium, AppColors.amber),
            title: Text(l.t('proTitle')),
            subtitle: Text(store.inTrial
                ? l.t('trialLeft', {'days': '${store.trialDaysLeft}'})
                : (store.isProActive ? l.t('proActive') : l.t('proFree'))),
            onTap: () => showProDialog(context),
          ),
          const Divider(height: 32),
          // ---- Logo ----
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: s.hasLogo
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.file(store.logoFile, width: 40, height: 40, fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(Icons.image_outlined)),
                  )
                : const IconBadge(Icons.image_outlined, AppColors.purple),
            title: Text(l.t('logo')),
            subtitle: Text(l.t('logoHint')),
            trailing: s.hasLogo
                ? IconButton(tooltip: l.t('logoRemove'), icon: const Icon(Icons.close), onPressed: store.removeLogo)
                : null,
            onTap: () async {
              final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800);
              if (x != null) await store.setLogo(x.path);
            },
          ),
          // ---- Bildirimler ----
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const IconBadge(Icons.notifications_outlined, AppColors.red),
            title: Text(l.t('notifications')),
            subtitle: Text(l.t('notificationsHint')),
            value: s.notificationsEnabled,
            onChanged: (v) async {
              s.notificationsEnabled = v;
              store.saveSettings();
              if (v) await Reminders.requestPermission();
            },
          ),
          // ---- Katalog ----
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconBadge(Icons.inventory_2_outlined, AppColors.teal),
            title: Text(l.t('catalog')),
            trailing: Text('${store.catalog.length}'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CatalogScreen())),
          ),
          const Divider(height: 32),
          // ---- Yedekleme ----
          SectionTitle(l.t('backup')),
          Text(l.t('backupHint'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                onPressed: () async {
                  try {
                    final f = await store.createBackup();
                    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: f.uri.pathSegments.last));
                  } catch (e) {
                    if (context.mounted) showSnack(context, '${l.t('backupFailed')} ($e)');
                  }
                },
                icon: const Icon(Icons.backup_outlined),
                label: Text(l.t('backupCreate')),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
                onPressed: () async {
                  try {
                    final r = await FilePicker.platform.pickFiles(type: FileType.any);
                    final path = r?.files.single.path;
                    if (path == null || !context.mounted) return;
                    if (!await confirmDialog(context, l.t('backupRestoreConfirm'))) return;
                    await store.restoreBackup(path);
                    if (context.mounted) showSnack(context, l.t('backupRestored'));
                  } catch (e) {
                    if (context.mounted) showSnack(context, '${l.t('backupFailed')} ($e)');
                  }
                },
                icon: const Icon(Icons.restore),
                label: Text(l.t('backupRestore')),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(l.t('about'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          const CyberCredit(),
        ],
      ),
    );
  }
}
