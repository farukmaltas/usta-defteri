import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'actions.dart';
import 'backup_crypto.dart';
import 'cloud_sync.dart';
import 'l10n.dart';
import 'models.dart';
import 'store.dart';
import 'utils.dart';
import 'widgets.dart';
import 'screens/job_detail_screen.dart';
import 'screens/job_edit_screen.dart';
import 'screens/customers_screen.dart';
import 'screens/jobs_screen.dart';

/// İşi onay alarak siler ve 6 saniye "Geri al" imkânı verir. Silindiyse true döner.
Future<bool> deleteJobWithUndo(BuildContext context, Job job) async {
  final l = context.l;
  final store = context.read<AppStore>();
  final messenger = ScaffoldMessenger.of(context);
  if (job.payments.isNotEmpty) {
    // Ödemesi olan iş silinirse geçmiş ayların tahsilatı da değişir: iptal etmeyi öner
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: Colors.deepOrange, size: 36),
        title: Text(l.t('deletePaidJobTitle')),
        content: Text(l.t('deletePaidJobBody', {'amount': formatMoney(job.paid, store.settings)})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t('cancel'))),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.red),
            onPressed: () => Navigator.pop(ctx, 'delete'),
            child: Text(l.t('deleteAnyway')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            icon: const Icon(Icons.block),
            label: Text(l.t('cancelJobInstead')),
          ),
        ],
      ),
    );
    if (choice == null) return false;
    if (choice == 'cancel') {
      store.setStatus(job, JobStatus.cancelled);
      messenger.showSnackBar(SnackBar(content: Text(l.t('jobCancelledSnack'))));
      return false; // iş listede kalır
    }
  } else {
    final ok = await confirmDialog(context, l.t('confirmDeleteJobNamed', {'title': job.title}));
    if (!ok) return false;
  }
  final info = store.deleteJob(job);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      content: Text(l.t('jobDeleted', {'title': job.title})),
      action: SnackBarAction(label: l.t('undo'), onPressed: () => store.restoreJob(job, info)),
    ));
  return true;
}

/// Müşteriyi silme: işleri varsa "sadece müşteri" ya da "müşteri ve işleri" seçeneği sunar.
Future<bool> deleteCustomerWithUndo(BuildContext context, Customer c) async {
  final l = context.l;
  final store = context.read<AppStore>();
  final messenger = ScaffoldMessenger.of(context);
  final jobCount = store.jobsForCustomer(c.id).length;
  bool? withJobs;
  if (jobCount == 0) {
    if (!await confirmDialog(context, l.t('confirmDeleteCustomerNamed', {'name': c.name}))) return false;
    withJobs = false;
  } else {
    withJobs = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.person_remove_outlined, size: 36, color: AppColors.red),
        title: Text(l.t('deleteCustomerTitle', {'name': c.name})),
        content: Text(l.t('deleteCustomerHasJobs', {'count': '$jobCount'})),
        actions: [
          TextButton.icon(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close), label: Text(l.t('cancel'))),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(ctx, false),
            icon: const Icon(Icons.person_off_outlined),
            label: Text(l.t('deleteOnlyCustomer')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.delete_forever_outlined),
            label: Text(l.t('deleteCustomerAndJobs', {'count': '$jobCount'})),
          ),
        ],
      ),
    );
    if (withJobs == null) return false;
    // Ödemesi olan işler silinirse geçmiş raporlar değişir: bir kez daha sor
    final paid = store.jobsForCustomer(c.id).where((j) => j.payments.isNotEmpty).length;
    if (withJobs && paid > 0 && context.mounted) {
      if (!await confirmDialog(context, l.t('deleteCustomerPaidJobs', {'n': '$paid'}))) return false;
    }
  }
  final info = store.deleteCustomer(c, withJobs: withJobs);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      content: Text(l.t('customerDeleted', {'name': c.name})),
      action: SnackBarAction(label: l.t('undo'), onPressed: () => store.restoreCustomer(c, info)),
    ));
  return true;
}

/// İş için hızlı işlemler (uzun basınca).
Future<void> showJobActions(BuildContext context, Job job) async {
  final l = context.l;
  final store = context.read<AppStore>();
  final nav = Navigator.of(context);
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(job.title, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(formatMoney(job.total, store.settings)),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.open_in_new),
            title: Text(l.t('open')),
            onTap: () {
              Navigator.pop(ctx);
              nav.push(MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: job.id)));
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(l.t('edit')),
            onTap: () {
              Navigator.pop(ctx);
              nav.push(MaterialPageRoute(builder: (_) => JobEditScreen(jobId: job.id)));
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy_all_outlined),
            title: Text(l.t('duplicateJob')),
            subtitle: Text(l.t('duplicateJobHint')),
            onTap: () {
              Navigator.pop(ctx);
              final copy = store.duplicateJob(job);
              nav.push(MaterialPageRoute(builder: (_) => JobEditScreen(jobId: copy.id)));
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Wrap(
              spacing: 8,
              children: JobStatus.values
                  .map((st) => ChoiceChip(
                        label: Text(statusLabel(l, st)),
                        selected: job.status == st,
                        onSelected: (_) {
                          Navigator.pop(ctx);
                          changeJobStatus(context, job, st);
                        },
                      ))
                  .toList(),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: AppColors.red),
            title: Text(l.t('deleteJob'), style: const TextStyle(color: AppColors.red)),
            onTap: () async {
              Navigator.pop(ctx);
              await deleteJobWithUndo(context, job);
            },
          ),
        ],
      ),
      ),
    ),
  );
}

/// Müşteri için hızlı işlemler (uzun basınca).
Future<void> showCustomerActions(BuildContext context, Customer c) async {
  final l = context.l;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: c.phone.isEmpty ? null : Text(c.phone),
          ),
          const Divider(height: 1),
          if (c.phone.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.call),
              title: Text(l.t('call')),
              onTap: () {
                Navigator.pop(ctx);
                callCustomer(context, c.phone);
              },
            ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(l.t('edit')),
            onTap: () {
              Navigator.pop(ctx);
              showCustomerDialog(context, existing: c);
            },
          ),
          ListTile(
            leading: const Icon(Icons.add_task),
            title: Text(l.t('newJob')),
            onTap: () {
              Navigator.pop(ctx);
              openNewJob(context, customerId: c.id);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: AppColors.red),
            title: Text(l.t('deleteCustomer'), style: const TextStyle(color: AppColors.red)),
            onTap: () async {
              Navigator.pop(ctx);
              await deleteCustomerWithUndo(context, c);
            },
          ),
        ],
      ),
      ),
    ),
  );
}

/// Kaydırarak silme için kırmızı arka plan.
Widget swipeDeleteBackground(BuildContext context) => Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(14)),
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.l.t('delete'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          const Icon(Icons.delete_outline, color: Colors.white),
        ],
      ),
    );


/// Yedek geri yükleme şekli: true = birleştir, false = tamamen değiştir, null = vazgeç.
Future<bool?> askRestoreMode(BuildContext context) async {
  final l = context.l;
  final cloud = CloudSync.instance.signedIn;
  final mode = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.restore, size: 36),
      title: Text(l.t('restoreHowTitle')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.t('restoreMergeHint')),
            const SizedBox(height: 8),
            Text(l.t('restoreReplaceHint')),
            if (cloud) ...[
              const SizedBox(height: 12),
              Text(l.t('restoreCloudWarn'), style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t('cancel'))),
        OutlinedButton.icon(
          onPressed: () => Navigator.pop(ctx, false),
          icon: const Icon(Icons.swap_horiz),
          label: Text(l.t('restoreReplace')),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.merge_type),
          label: Text(l.t('restoreMerge')),
        ),
      ],
    ),
  );
  if (mode == false && cloud && context.mounted) {
    // Tamamen değiştirme bulutu da etkiler: ikinci onay
    if (!await confirmDialog(context, l.t('restoreReplaceConfirm'))) return null;
  }
  return mode;
}


const privacyPolicyUrl = 'https://farukmaltas.github.io/usta-defteri/gizlilik.html';

/// Yapay zekâ ilk kez kullanılırken: hangi verinin Google'a gittiğini açıkça söyler (KVKK / Google Play).
Future<bool> ensureAiConsent(BuildContext context) async {
  final store = context.read<AppStore>();
  if (store.settings.aiConsent) return true;
  final l = context.l;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.privacy_tip_outlined, size: 36),
      title: Text(l.t('aiConsentTitle')),
      content: SingleChildScrollView(child: Text(l.t('aiConsentBody'))),
      actions: [
        TextButton(onPressed: () => openUrl(privacyPolicyUrl), child: Text(l.t('privacyPolicy'))),
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.t('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.t('aiConsentAccept'))),
      ],
    ),
  );
  if (ok == true) {
    store.settings.aiConsent = true;
    store.saveSettings();
    return true;
  }
  return false;
}


/// Paylaşılan/indirilen yedeğe parola: "" = parolasız, null = vazgeçildi.
Future<String?> askBackupPassword(BuildContext context) async {
  final l = context.l;
  final p1 = TextEditingController();
  final p2 = TextEditingController();
  String? err;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        icon: const Icon(Icons.lock_outline, size: 36),
        title: Text(l.t('backupPwTitle')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(l.t('backupPwHint')),
            const SizedBox(height: 12),
            TextField(controller: p1, obscureText: true, decoration: InputDecoration(labelText: l.t('backupPw'))),
            const SizedBox(height: 8),
            TextField(
              controller: p2,
              obscureText: true,
              decoration: InputDecoration(labelText: l.t('backupPwRepeat'), errorText: err),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(l.t('backupNoPw'))),
          FilledButton.icon(
            onPressed: () {
              if (p1.text.length < 4) return setD(() => err = l.t('backupPwShort'));
              if (p1.text != p2.text) return setD(() => err = l.t('backupPwMismatch'));
              Navigator.pop(ctx, p1.text);
            },
            icon: const Icon(Icons.lock),
            label: Text(l.t('backupPwSet')),
          ),
        ],
      ),
    ),
  );
}

/// Parolalı yedekse parolayı sorar; yanlışsa tekrar sorar.
Future<void> restoreWithPassword(BuildContext context, Future<void> Function(String? pw) run) async {
  final l = context.l;
  String? pw;
  String? err;
  while (true) {
    try {
      await run(pw);
      return;
    } on PasswordRequiredException {
      // aşağıda sorulur
    } on WrongPasswordException {
      err = l.t('backupPwWrong');
    }
    if (!context.mounted) return;
    final c = TextEditingController();
    final e = err;
    pw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.lock_outline, size: 36),
        title: Text(l.t('backupPwAsk')),
        content: TextField(
          controller: c,
          autofocus: true,
          obscureText: true,
          decoration: InputDecoration(labelText: l.t('backupPw'), errorText: e),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l.t('backupRestore'))),
        ],
      ),
    );
    if (pw == null) throw Exception(l.t('cancel'));
  }
}
