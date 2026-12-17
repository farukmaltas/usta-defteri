import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import 'job_detail_screen.dart';
import 'job_edit_screen.dart';
import '../manage_actions.dart';

enum JobFilter { all, quote, inProgress, waiting, done, unpaid, cancelled }

Future<void> openNewJob(BuildContext context, {String? customerId, DateTime? date, String? title}) async {
  final store = context.read<AppStore>();
  if (!store.canCreateJob) {
    await showProDialog(context,
        reason: context.l.t('limitReached', {'limit': '${AppStore.freeMonthlyJobLimit}'}));
    return;
  }
  await Navigator.push(context, MaterialPageRoute(builder: (_) => JobEditScreen(initialCustomerId: customerId, initialDate: date, initialTitle: title)));
}

class JobsScreen extends StatefulWidget {
  final JobFilter initialFilter;
  final String? title;
  final PreferredSizeWidget? modeBar;
  const JobsScreen({super.key, this.initialFilter = JobFilter.all, this.title, this.modeBar});

  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  late JobFilter _filter = widget.initialFilter;
  String _query = '';

  bool _match(Job j, AppStore store) {
    final ok = switch (_filter) {
      JobFilter.all => j.status != JobStatus.cancelled, // iptaller kendi sekmesinde
      JobFilter.quote => j.status == JobStatus.quote,
      JobFilter.inProgress => j.status == JobStatus.inProgress,
      JobFilter.waiting => j.status == JobStatus.waiting || j.status == JobStatus.postponed,
      JobFilter.done => j.status == JobStatus.done,
      JobFilter.unpaid => j.hasDebt,
      JobFilter.cancelled => j.status == JobStatus.cancelled,
    };
    if (!ok) return false;
    if (_query.isEmpty) return true;
    final c0 = store.customerById(j.customerId);
    return matchQuery(_query, ['#${j.no}', j.title, j.description, j.address, c0?.name, c0?.phone]);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l = context.l;
    final list = store.jobs.where((j) => _match(j, store)).toList();
    final labels = {
      JobFilter.all: l.t('filterAll'),
      JobFilter.quote: l.t('statusQuote'),
      JobFilter.inProgress: l.t('statusInProgress'),
      JobFilter.waiting: l.t('filterWaiting'),
      JobFilter.done: l.t('statusDone'),
      JobFilter.unpaid: l.t('filterUnpaid'),
      JobFilter.cancelled: l.t('statusCancelled'),
    };

    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? l.t('navJobs')), bottom: widget.modeBar),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openNewJob(context),
        icon: const Icon(Icons.add_task),
        label: Text(l.t('newJob')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              decoration: InputDecoration(hintText: l.t('searchJobHint'), prefixIcon: const Icon(Icons.search), isDense: true),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: JobFilter.values
                  .map((f) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: Text(labels[f]!),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      ))
                  .toList(),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(l.t('noJobs'), icon: Icons.handyman_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: list.length,
                    itemBuilder: (ctx, i) => JobTile(job: list[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class JobTile extends StatelessWidget {
  final Job job;
  const JobTile({super.key, required this.job});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final s = store.settings;
    final l = context.l;
    final c = store.customerById(job.customerId);
    final date = job.scheduledDate ?? job.createdAt;
    return Dismissible(
      key: ValueKey('job_${job.id}'),
      direction: DismissDirection.endToStart,
      background: swipeDeleteBackground(context),
      confirmDismiss: (_) => deleteJobWithUndo(context, job),
      child: Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: job.id))),
        onLongPress: () => showJobActions(context, job),
        title: Text(job.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${c?.name ?? l.t('noCustomer')} • ${formatDate(date, s.languageCode)}',
            maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(formatMoney(job.total, s), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            job.hasDebt
                ? Text('${l.t('balance')}: ${formatMoney(job.balance, s)}',
                    style: TextStyle(color: Colors.red.shade700, fontSize: 12))
                : StatusChip(job.status),
          ],
        ),
      ),
      ),
    );
  }
}
