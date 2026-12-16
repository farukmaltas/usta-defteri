import 'package:flutter/material.dart';

import 'l10n.dart';
import 'models.dart';
import 'store.dart';
import 'utils.dart';
import 'widgets.dart';

/// Tek bir özet cümlesi.
class Insight {
  final IconData icon;
  final Color color;
  final String text;
  final int priority; // küçük = önce gösterilir
  const Insight(this.icon, this.color, this.text, this.priority);
}

/// "Kombi bağlantısı" → "Kombi": iş başlığının ilk anlamlı kelimesi iş türü sayılır.
String jobCategory(String title) {
  const skip = {'bakım:', 'maintenance:', 've', 'ile', 'için'};
  for (final w in title.trim().split(RegExp(r'\s+'))) {
    final low = w.toLowerCase();
    if (low.length < 3 || skip.contains(low)) continue;
    return w[0].toUpperCase() + w.substring(1).toLowerCase();
  }
  return title;
}

/// Seçilen ay için kural tabanlı akıllı özet (internet ve yapay zekâ gerektirmez).
List<Insight> monthlyInsights(AppStore store, DateTime month) {
  final l = L10n(store.settings.languageCode);
  final s = store.settings;
  String m(double v) => formatMoney(v, s);
  final (from, to) = monthRange(month);
  final (prevFrom, prevTo) = monthRange(DateTime(month.year, month.month - 1));
  final out = <Insight>[];

  // Gelir ve geçen aya göre değişim
  final income = store.incomeBetween(from, to);
  final prevIncome = store.incomeBetween(prevFrom, prevTo);
  if (income > 0 || prevIncome > 0) {
    if (prevIncome > 0) {
      final pct = ((income - prevIncome) / prevIncome * 100).round();
      out.add(Insight(
        pct >= 0 ? Icons.trending_up : Icons.trending_down,
        pct >= 0 ? AppColors.green : AppColors.red,
        l.t(pct >= 0 ? 'insIncomeUp' : 'insIncomeDown', {'income': m(income), 'pct': '${pct.abs()}'}),
        1,
      ));
    } else {
      out.add(Insight(Icons.payments_outlined, AppColors.green, l.t('insIncome', {'income': m(income)}), 1));
    }
  }

  // En çok kazandıran iş türü
  final byCat = <String, double>{};
  for (final j in store.jobs) {
    for (final p in j.payments) {
      if (!p.date.isBefore(from) && p.date.isBefore(to)) {
        final c = jobCategory(j.title);
        byCat[c] = (byCat[c] ?? 0) + p.amount;
      }
    }
  }
  if (byCat.isNotEmpty && income > 0) {
    final top = byCat.entries.reduce((a, b) => a.value >= b.value ? a : b);
    out.add(Insight(Icons.emoji_events_outlined, AppColors.amber,
        l.t('insTopCategory', {'cat': top.key, 'amount': m(top.value), 'pct': '${(top.value / income * 100).round()}'}), 2));
  }

  // 30 günü geçmiş alacaklar
  final now = DateTime.now();
  final lateJobs = store.jobs.where((j) {
    if (!j.hasDebt) return false;
    final ref = j.dueDate ?? j.scheduledDate ?? j.createdAt;
    return now.difference(ref).inDays > 30;
  }).toList();
  if (lateJobs.isNotEmpty) {
    final total = lateJobs.fold<double>(0, (t, j) => t + j.balance);
    out.add(Insight(Icons.warning_amber_rounded, AppColors.red,
        l.t('insLateDebts', {'count': '${lateJobs.length}', 'total': m(total)}), 0));
  }

  // Cevap bekleyen eski teklifler
  final oldQuotes = store.jobs.where((j) => j.status == JobStatus.quote && now.difference(j.createdAt).inDays >= 7).length;
  if (oldQuotes > 0) {
    out.add(Insight(Icons.hourglass_bottom, AppColors.orange, l.t('insOldQuotes', {'count': '$oldQuotes'}), 3));
  }

  // Gider oranı
  final expense = store.reportBetween(from, to).outflow; // personel ödemeleri dahil
  if (income > 0 && expense > 0) {
    final ratio = (expense / income * 100).round();
    out.add(Insight(Icons.pie_chart_outline, ratio > 60 ? AppColors.red : AppColors.blue,
        l.t('insExpenseRatio', {'pct': '$ratio', 'net': m(income - expense)}), 4));
  }

  // En iyi müşteri
  final top = store.topCustomers(from, to, count: 1);
  if (top.isNotEmpty) {
    out.add(Insight(Icons.star_outline, AppColors.purple,
        l.t('insTopCustomer', {'name': top.first.$1.name, 'amount': m(top.first.$2)}), 5));
  }

  // Yaklaşan bakımlar (tekrar iş fırsatı)
  final maint = store.maintenanceDueSoon().length;
  if (maint > 0) {
    out.add(Insight(Icons.event_repeat, AppColors.teal, l.t('insMaintenance', {'count': '$maint'}), 3));
  }

  // Çalışanlara borç
  final owed = store.workers.fold<double>(0, (t, w) => t + store.workerBalance(w.id));
  if (owed > 0.009) {
    out.add(Insight(Icons.engineering_outlined, AppColors.orange, l.t('insWorkersOwed', {'amount': m(owed)}), 6));
  }

  // İş sayısı
  final jobsCount = store.jobs.where((j) => !j.createdAt.isBefore(from) && j.createdAt.isBefore(to)).length;
  if (jobsCount > 0) {
    out.add(Insight(Icons.handyman_outlined, AppColors.navy, l.t('insJobCount', {'count': '$jobsCount'}), 7));
  }

  if (out.isEmpty) out.add(Insight(Icons.lightbulb_outline, AppColors.blue, l.t('insEmpty'), 9));
  out.sort((a, b) => a.priority.compareTo(b.priority));
  return out;
}

class InsightTile extends StatelessWidget {
  final Insight insight;
  const InsightTile(this.insight, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: insight.color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(insight.icon, size: 18, color: insight.color),
          ),
          const SizedBox(width: 10),
          Expanded(child: Padding(padding: const EdgeInsets.only(top: 4), child: Text(insight.text))),
        ],
      ),
    );
  }
}
