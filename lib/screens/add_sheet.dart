import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import 'expenses_screen.dart';
import 'job_detail_screen.dart';
import 'agenda_screen.dart';
import 'jobs_screen.dart';
import 'quick_job.dart';
import 'receipt_screen.dart';
import 'voice_job.dart';

/// Alt menünün ortasındaki "+": tüm ekleme işleri tek yerde.
void showAddSheet(BuildContext context) {
  final l = context.l;
  final nav = Navigator.of(context);
  final items = <(IconData, Color, String, String, VoidCallback)>[
    (Icons.add, AppColors.amber, l.t('newJob'), l.t('addNewJobHint'), () => openNewJob(context)),
    (Icons.bolt, AppColors.orange, l.t('quickJob'), l.t('addQuickHint'), () => showQuickJob(context)),
    (Icons.mic_none, AppColors.navy, l.t('addVoice'), l.t('addVoiceHint'), () => showVoiceJob(context)),
    (Icons.payments_outlined, AppColors.green, l.t('todoTakePayment'), l.t('addPayHint'), () => _pickJobToPay(context)),
    (Icons.receipt_long_outlined, Colors.deepOrange, l.t('addExpense'), l.t('addExpenseHint'), () => showExpenseDialog(context)),
    (Icons.document_scanner_outlined, AppColors.purple, l.t('scanReceipt'), l.t('addScanHint'),
        () => nav.push(MaterialPageRoute(builder: (_) => const ReceiptScreen()))),
  ];
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l.t('addSheetTitle'), style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          GridView(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 122,
            ),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final (icon, color, title, hint, onTap) in items)
                Material(
                  color: Theme.of(ctx).cardColor,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.pop(ctx);
                      onTap();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                      child: Column(children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(14)),
                          child: Icon(icon, color: color),
                        ),
                        const Spacer(),
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        Text(hint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: Theme.of(ctx).textTheme.bodySmall),
                      ]),
                    ),
                  ),
                ),
            ],
          ),
        ]),
      ),
    ),
  );
}

/// Ödeme alınacak işi seç (yalnızca borcu olan işler).
Future<void> _pickJobToPay(BuildContext context) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final s = store.settings;
  final jobs = store.jobs.where((j) => j.hasDebt).toList()
    ..sort((a, b) {
      if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
      return b.balance.compareTo(a.balance);
    });
  if (jobs.isEmpty) {
    showSnack(context, l.t('noDebts'));
    return;
  }
  final job = await showModalBottomSheet<Job>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(l.t('pickJobToPay'), style: Theme.of(ctx).textTheme.titleMedium),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final j in jobs)
                ListTile(
                  title: Text(store.customerById(j.customerId)?.name ?? j.title),
                  subtitle: Text(j.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Text(formatMoney(j.balance, s),
                      style: TextStyle(fontWeight: FontWeight.w700, color: j.isOverdue ? AppColors.red : null)),
                  onTap: () => Navigator.pop(ctx, j),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
  if (job != null && context.mounted) await showAddPaymentDialog(context, job);
}

/// İşler sekmesi: üstte Liste / Ajanda anahtarı (Ajanda artık ayrı sekme değil).
class JobsTab extends StatefulWidget {
  const JobsTab({super.key});

  @override
  State<JobsTab> createState() => _JobsTabState();
}

class _JobsTabState extends State<JobsTab> {
  bool _agenda = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final bar = PreferredSize(
      preferredSize: const Size.fromHeight(56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.10),
              foregroundColor: Colors.white,
              selectedBackgroundColor: Colors.white,
              selectedForegroundColor: AppColors.navy,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
            ),
            segments: [
              ButtonSegment(value: false, icon: const Icon(Icons.list_alt, size: 18), label: Text(l.t('modeList'))),
              ButtonSegment(value: true, icon: const Icon(Icons.calendar_month, size: 18), label: Text(l.t('navAgenda'))),
            ],
            selected: {_agenda},
            onSelectionChanged: (v) => setState(() => _agenda = v.first),
          ),
        ),
      ),
    );
    return _agenda ? AgendaScreen(modeBar: bar) : JobsScreen(modeBar: bar);
  }
}
