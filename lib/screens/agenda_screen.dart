import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import 'job_detail_screen.dart';
import 'jobs_screen.dart';

/// Haftalık şerit + seçili günün işleri.
class AgendaScreen extends StatefulWidget {
  final PreferredSizeWidget? modeBar;
  const AgendaScreen({super.key, this.modeBar});

  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> {
  late DateTime _selected;
  late DateTime _weekStart;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
  static DateTime _monday(DateTime d) => _day(d).subtract(Duration(days: d.weekday - 1));

  @override
  void initState() {
    super.initState();
    _goToday();
  }

  void _goToday() {
    _selected = _day(DateTime.now());
    _weekStart = _monday(_selected);
  }

  void _shiftWeek(int weeks) => setState(() {
        _weekStart = DateTime(_weekStart.year, _weekStart.month, _weekStart.day + 7 * weeks);
        _selected = _weekStart;
      });

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    final l = context.l;
    final theme = Theme.of(context);
    final days = List.generate(7, (i) => DateTime(_weekStart.year, _weekStart.month, _weekStart.day + i));
    final today = _day(DateTime.now());
    final jobs = store.jobsOnDay(_selected);

    return Scaffold(
      appBar: AppBar(
        title: Text(DateFormat('MMMM y', s.languageCode).format(_selected)),
        bottom: widget.modeBar,
        actions: [
          TextButton.icon(style: appBarButtonStyle(), onPressed: () => setState(_goToday), icon: const Icon(Icons.today), label: Text(l.t('today'))),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openNewJob(context, date: _selected),
        icon: const Icon(Icons.add_task),
        label: Text(l.t('newJob')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                IconButton(onPressed: () => _shiftWeek(-1), icon: const Icon(Icons.chevron_left)),
                Expanded(
                  child: Row(
                    children: days.map((d) {
                      final sel = d == _selected;
                      final isToday = d == today;
                      final has = store.jobsOnDay(d).isNotEmpty;
                      return Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setState(() => _selected = d),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: sel ? theme.colorScheme.primary : null,
                              borderRadius: BorderRadius.circular(12),
                              border: isToday && !sel ? Border.all(color: theme.colorScheme.primary) : null,
                            ),
                            child: Column(
                              children: [
                                Text(DateFormat('E', s.languageCode).format(d),
                                    style: TextStyle(fontSize: 11, color: sel ? theme.colorScheme.onPrimary : null)),
                                const SizedBox(height: 2),
                                Text('${d.day}',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: sel ? theme.colorScheme.onPrimary : null)),
                                const SizedBox(height: 4),
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: has
                                        ? (sel ? theme.colorScheme.onPrimary : theme.colorScheme.primary)
                                        : Colors.transparent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                IconButton(onPressed: () => _shiftWeek(1), icon: const Icon(Icons.chevron_right)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(DateFormat('EEEE, d MMMM', s.languageCode).format(_selected),
                  style: theme.textTheme.titleMedium),
            ),
          ),
          Expanded(
            child: jobs.isEmpty
                ? EmptyState(l.t('noJobsDay'), icon: Icons.event_available)
                : ListView(
                    padding: const EdgeInsets.only(bottom: 88),
                    children: jobs.map((j) {
                      final c = store.customerById(j.customerId);
                      final d = j.scheduledDate!;
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: ListTile(
                          leading: SizedBox(
                            width: 52,
                            child: Center(
                              child: Text(hasTime(d) ? formatTime(d) : '—',
                                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                            ),
                          ),
                          title: Text(j.title),
                          subtitle: Text([
                            if (c != null) c.name,
                            if (j.address.isNotEmpty) j.address,
                          ].join(' • ')),
                          trailing: StatusChip(j.status),
                          onTap: () => Navigator.push(
                              context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: j.id))),
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }
}
