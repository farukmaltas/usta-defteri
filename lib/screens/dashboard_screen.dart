import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import 'job_detail_screen.dart';
import 'jobs_screen.dart';
import 'payments_screen.dart';
import 'expenses_screen.dart';
import 'reports_screen.dart';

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
      ..sort((a, b) => b.balance.compareTo(a.balance));

    return Scaffold(
      appBar: AppBar(
        title: Text(s.businessName.isEmpty ? l.t('appName') : s.businessName),
        actions: [
          IconButton(
            tooltip: l.t('reports'),
            icon: const Icon(Icons.bar_chart),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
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
            Expanded(child: StatCard(label: l.t('netMonth'), value: formatMoney(store.incomeThisMonth - store.expenseThisMonth, s), icon: Icons.account_balance, color: Colors.teal.shade400,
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
          SectionTitle(l.t('awaitingPayment')),
          if (debtors.isEmpty)
            Padding(padding: const EdgeInsets.all(16), child: Text(l.t('noDebtors')))
          else
            ...debtors.map((j) {
              final c = store.customerById(j.customerId);
              return Card(
                child: ListTile(
                  title: Text(c?.name ?? j.title),
                  subtitle: Text(c == null ? l.t('jobNo', {'no': '${j.no}'}) : j.title),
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
          const SizedBox(height: 16),
          const CyberCredit(),
        ],
      ),
    );
  }
}
