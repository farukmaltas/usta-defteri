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
import '../crash_reports.dart';
import '../drive_backup.dart';
import '../manage_actions.dart';
import 'help_screen.dart';
import '../utils.dart' show formatTime, formatDate, openUrl;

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
          // ================= ÜYELİK (en üstte) =================
          _Group(title: l.t('grpPro'), children: [
            ListTile(
              leading: const IconBadge(Icons.workspace_premium, AppColors.amber),
              title: Text(l.t('proTitle')),
              subtitle: Text(AppStore.fullEdition
                  ? l.t('fullEdition')
                  : store.inTrial
                  ? l.t('trialLeft', {'days': '${store.trialDaysLeft}'})
                  : (store.isProActive ? l.t('proActive') : l.t('proFree'))),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showProDialog(context),
            ),
          ]),

          // ================= MENÜLER =================
          _GroupTitle(l.t('grpMenus')),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              _MenuTile(
                icon: Icons.storefront_outlined,
                color: AppColors.navy,
                title: l.t('grpBusiness'),
                subtitle: s.businessName.isEmpty ? l.t('menuBusinessHint') : s.businessName,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BusinessMenuScreen())),
              ),
              const Divider(height: 1, indent: 72),
              ListenableBuilder(
                listenable: CloudSync.instance,
                builder: (context, _) => _MenuTile(
                  icon: Icons.tune,
                  color: AppColors.blue,
                  title: l.t('grpGeneral'),
                  subtitle: l.t('menuGeneralHint'),
                  badge: CloudSync.instance.user == null ? null : Icons.cloud_done_outlined,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GeneralSettingsScreen())),
                ),
              ),
              const Divider(height: 1, indent: 72),
              _MenuTile(
                icon: Icons.support_agent,
                color: AppColors.green,
                title: l.t('grpSupport'),
                subtitle: l.t('menuSupportHint'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportScreen())),
              ),
            ]),
          ),
          const SizedBox(height: 16),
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
                                  else if (sync.pendingWrites > 0) l.t('cloudPending')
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
                      final store = context.read<AppStore>();
                      try {
                        await sync.signIn();
                      } catch (e) {
                        if (context.mounted) showSnack(context, '${l.t('cloudSignInFailed')} ($e)');
                        return;
                      }
                      // Aynı butonla Google Drive günlük yedeği de açılır
                      try {
                        await DriveBackup.instance.connect(store);
                        if (context.mounted) showSnack(context, l.t('cloudAndDriveOn'));
                      } catch (e) {
                        if (context.mounted) showSnack(context, '${l.t('driveFailedSignedIn')} ($e)');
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
                          if (await confirmDialog(context, l.t('cloudSignOutConfirm'))) {
                            if (context.mounted) DriveBackup.instance.disable(context.read<AppStore>());
                            await sync.signOut();
                          }
                        },
                        icon: const Icon(Icons.logout),
                        label: Text(l.t('cloudSignOut')),
                      ),
                    ),
                  ]),
                if (u != null) ...[
                  const Divider(height: 24),
                  const DriveBackupSection(),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: AppColors.red, padding: EdgeInsets.zero),
                      onPressed: () => _deleteCloudAccount(context),
                      icon: const Icon(Icons.person_remove_outlined, size: 18),
                      label: Text(l.t('deleteCloudAccount')),
                    ),
                  ),
                ],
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




/// Kullanıcının kendi Google Drive'ına otomatik yedek.
class DriveBackupSection extends StatelessWidget {
  const DriveBackupSection({super.key});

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
      final merge = await askRestoreMode(context);
      if (merge == null) return;
      await DriveBackup.instance.restore(store, f, merge: merge);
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.add_to_drive, color: AppColors.green),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.t('driveTitle'), style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    d.busy
                        ? l.t('driveWorking')
                        : !s.driveEnabled
                            ? l.t('driveOff')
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
              if (d.busy)
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Switch(
                  value: s.driveEnabled,
                  onChanged: (v) async {
                    if (!v) return d.disable(store);
                    try {
                      await d.connect(store);
                      if (context.mounted) showSnack(context, l.t('driveDone'));
                    } catch (e) {
                      if (context.mounted) showSnack(context, '${l.t('backupFailed')} ($e)');
                    }
                  },
                ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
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
                  label: Text(l.t('driveRestoreShort')),
                ),
              ),
            ]),
          ],
        );
      },
    );
  }
}


/// Google Play gereği: bulut hesabı ve buluttaki tüm veriler kalıcı silinir (telefondakiler kalır).
Future<void> _deleteCloudAccount(BuildContext context) async {
  final l = context.l;
  final messenger = ScaffoldMessenger.of(context);
  if (!await confirmDialog(context, l.t('deleteCloudAccountWarn'))) return;
  if (!context.mounted || !await confirmDialog(context, l.t('deleteCloudAccountSure'))) return;
  messenger.showSnackBar(SnackBar(content: Text(l.t('deleteCloudAccountWorking'))));
  try {
    await CloudSync.instance.deleteCloudAccount();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l.t('deleteCloudAccountDone'))));
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${l.t('deleteCloudAccountFailed')} ($e)')));
  }
}


/// Ayarlar grup başlığı.
class _GroupTitle extends StatelessWidget {
  final String text;
  const _GroupTitle(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Text(
          text.toUpperCase(),
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
        ),
      );
}

/// Başlık + tek kart içinde ayraçlı satırlar.
class _Group extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Group({required this.title, required this.children});
  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(const Divider(height: 1, indent: 72));
      items.add(children[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title.isNotEmpty) _GroupTitle(title) else const SizedBox(height: 8),
        Card(margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, child: Column(children: items)),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  final int n;
  const _Count(this.n);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        if (n > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('$n', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        const Icon(Icons.chevron_right),
      ]);
}


class BusinessMenuScreen extends StatelessWidget {
  const BusinessMenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('grpBusiness'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          // ================= İŞLETMEM =================
          _Group(title: '', children: [
            ListTile(
              leading: const IconBadge(Icons.storefront_outlined, AppColors.navy),
              title: Text(l.t('settingsBusiness'), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                s.businessName.isEmpty
                    ? l.t('settingsBusinessHint')
                    : [s.businessName, s.phone].where((e) => e.isNotEmpty).join(' • '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BusinessInfoScreen())),
            ),
            ListTile(
              leading: s.hasLogo
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(store.logoFile, width: 40, height: 40, fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(Icons.image_outlined)),
                    )
                  : const IconBadge(Icons.image_outlined, AppColors.purple),
              title: Text(l.t('logo')),
              subtitle: Text(s.hasLogo ? l.t('logoChange') : l.t('logoHint')),
              trailing: s.hasLogo
                  ? IconButton(tooltip: l.t('logoRemove'), icon: const Icon(Icons.close), onPressed: store.removeLogo)
                  : const Icon(Icons.chevron_right),
              onTap: () async {
                final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800);
                if (x != null) await store.setLogo(x.path);
              },
            ),
            ListTile(
              leading: const IconBadge(Icons.engineering_outlined, AppColors.orange),
              title: Text(l.t('workers')),
              subtitle: Text(l.t('workersHint')),
              trailing: _Count(store.workers.length),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkersScreen())),
            ),
            ListTile(
              leading: const IconBadge(Icons.inventory_2_outlined, AppColors.teal),
              title: Text(l.t('catalog')),
              subtitle: Text(l.t('catalogShort')),
              trailing: _Count(store.catalog.length),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CatalogScreen())),
            ),
          ]),

        ],
      ),
    );
  }
}


class GeneralSettingsScreen extends StatelessWidget {
  const GeneralSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('grpGeneral'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          // ================= HESAP VE YEDEKLEME =================
          _GroupTitle(l.t('grpAccount')),
          const CloudAccountCard(),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const IconBadge(Icons.phone_android, AppColors.blue),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.t('backupLocalTitle'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(l.t('backupHint'), style: Theme.of(context).textTheme.bodySmall),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: AppColors.blue),
                        onPressed: () async {
                          try {
                            final pw = await askBackupPassword(context);
                            if (pw == null) return;
                            final bytes = await store.createBackupBytes(password: pw);
                            final path = await FilePicker.platform.saveFile(
                              dialogTitle: l.t('backupDownload'),
                              fileName: pw.isEmpty ? store.backupZipName : store.backupEncName,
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
                            final pw = await askBackupPassword(context);
                            if (pw == null) return;
                            final f = await store.createBackupZipFile(password: pw);
                            await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: f.uri.pathSegments.last));
                          } catch (e) {
                            if (context.mounted) showSnack(context, '${l.t('backupFailed')} ($e)');
                          }
                        },
                        icon: const Icon(Icons.share),
                        label: Text(l.t('backupShare')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          try {
                            final r = await FilePicker.platform.pickFiles(type: FileType.any);
                            final path = r?.files.single.path;
                            if (path == null || !context.mounted) return;
                            final merge = await askRestoreMode(context);
                            if (merge == null) return;
                            await restoreWithPassword(context, (pw) => store.restoreBackup(path, merge: merge, password: pw));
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
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),

          // ================= UYGULAMA =================
          _Group(title: l.t('grpApp'), children: [
            ListTile(
              leading: const IconBadge(Icons.language, AppColors.blue),
              title: Text(l.t('language')),
              trailing: DropdownButton<String>(
                value: s.languageCode,
                underline: const SizedBox(),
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
              leading: const IconBadge(Icons.dark_mode_outlined, AppColors.navy),
              title: Text(l.t('theme')),
              trailing: DropdownButton<String>(
                value: s.themeMode,
                underline: const SizedBox(),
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
            SwitchListTile(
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
            SwitchListTile(
              secondary: const IconBadge(Icons.bug_report_outlined, AppColors.purple),
              title: Text(l.t('crashReports')),
              subtitle: Text(l.t('crashReportsHint')),
              value: s.crashReports,
              onChanged: (v) {
                s.crashReports = v;
                store.saveSettings();
                setCrashReports(v);
              },
            ),
          ]),

          // ================= GÜVENLİK =================
          _Group(title: l.t('grpSecurity'), children: [
            SwitchListTile(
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
                contentPadding: const EdgeInsets.only(left: 72, right: 16),
                title: Text(l.t('lockBiometric')),
                value: s.lockBiometric,
                onChanged: (v) {
                  s.lockBiometric = v;
                  store.saveSettings();
                },
              ),
              ListTile(
                contentPadding: const EdgeInsets.only(left: 72, right: 16),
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
                contentPadding: const EdgeInsets.only(left: 72, right: 16),
                title: Text(l.t('changePin')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setupPin(context),
              ),
            ],
          ]),

        ],
      ),
    );
  }
}


class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('grpSupport'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          // ================= YARDIM VE DESTEK =================
          _Group(title: l.t('grpSupport'), children: [
            ListTile(
              leading: const IconBadge(Icons.help_outline, AppColors.green),
              title: Text(l.t('help')),
              subtitle: Text(l.t('helpHint')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen())),
            ),
            ListTile(
              leading: const IconBadge(Icons.privacy_tip_outlined, AppColors.blue),
              title: Text(l.t('privacyPolicy')),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => openUrl(privacyPolicyUrl),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ListenableBuilder(
              listenable: CloudSync.instance,
              builder: (context, _) => Text(
                CloudSync.instance.user == null ? l.t('about') : l.t('aboutCloud'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const CyberCredit(),
        ],
      ),
    );
  }
}


/// Ana ayarlar menüsündeki büyük satır.
class _MenuTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final IconData? badge;
  final VoidCallback onTap;
  const _MenuTile({required this.icon, required this.color, required this.title, required this.subtitle, required this.onTap, this.badge});
  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: IconBadge(icon, color),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (badge != null) Icon(badge, size: 20, color: AppColors.green),
          const Icon(Icons.chevron_right),
        ]),
        onTap: onTap,
      );
}
