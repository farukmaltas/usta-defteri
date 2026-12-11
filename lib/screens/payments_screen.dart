import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import 'job_detail_screen.dart';

/// Bu ay alınan tüm ödemeler.
class MonthPaymentsScreen extends StatelessWidget {
  const MonthPaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    final list = store.paymentsThisMonth();

    return Scaffold(
      appBar: AppBar(title: Text(l.t('monthIncome'))),
      body: list.isEmpty
          ? EmptyState(l.t('noPaymentsMonth'), icon: Icons.payments_outlined)
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: ListTile(
                    title: Text(l.t('total')),
                    trailing: Text(formatMoney(store.incomeThisMonth, s),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(height: 8),
                ...list.map((e) {
                  final job = e.$1;
                  final p = e.$2;
                  final c = store.customerById(job.customerId);
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.payments_outlined),
                      title: Text(c?.name ?? job.title),
                      subtitle: Text([
                        if (c != null) job.title,
                        formatDate(p.date, s.languageCode),
                        if (p.note.isNotEmpty) p.note,
                      ].join(' • ')),
                      trailing: Text(formatMoney(p.amount, s),
                          style: TextStyle(color: Colors.green.shade600, fontWeight: FontWeight.bold)),
                      onTap: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: job.id))),
                    ),
                  );
                }),
              ],
            ),
    );
  }
}
