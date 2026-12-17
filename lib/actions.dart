import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'l10n.dart';
import 'models.dart';
import 'pdf_quote.dart';
import 'store.dart';
import 'utils.dart';
import 'widgets.dart';

void showSnack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

Future<bool> confirmDialog(BuildContext context, String message) async {
  final l = context.l;
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton.icon(onPressed: () => Navigator.pop(ctx, false), icon: const Icon(Icons.close), label: Text(l.t('cancel'))),
        FilledButton.icon(onPressed: () => Navigator.pop(ctx, true), icon: const Icon(Icons.check), label: Text(l.t('ok'))),
      ],
    ),
  );
  return r ?? false;
}

String _signature(AppSettings s) =>
    [s.businessName, s.ownerName, s.phone].where((e) => e.trim().isNotEmpty).join('\n');

String _ibanLine(AppSettings s, L10n l) => s.iban.trim().isEmpty
    ? ''
    : l.t('ibanLine', {
        'iban': s.iban.trim(),
        'owner': s.ownerName.trim().isEmpty ? '' : ' (${s.ownerName.trim()})',
      });

String buildQuoteMessage(Job job, Customer? c, AppSettings s, L10n l) {
  final lines = StringBuffer();
  for (final m in job.materials) {
    lines.write(l.t('quoteLine', {
      'name': m.name,
      'qty': qtyWithUnit(l, m.qty, m.unit),
      'total': formatMoney(m.total, s),
    }));
  }
  final extra = StringBuffer();
  if (job.discount > 0) extra.write(l.t('quoteDiscountLine', {'amount': formatMoney(job.discount, s)}));
  if (job.vatRate > 0) {
    extra.write(l.t('quoteVatLine', {
      'rate': formatQty(job.vatRate),
      'amount': formatMoney(job.vatAmount, s),
      'inc': job.vatIncluded ? ' ${l.t('vatIncludedNote')}' : '',
    }));
  }
  return l.t('quoteMsg', {
    'customer': c?.name ?? l.t('customerFallback'),
    'title': job.title,
    'lines': lines.toString(),
    'labor': formatMoney(job.laborCost, s),
    'extra': extra.toString(),
    'total': formatMoney(job.total, s),
    'days': '${s.quoteValidityDays}',
    'ibanLine': _ibanLine(s, l),
    'signature': _signature(s),
  }).trim();
}

String buildReminderMessage(Job job, Customer? c, AppSettings s, L10n l) {
  final ibanLine = _ibanLine(s, l);
  return l.t('reminderMsg', {
    'customer': c?.name ?? l.t('customerFallback'),
    'title': job.title,
    'balance': formatMoney(job.balance, s),
    'ibanLine': ibanLine,
    'signature': _signature(s),
  }).trim();
}

Future<void> sendQuoteWhatsApp(BuildContext context, Job job) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final c = store.customerById(job.customerId);
  final ok = await openWhatsApp(c?.phone ?? '', buildQuoteMessage(job, c, store.settings, l));
  if (!ok && context.mounted) showSnack(context, l.t('waFailed'));
}

Future<void> sendReminderWhatsApp(BuildContext context, Job job) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final c = store.customerById(job.customerId);
  final ok = await openWhatsApp(c?.phone ?? '', buildReminderMessage(job, c, store.settings, l));
  if (!ok && context.mounted) showSnack(context, l.t('waFailed'));
}

Future<void> sharePdfQuote(BuildContext context, Job job) async {
  final store = context.read<AppStore>();
  final l = context.l;
  if (!store.isProActive) {
    await showProDialog(context);
    return;
  }
  try {
    await shareQuotePdf(store: store, job: job, l: l);
  } catch (e) {
    if (context.mounted) showSnack(context, '${l.t('pdfFailed')} ($e)');
  }
}

Future<void> shareJobReport(BuildContext context, Job job) async {
  final store = context.read<AppStore>();
  final l = context.l;
  if (!store.isProActive) {
    await showProDialog(context);
    return;
  }
  try {
    await shareJobReportPdf(store: store, job: job, l: l, statusText: statusLabel(l, job.status));
  } catch (e) {
    if (context.mounted) showSnack(context, '${l.t('pdfFailed')} ($e)');
  }
}

Future<void> showProDialog(BuildContext context, {String? reason}) {
  final l = context.l;
  final store = context.read<AppStore>();
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.workspace_premium, size: 40),
      title: Text(l.t('proTitle')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (reason != null) ...[Text(reason, style: const TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 12)],
          Text(l.t('proDesc')),
          const SizedBox(height: 12),
          Text(
            AppStore.fullEdition
                ? l.t('fullEdition')
                : store.inTrial
                ? l.t('trialLeft', {'days': '${store.trialDaysLeft}'})
                : (store.isProActive ? l.t('proActive') : l.t('trialEnded', {'days': '${AppStore.trialDays}'})),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(l.t('proComing'), style: Theme.of(ctx).textTheme.bodySmall),
        ],
      ),
      actions: [TextButton.icon(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close), label: Text(l.t('close')))],
    ),
  );
}

Future<void> callCustomer(BuildContext context, String phone) async {
  final l = context.l;
  final ok = await callPhone(phone);
  if (!ok && context.mounted) showSnack(context, l.t('callFailed'));
}

Future<void> openAddress(BuildContext context, String address) async {
  final l = context.l;
  final ok = await openMaps(address);
  if (!ok && context.mounted) showSnack(context, l.t('mapsFailed'));
}

Future<void> sendOnMyWay(BuildContext context, Job job) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final c = store.customerById(job.customerId);
  final msg = l.t('onMyWayMsg', {
    'customer': c?.name ?? l.t('customerFallback'),
    'title': job.title,
    'signature': _signature(store.settings),
  }).trim();
  final ok = await openWhatsApp(c?.phone ?? '', msg);
  if (!ok && context.mounted) showSnack(context, l.t('waFailed'));
}

Future<void> sendMaintenanceReminder(BuildContext context, Job job) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final c = store.customerById(job.customerId);
  final msg = l.t('maintMsg', {
    'customer': c?.name ?? l.t('customerFallback'),
    'title': job.title,
    'signature': _signature(store.settings),
  }).trim();
  final ok = await openWhatsApp(c?.phone ?? '', msg);
  if (!ok && context.mounted) showSnack(context, l.t('waFailed'));
}

/// Bakım hatırlatması için süre seçtirir (6 ay / 1 yıl / 2 yıl / tarih).
Future<void> pickMaintenance(BuildContext context, Job job) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final base = job.scheduledDate ?? DateTime.now();
  final choice = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(l.t('maintenanceSet'), style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text(l.t('maintHint'))),
          for (final m in [6, 12, 24])
            ListTile(
              leading: const Icon(Icons.autorenew),
              title: Text(l.t('maint$m')),
              subtitle: Text(l.t('maintRepeat', {'months': '$m'})),
              onTap: () => Navigator.pop(ctx, m),
            ),
          ListTile(
            leading: const Icon(Icons.event),
            title: Text(l.t('maintCustom')),
            subtitle: Text(l.t('maintOnce')),
            onTap: () => Navigator.pop(ctx, -1),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice > 0) {
    store.setMaintenance(job, DateTime(base.year, base.month + choice, base.day, 10), months: choice);
  } else {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 180)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (d != null) store.setMaintenance(job, DateTime(d.year, d.month, d.day, 10));
  }
}

/// "12 gün kaldı", "Bugün", "5 gün geçti"
String maintenanceDueText(L10n l, DateTime due) {
  final now = DateTime.now();
  final days = DateTime(due.year, due.month, due.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days == 0) return l.t('maintToday');
  if (days < 0) return l.t('maintOverdue', {'days': '${-days}'});
  return l.t('maintInDays', {'days': '$days'});
}

/// İş bitince müşteriden Google yorumu ister.
Future<void> requestReview(BuildContext context, Job job) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final s = store.settings;
  final c = store.customerById(job.customerId);
  final link = s.reviewLink.trim();
  final msg = l.t('reviewMsg', {
    'customer': c?.name ?? l.t('customerFallback'),
    'title': job.title,
    'link': link.isEmpty ? '' : '\n$link\n',
    'signature': _signature(s),
  }).trim();
  final ok = await openWhatsApp(c?.phone ?? '', msg);
  if (!context.mounted) return;
  if (!ok) {
    showSnack(context, l.t('waFailed'));
  } else if (link.isEmpty) {
    showSnack(context, l.t('reviewLinkMissing'));
  }
}
