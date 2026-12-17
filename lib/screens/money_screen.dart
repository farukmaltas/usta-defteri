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
import 'jobs_screen.dart';
import 'payments_screen.dart';
import 'reports_screen.dart';
import 'workers_screen.dart';

/// Para sekmesi: alacak, tahsilat/gider/kasa ve kimden ne alınacağı.
class MoneyScreen extends StatefulWidget {
  const MoneyScreen({super.key});

  @override
  State<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends State<MoneyScreen> {
  bool _year = false;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final now = DateTime.now();
    final from = _year ? DateTime(now.year) : DateTime(now.year, now.month);
    final to = _year ? DateTime(now.year + 1) : DateTime(now.year, now.month + 1);
    final r = store.reportBetween(from, to);

    final debtors = store.jobs.where((j) => j.hasDebt).toList()
      ..sort((a, b) {
        if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
        return b.balance.compareTo(a.balance);
      });
    final total = debtors.fold<double>(0, (a, j) => a + j.balance);
    final late = debtors.where((j) => j.isOverdue).fold<double>(0, (a, j) => a + j.balance);
    final lateShare = total <= 0 ? 0.0 : (late / total).clamp(0.0, 1.0);

    Widget tile(String label, double v, Color bg, Color fg, VoidCallback onTap) => Expanded(
          child: Material(
            color: dark ? fg.withValues(alpha: 0.16) : bg,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(formatMoney(v, s),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: dark ? Colors.white : fg)),
                  ),
                ]),
              ),
            ),
          ),
        );

    Widget link(String title, String hint, IconData icon, Widget page) => Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
                  ]),
                ),
              ]),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('navMoney')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: Colors.white,
                selectedBackgroundColor: Colors.white,
                selectedForegroundColor: AppColors.navy,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
              ),
              segments: [
                ButtonSegment(value: false, label: Text(l.t('periodMonth'))),
                ButtonSegment(value: true, label: Text(l.t('periodYear'))),
              ],
              selected: {_year},
              onSelectionChanged: (v) => setState(() => _year = v.first),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          // Toplam alacak
          Material(
            color: dark ? const Color(0xFF22324F) : AppColors.navy,
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => JobsScreen(initialFilter: JobFilter.unpaid, title: l.t('receivable')))),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.t('receivableFrom'), style: const TextStyle(color: Color(0xFFC9D6EA), fontSize: 13)),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(formatMoney(total, s),
                        style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: SizedBox(
                      height: 8,
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (lateShare > 0) Expanded(flex: (lateShare * 1000).round(), child: const ColoredBox(color: Color(0xFFF07A6A))),
                        if (lateShare < 1)
                          Expanded(
                              flex: ((1 - lateShare) * 1000).round(),
                              child: ColoredBox(color: total > 0 ? AppColors.amber : Colors.white24)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 14, runSpacing: 4, children: [
                    _legend(const Color(0xFFF07A6A), l.t('lateSum', {'v': formatMoney(late, s)})),
                    _legend(AppColors.amber, l.t('notDueSum', {'v': formatMoney(total - late, s)})),
                  ]),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            tile(l.t('collected'), r.collected, const Color(0xFFE8F6EE), const Color(0xFF157A4A),
                () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MonthPaymentsScreen()))),
            const SizedBox(width: 8),
            tile(l.t('moneyOut'), r.outflow, const Color(0xFFFDF0E8), const Color(0xFFA8461A),
                () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesScreen()))),
            const SizedBox(width: 8),
            tile(l.t('stripCash'), r.cashFlow, const Color(0xFFEAF1FB), AppColors.navy,
                () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen()))),
          ]),
          SectionTitle(
            l.t('whoOwes'),
            trailing: debtors.length > 5
                ? TextButton(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => JobsScreen(initialFilter: JobFilter.unpaid, title: l.t('receivable')))),
                    child: Text('${l.t('seeAll')} (${debtors.length})'),
                  )
                : null,
          ),
          if (debtors.isEmpty)
            Card(
              child: ListTile(
                leading: const IconBadge(Icons.check_circle_outline, AppColors.green),
                title: Text(l.t('noDebts')),
              ),
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (var i = 0; i < debtors.length && i < 5; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 64),
                  _DebtRow(job: debtors[i]),
                ],
              ]),
            ),
          const SizedBox(height: 12),
          GridView(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2, mainAxisSpacing: 8, crossAxisSpacing: 8, mainAxisExtent: 64),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              link(l.t('reports'), l.t('moneyReportsHint'), Icons.bar_chart, const ReportsScreen()),
              link(l.t('payments'), l.t('moneyPaymentsHint'), Icons.payments_outlined, const MonthPaymentsScreen()),
              link(l.t('expenses'), l.t('moneyExpensesHint'), Icons.receipt_long_outlined, const ExpensesScreen()),
              link(l.t('workers'), l.t('moneyWorkersHint'), Icons.engineering_outlined, const WorkersScreen()),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(Color c, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(color: Color(0xFFE6ECF5), fontSize: 12)),
      ]);
}

class _DebtRow extends StatelessWidget {
  final Job job;
  const _DebtRow({required this.job});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final s = store.settings;
    final l = context.l;
    final theme = Theme.of(context);
    final c = store.customerById(job.customerId);
    final name = c?.name ?? job.title;
    final initials = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    final late = job.isOverdue;
    final days = late ? DateTime.now().difference(job.dueDate!).inDays : 0;
    final dark = theme.brightness == Brightness.dark;
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: job.id))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: late ? AppColors.red.withValues(alpha: 0.15) : theme.colorScheme.primary.withValues(alpha: 0.12),
            child: Text(initials,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: late ? AppColors.red : theme.colorScheme.primary)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(
                late ? '${l.t('todoOverdue', {'n': '$days'})} · ${job.title}' : job.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: late ? AppColors.red : null, fontWeight: late ? FontWeight.w600 : null),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(formatMoney(job.balance, s), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            SizedBox(
              height: 32,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: late
                      ? (dark ? const Color(0xFF1E5A3C) : const Color(0xFFE3F7EA))
                      : (dark ? const Color(0xFF233F6E) : const Color(0xFFEAF1FB)),
                  foregroundColor: late
                      ? (dark ? Colors.white : const Color(0xFF137A3A))
                      : (dark ? Colors.white : const Color(0xFF1E4FA8)),
                ),
                onPressed: () => late ? sendReminderWhatsApp(context, job) : showAddPaymentDialog(context, job),
                child: Text(late ? 'WhatsApp' : l.t('todoTakePayment'), style: const TextStyle(fontSize: 12)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
