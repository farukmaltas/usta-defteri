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
import 'business_screen.dart';
import 'catalog_screen.dart';
import 'workers_screen.dart';
import 'lock_screen.dart';
import '../cloud_sync.dart';
import '../drive_backup.dart';
import '../utils.dart' show formatTime, formatDate;

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;

    return Scaffold(
      appBar: AppBar(title: Text(l.t('navSettings'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
        children: [
          // ---- Bulut hesabı ----
          const CloudAccountCard(),
          const SizedBox(height: 10),
          // ---- İşletme bilgileri (ayrı sayfa) ----
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              leading: const IconBadge(Icons.storefront_outlined, AppColors.navy),
              title: Text(l.t('settingsBusiness'), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                s.businessName.isEmpty ? l.t('settingsBusinessHint') : [s.businessName, s.phone].where((e) => e.isNotEmpty).join(' • '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BusinessInfoScreen())),
            ),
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
          // ---- Uygulama kilidi ----
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const IconBadge(Icons.lock_outline, AppColors.navy),
            title: Text(l.t('appLock')),
            subtitle: Text(l.t('appLockHint')),
            value: s.lockEnabled && s.pinHash.isNotEmpty,
            onChanged: (v) async {
              if (v) {
                await setupPin(context);
              } else {
                s.lockEnabled = false;
                store.saveSettings();
              }
            },
          ),
          if (s.lockEnabled && s.pinHash.isNotEmpty) ...[
            SwitchListTile(
              contentPadding: const EdgeInsets.only(left: 56),
              title: Text(l.t('lockBiometric')),
              value: s.lockBiometric,
              onChanged: (v) {
                s.lockBiometric = v;
                store.saveSettings();
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.only(left: 56),
              title: Text(l.t('lockAfter')),
              trailing: DropdownButton<int>(
                value: s.lockTimeoutMin,
                underline: const SizedBox(),
                items: [0, 1, 5, 15, 30]
                    .map((m) => DropdownMenuItem(value: m, child: Text(m == 0 ? l.t('lockNow') : l.t('lockMin', {'n': '$m'}))))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  s.lockTimeoutMin = v;
                  store.saveSettings();
                },
              ),
            ),
            ListTile(
              contentPadding: const EdgeInsets.only(left: 56),
              title: Text(l.t('changePin')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => setupPin(context),
            ),
          ],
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
          // ---- Çalışanlar ----
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconBadge(Icons.engineering_outlined, AppColors.orange),
            title: Text(l.t('workers')),
            subtitle: Text(l.t('workersHint')),
            trailing: Text('${store.workers.length}'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkersScreen())),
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
          const DriveBackupCard(),
          const SizedBox(height: 12),
          Text(l.t('backupHint'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.blue),
                onPressed: () async {
                  try {
                    final bytes = await store.createBackupZip();
                    final path = await FilePicker.platform.saveFile(
                      dialogTitle: l.t('backupDownload'),
                      fileName: store.backupZipName,
                      bytes: bytes,
                    );
                    if (path != null && context.mounted) showSnack(context, l.t('backupSaved'));
                  } catch (e) {
                    if (context.mounted) showSnack(context, '${l.t('backupFailed')} ($e)');
                  }
                },
                icon: const Icon(Icons.download),
                label: Text(l.t('backupDownload')),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                onPressed: () async {
                  try {
                    final f = await store.createBackupZipFile();
                    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: f.uri.pathSegments.last));
                  } catch (e) {
                    if (context.mounted) showSnack(context, '${l.t('backupFailed')} ($e)');
                  }
                },
                icon: const Icon(Icons.share),
                label: Text(l.t('backupShare')),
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
          const Divider(height: 32),
          // ---- Tehlikeli bölge ----
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconBadge(Icons.delete_forever_outlined, AppColors.red),
            title: Text(l.t('resetAll'), style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w600)),
            subtitle: Text(l.t('resetAllHint')),
            onTap: () => _resetAll(context),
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


/// Google ile giriş, eşitleme durumu ve çıkış.
class CloudAccountCard extends StatelessWidget {
  const CloudAccountCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final lang = context.read<AppStore>().settings.languageCode;
    return ListenableBuilder(
      listenable: CloudSync.instance,
      builder: (context, _) {
        final sync = CloudSync.instance;
        final u = sync.user;
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  IconBadge(u == null ? Icons.cloud_off_outlined : Icons.cloud_done_outlined,
                      u == null ? AppColors.blue : AppColors.green),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.t('cloudTitle'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          u == null
                              ? l.t('cloudHint')
                              : [
                                  u.email ?? u.displayName ?? '',
                                  if (sync.syncing) l.t('cloudSyncing')
                                  else if (sync.lastSync != null)
                                    l.t('cloudLast', {
                                      'time': '${formatDate(sync.lastSync!, lang)} ${formatTime(sync.lastSync!)}'
                                    }),
                                ].join(' • '),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ]),
                if (sync.error != null && u != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('${l.t('cloudError')}: ${sync.error}',
                        maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.red, fontSize: 12)),
                  ),
                const SizedBox(height: 10),
                if (u == null)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    onPressed: () async {
                      try {
                        await sync.signIn();
                      } catch (e) {
                        if (context.mounted) showSnack(context, '${l.t('cloudSignInFailed')} ($e)');
                      }
                    },
                    icon: const Icon(Icons.login),
                    label: Text(l.t('cloudSignIn')),
                  )
                else
                  Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                        onPressed: sync.syncing ? null : sync.syncNow,
                        icon: const Icon(Icons.sync),
                        label: Text(l.t('cloudSyncNow')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          if (await confirmDialog(context, l.t('cloudSignOutConfirm'))) await sync.signOut();
                        },
                        icon: const Icon(Icons.logout),
                        label: Text(l.t('cloudSignOut')),
                      ),
                    ),
                  ]),
                const SizedBox(height: 6),
                Text(l.t('cloudPhotosNote'), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        );
      },
    );
  }
}


/// Tüm verileri silme: önce uyarı, sonra "SİL" yazdırarak onay.
Future<void> _resetAll(BuildContext context) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final word = l.t('resetWord');
  final ctrl = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 40),
        title: Text(l.t('resetAll')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.t('resetAllWarn', {'word': word})),
            const SizedBox(height: 12),
            TextField(controller: ctrl, autofocus: true, onChanged: (_) => setD(() {})),
          ],
        ),
        actions: [
          TextButton.icon(onPressed: () => Navigator.pop(ctx, false), icon: const Icon(Icons.close), label: Text(l.t('cancel'))),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: ctrl.text.trim().toUpperCase() == word.toUpperCase() ? () => Navigator.pop(ctx, true) : null,
            icon: const Icon(Icons.delete_forever),
            label: Text(l.t('delete')),
          ),
        ],
      ),
    ),
  );
  if (ok == true) {
    await store.resetAllData();
    if (context.mounted) showSnack(context, l.t('resetDone'));
  }
}


/// Kullanıcının kendi Google Drive'ına otomatik yedek.
class DriveBackupCard extends StatelessWidget {
  const DriveBackupCard({super.key});

  String _size(int b) => b > 1024 * 1024 ? '${(b / 1024 / 1024).toStringAsFixed(1)} MB' : '${(b / 1024).round()} KB';

  Future<void> _restore(BuildContext context) async {
    final store = context.read<AppStore>();
    final l = context.l;
    final s = store.settings;
    try {
      final files = await DriveBackup.instance.list();
      if (!context.mounted) return;
      if (files.isEmpty) {
        showSnack(context, l.t('driveNoBackups'));
        return;
      }
      final f = await showModalBottomSheet<DriveFile>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(title: Text(l.t('driveChoose'), style: const TextStyle(fontWeight: FontWeight.w600))),
              ...files.map((f) => ListTile(
                    leading: const Icon(Icons.cloud_download_outlined),
                    title: Text(f.created == null ? f.name : '${formatDate(f.created!, s.languageCode)} ${formatTime(f.created!)}'),
                    subtitle: Text(_size(f.size)),
                    onTap: () => Navigator.pop(ctx, f),
                  )),
            ],
          ),
        ),
      );
      if (f == null || !context.mounted) return;
      if (!await confirmDialog(context, l.t('backupRestoreConfirm'))) return;
      await DriveBackup.instance.restore(store, f);
      if (context.mounted) showSnack(context, l.t('backupRestored'));
    } catch (e) {
      if (context.mounted) showSnack(context, '${l.t('backupFailed')} ($e)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    return ListenableBuilder(
      listenable: DriveBackup.instance,
      builder: (context, _) {
        final d = DriveBackup.instance;
        final last = DateTime.tryParse(s.driveLastBackup);
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const IconBadge(Icons.add_to_drive, AppColors.green),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.t('driveTitle'), style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        d.busy
                            ? l.t('driveWorking')
                            : !s.driveEnabled
                                ? l.t('driveHint')
                                : last == null
                                    ? l.t('driveOn')
                                    : l.t('driveLast', {
                                        'time': '${formatDate(last, s.languageCode)} ${formatTime(last)}',
                                        'size': _size(s.driveLastSize),
                                      }),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ]),
                  ),
                  if (d.busy) const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                ]),
                const SizedBox(height: 10),
                if (!s.driveEnabled)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.green, minimumSize: const Size.fromHeight(46)),
                    onPressed: d.busy
                        ? null
                        : () async {
                            try {
                              await d.connect(store);
                              if (context.mounted) showSnack(context, l.t('driveDone'));
                            } catch (e) {
                              if (context.mounted) showSnack(context, '${l.t('backupFailed')} ($e)');
                            }
                          },
                    icon: const Icon(Icons.add_to_drive),
                    label: Text(l.t('driveConnect')),
                  )
                else ...[
                  Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                        onPressed: d.busy
                            ? null
                            : () async {
                                try {
                                  await d.backupNow(store);
                                  if (context.mounted) showSnack(context, l.t('driveDone'));
                                } catch (e) {
                                  if (context.mounted) showSnack(context, '${l.t('backupFailed')} ($e)');
                                }
                              },
                        icon: const Icon(Icons.cloud_upload_outlined),
                        label: Text(l.t('driveBackupNow')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: d.busy ? null : () => _restore(context),
                        icon: const Icon(Icons.cloud_download_outlined),
                        label: Text(l.t('driveRestore')),
                      ),
                    ),
                  ]),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.t('driveDaily')),
                    value: s.driveEnabled,
                    onChanged: (v) => v ? null : d.disable(store),
                  ),
                ],
                if (!s.driveEnabled)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextButton.icon(
                      onPressed: d.busy ? null : () => _restore(context),
                      icon: const Icon(Icons.cloud_download_outlined),
                      label: Text(l.t('driveRestore')),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
