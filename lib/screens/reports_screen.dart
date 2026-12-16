import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import 'expenses_screen.dart';

enum ReportPeriod { thisMonth, lastMonth, thisYear, all }

(DateTime, DateTime) periodRange(ReportPeriod p) {
  final now = DateTime.now();
  return switch (p) {
    ReportPeriod.thisMonth => (DateTime(now.year, now.month), DateTime(now.year, now.month + 1)),
    ReportPeriod.lastMonth => (DateTime(now.year, now.month - 1), DateTime(now.year, now.month)),
    ReportPeriod.thisYear => (DateTime(now.year), DateTime(now.year + 1)),
    ReportPeriod.all => (DateTime(2000), DateTime(3000)),
  };
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.thisMonth;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    final theme = Theme.of(context);
    final (from, to) = periodRange(_period);
    final r = store.reportBetween(from, to);
    final expense = r.expenses;
    final byCat = store.expenseByCategory(from, to).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = store.topCustomers(from, to);
    final labels = {
      ReportPeriod.thisMonth: l.t('periodThisMonth'),
      ReportPeriod.lastMonth: l.t('periodLastMonth'),
      ReportPeriod.thisYear: l.t('periodThisYear'),
      ReportPeriod.all: l.t('periodAll'),
    };

    // Son 6 ay
    final now = DateTime.now();
    final months = List.generate(6, (i) => DateTime(now.year, now.month - 5 + i));
    final series = months.map((m) {
      final (a, b) = monthRange(m);
      final mr = store.reportBetween(a, b);
      return (m, mr.collected, mr.outflow);
    }).toList();
    final maxV = series.fold<double>(1, (mx, e) => max(mx, max(e.$2, e.$3)));
    final incomeColor = Colors.green.shade600;
    final expenseColor = Colors.red.shade400;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('reports')),
        actions: [
          TextButton.icon(
            style: appBarButtonStyle(),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesScreen())),
            icon: const Icon(Icons.receipt_long_outlined),
            label: Text(l.t('expenses')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(
            spacing: 8,
            children: ReportPeriod.values
                .map((p) => ChoiceChip(
                      label: Text(labels[p]!),
                      selected: _period == p,
                      onSelected: (_) => setState(() => _period = p),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),
          // ---- Nakit: kasaya giren ve çıkan ----
          Row(children: [
            Expanded(child: StatCard(label: l.t('collected'), value: formatMoney(r.collected, s), icon: Icons.trending_up, color: incomeColor, gradient: AppColors.gGreen)),
            Expanded(child: StatCard(label: l.t('outflow'), value: formatMoney(r.outflow, s), icon: Icons.trending_down, color: expenseColor, gradient: AppColors.gPurplePink)),
          ]),
          StatCard(
            label: l.t('cashFlow'),
            value: formatMoney(r.cashFlow, s),
            icon: Icons.account_balance_wallet_outlined,
            color: r.cashFlow >= 0 ? incomeColor : expenseColor,
            gradient: AppColors.gBlue,
          ),
          // ---- Kâr ve KDV (KDV hariç, tamamlanan işlere göre) ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: Text(l.t('profitNet'), style: theme.textTheme.titleMedium)),
                    Text(formatMoney(r.profit, s),
                        style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold, color: r.profit >= 0 ? AppColors.teal : expenseColor)),
                  ]),
                  Text(l.t('profitNetHint', {'n': '${r.doneJobs}'}), style: theme.textTheme.bodySmall),
                  const Divider(height: 20),
                  _line(l.t('revenueNetPeriod'), formatMoney(r.revenueNet, s)),
                  _line(l.t('workerPaidPeriod'), formatMoney(r.workerPaid, s)),
                  const Divider(height: 20),
                  _line(l.t('vatCollected'), formatMoney(r.vatCollected, s)),
                  _line(l.t('vatPaid'), formatMoney(r.vatPaid, s)),
                  _line(l.t('vatDue'), formatMoney(r.vatDue, s), bold: true),
                  const SizedBox(height: 4),
                  Text(l.t('vatHint'), style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
          SectionTitle(l.t('last6Months')),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
              child: Column(
                children: [
                  SizedBox(
                    height: 160,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: series.map((e) {
                        Widget bar(double v, Color c) => Container(
                              width: 12,
                              height: max(2.0, 140 * v / maxV),
                              decoration: BoxDecoration(color: c, borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                            );
                        return Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [bar(e.$2, incomeColor), const SizedBox(width: 3), bar(e.$3, expenseColor)],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: series
                        .map((e) => Expanded(
                              child: Text(DateFormat('MMM', s.languageCode).format(e.$1),
                                  textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.square, size: 12, color: incomeColor),
                      const SizedBox(width: 4),
                      Text(l.t('collected'), style: theme.textTheme.bodySmall),
                      const SizedBox(width: 16),
                      Icon(Icons.square, size: 12, color: expenseColor),
                      const SizedBox(width: 4),
                      Text(l.t('outflow'), style: theme.textTheme.bodySmall),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SectionTitle(l.t('byCategory')),
          if (byCat.isEmpty)
            Padding(padding: const EdgeInsets.all(8), child: Text(l.t('noData')))
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: byCat.map((e) {
                    final pct = expense == 0 ? 0.0 : e.value / expense;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(expenseIcon(e.key), size: 18),
                            const SizedBox(width: 8),
                            Expanded(child: Text(expenseLabel(l, e.key))),
                            Text('${formatMoney(e.value, s)}  (%${(pct * 100).round()})'),
                          ]),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(value: pct, minHeight: 6, borderRadius: BorderRadius.circular(3), color: expenseColor),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          SectionTitle(l.t('topCustomers')),
          if (top.isEmpty)
            Padding(padding: const EdgeInsets.all(8), child: Text(l.t('noData')))
          else
            Card(
              child: Column(
                children: top
                    .asMap()
                    .entries
                    .map((e) => ListTile(
                          dense: true,
                          leading: CircleAvatar(radius: 14, child: Text('${e.key + 1}', style: const TextStyle(fontSize: 12))),
                          title: Text(e.value.$1.name),
                          trailing: Text(formatMoney(e.value.$2, s), style: const TextStyle(fontWeight: FontWeight.bold)),
                        ))
                    .toList(),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}


Widget _line(String label, String value, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(label)),
        Text(value, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.w500)),
      ]),
    );
