import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import '../drive_backup.dart';
import 'calculator_screen.dart';
import 'job_detail_screen.dart';
import 'jobs_screen.dart';
import 'payments_screen.dart';
import 'expenses_screen.dart';
import 'reports_screen.dart';
import 'quick_job.dart';
import 'assistant_screen.dart';
import 'voice_job.dart';
import 'receipt_screen.dart';
import 'insights_screen.dart';
import '../insights.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    void openJobs(JobFilter f, String title) => Navigator.push(
        context, MaterialPageRoute(builder: (_) => JobsScreen(initialFilter: f, title: title)));
    final debtors = store.jobs.where((j) => j.hasDebt).toList()
      ..sort((a, b) {
        if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
        return b.balance.compareTo(a.balance);
      });
    final today = store.jobsOnDay(DateTime.now()).where((j) => j.status != JobStatus.cancelled).toList();
    final maint = store.maintenanceDueSoon();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'quick',
        backgroundColor: AppColors.amber,
        foregroundColor: AppColors.navy,
        onPressed: () => showQuickJob(context),
        icon: const Icon(Icons.bolt),
        label: Text(l.t('quickJob')),
      ),
      appBar: AppBar(
        title: Text(s.businessName.isEmpty ? l.t('appName') : s.businessName),
        // Tek, yazılı "Araçlar" düğmesi: simgeleri tanımayan usta da bulur (F-1)
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              style: appBarButtonStyle(),
              onPressed: () => _showTools(context),
              icon: const Icon(Icons.apps),
              label: Text(l.t('tools')),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // ---- Veri dosyası okunamadı / eksik okundu ----
          if (store.loadError != null || store.skippedRecords > 0)
            Card(
              color: store.loadError != null ? Colors.red.shade50 : Colors.orange.shade50,
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.warning_amber_rounded, color: store.loadError != null ? Colors.red : Colors.deepOrange),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        store.loadError != null ? l.t('dataLoadFailed') : l.t('dataPartial', {'n': '${store.skippedRecords}'}),
                        style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.black87),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text(
                    store.loadError != null ? l.t('dataLoadFailedHint') : l.t('dataPartialHint'),
                    style: const TextStyle(color: Colors.black87),
                  ),
                  if (store.loadError != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () async {
                          if (await confirmDialog(context, l.t('dataContinueConfirm'))) store.acceptLoadError();
                        },
                        child: Text(l.t('dataContinue')),
                      ),
                    ),
                ]),
              ),
            ),
          // ---- Drive yedeği alınamıyor uyarısı ----
          ListenableBuilder(
            listenable: DriveBackup.instance,
            builder: (context, _) {
              final d = DriveBackup.instance;
              if (!d.overdue(store) || d.busy) return const SizedBox.shrink();
              final last = DateTime.tryParse(s.driveLastBackup);
              return Card(
                color: Colors.orange.shade50,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(Icons.cloud_off, color: Colors.deepOrange),
                  title: Text(l.t('driveOverdue'), style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black87)),
                  subtitle: Text(
                    last == null ? l.t('driveNever') : l.t('driveLastShort', {'time': formatDate(last, s.languageCode)}),
                    style: const TextStyle(color: Colors.black54),
                  ),
                  trailing: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Colors.deepOrange),
                    onPressed: () async {
                      try {
                        await d.backupNow(store);
                        if (context.mounted) showSnack(context, l.t('driveDone'));
                      } catch (e) {
                        if (context.mounted) showSnack(context, '${l.t('backupFailed')} ($e)');
                      }
                    },
                    child: Text(l.t('driveBackupShort')),
                  ),
                ),
              );
            },
          ),
          // ---- Usta Asistanı ----
          Padding(
            padding: const EdgeInsets.all(4),
            child: Material(
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: Ink(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0xFF4A3AB8), Color(0xFF8E3FC4)]),
                ),
                child: InkWell(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AssistantScreen())),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.smart_toy_outlined, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(l.t('asstTitle'),
                              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 2),
                          Text(l.t('asstCardHint'), style: const TextStyle(color: Colors.white70, fontSize: 13)),
                        ]),
                      ),
                      const Icon(Icons.chevron_right, color: Colors.white),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(child: StatCard(label: l.t('monthIncome'), value: formatMoney(store.incomeThisMonth, s), icon: Icons.payments, color: Colors.green.shade700,
                gradient: AppColors.gGreen,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MonthPaymentsScreen())))),
            Expanded(child: StatCard(label: l.t('receivable'), value: formatMoney(store.totalReceivable, s), icon: Icons.account_balance_wallet, color: Colors.red.shade700,
                gradient: AppColors.gPurplePink,
                onTap: () => openJobs(JobFilter.unpaid, l.t('receivable')))),
          ]),
          Row(children: [
            Expanded(child: StatCard(label: l.t('expenseMonth'), value: formatMoney(store.expenseThisMonth, s), icon: Icons.receipt_long, color: Colors.deepOrange.shade400,
                gradient: AppColors.gIndigo,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesScreen())))),
            Expanded(child: StatCard(label: l.t('netMonth'), value: formatMoney(store.reportBetween(DateTime(DateTime.now().year, DateTime.now().month), DateTime(DateTime.now().year, DateTime.now().month + 1)).cashFlow, s), icon: Icons.account_balance, color: Colors.teal.shade400,
                gradient: AppColors.gGreenGold,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())))),
          ]),
          Row(children: [
            Expanded(child: StatCard(label: l.t('activeJobs'), value: '${store.countByStatus(JobStatus.inProgress)}', icon: Icons.build,
                gradient: AppColors.gBlue,
                onTap: () => openJobs(JobFilter.inProgress, l.t('activeJobs')))),
            Expanded(child: StatCard(label: l.t('pendingQuotes'), value: '${store.countByStatus(JobStatus.quote)}', icon: Icons.request_quote, color: Colors.orange.shade700,
                gradient: AppColors.gViolet,
                onTap: () => openJobs(JobFilter.quote, l.t('pendingQuotes')))),
          ]),
          const SizedBox(height: 8),
          // ---- Bugünün işleri ----
          SectionTitle(
            l.t('todayJobs'),
            trailing: Text(formatDate(DateTime.now(), s.languageCode), style: Theme.of(context).textTheme.bodySmall),
          ),
          if (today.isEmpty)
            Card(
              child: ListTile(
                leading: const IconBadge(Icons.event_available, AppColors.blue),
                title: Text(l.t('noJobsToday')),
                trailing: const Icon(Icons.add),
                onTap: () => openNewJob(context, date: DateTime.now()),
              ),
            )
          else
            ...today.map((j) => TodayJobCard(job: j)),
          const SizedBox(height: 8),
          // ---- Ödeme bekleyenler ----
          SectionTitle(l.t('awaitingPayment')),
          if (debtors.isEmpty)
            Padding(padding: const EdgeInsets.all(16), child: Text(l.t('noDebtors')))
          else
            ...debtors.map((j) {
              final c = store.customerById(j.customerId);
              return Card(
                child: ListTile(
                  title: Text(c?.name ?? j.title),
                  subtitle: Text(
                    [
                      c == null ? l.t('jobNo', {'no': '${j.no}'}) : j.title,
                      if (j.isOverdue) l.t('overdue'),
                    ].join(' • '),
                    style: j.isOverdue ? TextStyle(color: Colors.red.shade400, fontWeight: FontWeight.w600) : null,
                  ),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: j.id))),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(formatMoney(j.balance, s), style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.bold)),
                      IconButton(
                        tooltip: l.t('sendReminder'),
                        icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
                        onPressed: () => sendReminderWhatsApp(context, j),
                      ),
                    ],
                  ),
                ),
              );
            }),
          // ---- Akıllı özet ----
          Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InsightsScreen())),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.auto_awesome, color: AppColors.amber, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(l.t('smartSummary'),
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                      ),
                      Text(l.t('seeAll'), style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                      const Icon(Icons.chevron_right, size: 18),
                    ]),
                    const SizedBox(height: 6),
                    ...monthlyInsights(store, DateTime.now()).take(3).map(InsightTile.new),
                  ],
                ),
              ),
            ),
          ),
          if (store.inTrial)
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: ListTile(
                leading: const Icon(Icons.celebration_outlined),
                title: Text(l.t('trialLeft', {'days': '${store.trialDaysLeft}'})),
                subtitle: Text(l.t('trialBanner')),
                onTap: () => showProDialog(context),
              ),
            )
          else if (!store.isProActive)
            Card(
              child: ListTile(
                leading: const Icon(Icons.workspace_premium),
                title: Text(l.t('freeUsage', {
                  'used': '${store.jobsCreatedThisMonth}',
                  'limit': '${AppStore.freeMonthlyJobLimit}',
                })),
                trailing: TextButton.icon(onPressed: () => showProDialog(context), icon: const Icon(Icons.workspace_premium, size: 18), label: Text(l.t('goPro'))),
              ),
            ),
          // ---- Bakımı yaklaşanlar ----
          if (maint.isNotEmpty) ...[
            SectionTitle(l.t('maintSoon')),
            ...maint.map((j) {
              final c = store.customerById(j.customerId);
              final overdue = j.maintenanceDue!.isBefore(DateTime.now());
              return Card(
                child: ListTile(
                  leading: const IconBadge(Icons.event_repeat, AppColors.teal),
                  title: Text(c?.name ?? j.title),
                  subtitle: Text('${j.title} • ${maintenanceDueText(l, j.maintenanceDue!)}',
                      style: overdue ? TextStyle(color: Colors.red.shade400) : null),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: j.id))),
                  trailing: IconButton(
                    tooltip: l.t('maintSendReminder'),
                    icon: const Icon(Icons.send, color: AppColors.green),
                    onPressed: () => sendMaintenanceReminder(context, j),
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 16),
          const CyberCredit(),
          const SizedBox(height: 72),
        ],
      ),
    );
  }
}

/// Ana sayfadaki bugünün işi: saat, müşteri, adres ve hızlı eylemler.
class TodayJobCard extends StatelessWidget {
  final Job job;
  const TodayJobCard({super.key, required this.job});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final l = context.l;
    final theme = Theme.of(context);
    final c = store.customerById(job.customerId);
    final d = job.scheduledDate!;
    final address = job.address.isNotEmpty ? job.address : (c?.address ?? '');

    Widget action(IconData icon, String label, Color color, VoidCallback? onTap) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                textStyle: const TextStyle(fontFamily: 'Roboto', fontSize: 13, fontWeight: FontWeight.w600),
              ),
              onPressed: onTap,
              icon: Icon(icon, size: 18),
              label: FittedBox(child: Text(label)),
            ),
          ),
        );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: job.id))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(8)),
                    child: Text(hasTime(d) ? formatTime(d) : '—',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(job.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                        if (c != null) Text(c.name, style: theme.textTheme.bodyMedium),
                        if (address.isNotEmpty)
                          Text(address, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  StatusChip(job.status),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  action(Icons.call, l.t('call'), AppColors.blue,
                      (c?.phone ?? '').isEmpty ? null : () => callCustomer(context, c!.phone)),
                  action(Icons.directions, l.t('directions'), AppColors.teal,
                      address.isEmpty ? null : () => openAddress(context, address)),
                  action(Icons.directions_car, l.t('onMyWay'), AppColors.green, () => sendOnMyWay(context, job)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// Araçlar: büyük, yazılı karolar.
void _showTools(BuildContext context) {
  final l = context.l;
  final nav = Navigator.of(context);
  final items = <(IconData, Color, String, String, VoidCallback)>[
    (Icons.mic_none, AppColors.orange, l.t('voiceJob'), l.t('toolVoiceHint'), () => showVoiceJob(context)),
    (Icons.document_scanner_outlined, AppColors.purple, l.t('scanReceipt'), l.t('toolReceiptHint'),
        () => nav.push(MaterialPageRoute(builder: (_) => const ReceiptScreen()))),
    (Icons.calculate_outlined, AppColors.teal, l.t('calculator'), l.t('toolCalcHint'),
        () => nav.push(MaterialPageRoute(builder: (_) => const CalculatorScreen()))),
    (Icons.bar_chart, AppColors.blue, l.t('reports'), l.t('toolReportsHint'),
        () => nav.push(MaterialPageRoute(builder: (_) => const ReportsScreen()))),
    (Icons.receipt_long_outlined, Colors.deepOrange, l.t('expenses'), l.t('toolExpensesHint'),
        () => nav.push(MaterialPageRoute(builder: (_) => const ExpensesScreen()))),
    (Icons.smart_toy_outlined, AppColors.navy, l.t('asstTitle'), l.t('toolAsstHint'),
        () => nav.push(MaterialPageRoute(builder: (_) => const AssistantScreen()))),
  ];
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l.t('tools'), style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 12),
          GridView(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 124,
            ),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final (icon, color, title, hint, onTap) in items)
                Material(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.pop(ctx);
                      onTap();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        IconBadge(icon, color),
                        const Spacer(),
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        Text(hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(ctx).textTheme.bodySmall),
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
