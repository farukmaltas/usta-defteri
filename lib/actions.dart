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
      'qty': formatQty(m.qty),
      'total': formatMoney(m.total, s),
    }));
  }
  return l.t('quoteMsg', {
    'customer': c?.name ?? l.t('customerFallback'),
    'title': job.title,
    'lines': lines.toString(),
    'labor': formatMoney(job.laborCost, s),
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
            store.inTrial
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
