import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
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
import 'settings_screen.dart';
import 'agenda_screen.dart';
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
    final now = DateTime.now();
    final today = store.jobsOnDay(now).where((j) => j.status != JobStatus.cancelled).toList();
    // Sıradaki iş: saati geçmemiş ilk açık iş; yoksa ilk açık iş
    Job? next;
    for (final j in today) {
      if (j.status == JobStatus.done) continue;
      final d = j.scheduledDate!;
      if (!hasTime(d) || !d.isBefore(now.subtract(const Duration(hours: 1)))) {
        next = j;
        break;
      }
    }
    next ??= today.where((j) => j.status != JobStatus.done).firstOrNull;
    final rest = today.where((j) => j != next).toList();
    final month = DateTime(now.year, now.month);
    final cash = store.reportBetween(month, DateTime(now.year, now.month + 1)).cashFlow;
    final todos = buildTodos(store);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            _Header(cash: cash),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _warnings(context, store),
                // ---- Bugünün rotası ----
                SectionTitle(
                  today.isEmpty ? l.t('todayRoute') : l.t('todayRouteN', {'n': '${today.length}'}),
                  trailing: TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AgendaScreen())),
                    child: Text(l.t('navAgenda')),
                  ),
                ),
                if (today.isEmpty)
                  Card(
                    child: ListTile(
                      leading: const IconBadge(Icons.event_available, AppColors.blue),
                      title: Text(l.t('noJobsToday')),
                      trailing: const Icon(Icons.add),
                      onTap: () => openNewJob(context, date: now),
                    ),
                  )
                else ...[
                  if (next != null) TodayJobCard(job: next, isNext: true),
                  if (rest.isNotEmpty)
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(children: [
                        for (var i = 0; i < rest.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 12, endIndent: 12),
                          _RouteRow(job: rest[i]),
                        ],
                      ]),
                    ),
                ],
                // ---- Yapılacaklar ----
                SectionTitle(
                  l.t('todoTitle'),
                  trailing: todos.isEmpty
                      ? null
                      : Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(10)),
                          child: Text('${todos.length}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                        ),
                ),
                if (todos.isEmpty)
                  Card(
                    child: ListTile(
                      leading: const IconBadge(Icons.check_circle_outline, AppColors.green),
                      title: Text(l.t('todoEmpty')),
                    ),
                  )
                else
                  _TodoList(todos: todos),
                const SizedBox(height: 8),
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
                          ...monthlyInsights(store, now).take(3).map(InsightTile.new),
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
                      trailing: TextButton.icon(
                          onPressed: () => showProDialog(context),
                          icon: const Icon(Icons.workspace_premium, size: 18),
                          label: Text(l.t('goPro'))),
                    ),
                  ),
                const SizedBox(height: 16),
                const CyberCredit(),
                const SizedBox(height: 24),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  /// Veri okunamadı / Drive yedeği gecikti uyarıları (yalnızca sorun varsa görünür).
  Widget _warnings(BuildContext context, AppStore store) {
    final l = context.l;
    final s = store.settings;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (store.loadError != null || store.skippedRecords > 0)
        Card(
          color: store.loadError != null ? Colors.red.shade50 : Colors.orange.shade50,
          margin: const EdgeInsets.only(top: 8),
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
      ListenableBuilder(
        listenable: DriveBackup.instance,
        builder: (context, _) {
          final d = DriveBackup.instance;
          if (!d.overdue(store) || d.busy) return const SizedBox.shrink();
          final last = DateTime.tryParse(s.driveLastBackup);
          return Card(
            color: Colors.orange.shade50,
            margin: const EdgeInsets.only(top: 8),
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
    ]);
  }
}

/// Lacivert başlık: tarih, selam, asistan ve araçlar; altında tek şerit para özeti.
class _Header extends StatelessWidget {
  final double cash;
  const _Header({required this.cash});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final s = store.settings;
    final l = context.l;
    final now = DateTime.now();
    final h = now.hour;
    final greet = h < 5 ? l.t('greetEvening') : h < 12 ? l.t('greetMorning') : h < 18 ? l.t('greetDay') : l.t('greetEvening');
    final date = DateFormat('d MMMM EEEE', s.languageCode).format(now);
    final top = MediaQuery.paddingOf(context).top;
    void openJobs(JobFilter f, String title) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => JobsScreen(initialFilter: f, title: title)));

    Widget cell(String label, double v, Color color, VoidCallback onTap, {bool first = false}) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Container(
              padding: EdgeInsets.fromLTRB(first ? 4 : 10, 6, 4, 6),
              decoration: first
                  ? null
                  : BoxDecoration(border: Border(left: BorderSide(color: Theme.of(context).dividerColor))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(formatMoney(v, s),
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color)),
                ),
              ]),
            ),
          ),
        );

    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(children: [
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        bottom: 36,
        child: const ColoredBox(color: AppColors.navy),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(16, top + 12, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  date,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFC9D6EA), fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(greet, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              ]),
            ),
            IconButton.filled(
              tooltip: l.t('asstTitle'),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.purple,
                foregroundColor: Colors.white,
                fixedSize: const Size(44, 44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AssistantScreen())),
              icon: const Icon(Icons.auto_awesome, size: 20),
            ),
            const SizedBox(width: 6),
            // Tek, yazılı "Araçlar" düğmesi: simgeleri tanımayan usta da bulur (F-1)
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.12),
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => _showTools(context),
              icon: const Icon(Icons.apps, size: 20),
              label: Text(l.t('tools')),
            ),
            const SizedBox(width: 6),
            // Ayarlar alt menüden buraya taşındı
            IconButton(
              tooltip: l.t('navSettings'),
              style: IconButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.12),
                fixedSize: const Size(44, 44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
              icon: const Icon(Icons.settings_outlined, size: 20),
            ),
          ]),
          const SizedBox(height: 16),
          Material(
            color: Theme.of(context).cardColor,
            elevation: dark ? 0 : 2,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                cell(l.t('monthIncome'), store.incomeThisMonth, dark ? Colors.green.shade300 : const Color(0xFF157A4A),
                    () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MonthPaymentsScreen())),
                    first: true),
                cell(l.t('stripReceivable'), store.totalReceivable, dark ? Colors.red.shade300 : const Color(0xFFB23A3A),
                    () => openJobs(JobFilter.unpaid, l.t('receivable'))),
                cell(l.t('stripCash'), cash, dark ? Colors.white : AppColors.navy,
                    () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen()))),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// Bugünün rotasında sıradaki dışındaki işler: tek satır.
class _RouteRow extends StatelessWidget {
  final Job job;
  const _RouteRow({required this.job});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final c = store.customerById(job.customerId);
    final d = job.scheduledDate!;
    final done = job.status == JobStatus.done;
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: job.id))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          SizedBox(
            width: 52,
            child: Text(hasTime(d) ? formatTime(d) : '—',
                style: TextStyle(fontWeight: FontWeight.w800, color: done ? theme.disabledColor : null)),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(job.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: done ? TextDecoration.lineThrough : null,
                      color: done ? theme.disabledColor : null)),
              if (c != null)
                Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
            ]),
          ),
          if (job.status != JobStatus.inProgress) StatusChip(job.status),
        ]),
      ),
    );
  }
}

enum TodoKind { overdue, collect, quote, maintenance }

class Todo {
  final TodoKind kind;
  final Job job;
  final int days;
  const Todo(this.kind, this.job, this.days);
}

/// Ana sayfadaki "Yapılacaklar": geciken ödeme, tahsilat bekleyen, cevapsız teklif, bakımı gelen.
List<Todo> buildTodos(AppStore store, {DateTime? now}) {
  final t = now ?? DateTime.now();
  int daysSince(DateTime d) => t.difference(d).inDays;
  final out = <Todo>[];
  final debtors = store.jobs.where((j) => j.hasDebt).toList()
    ..sort((a, b) {
      if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
      return b.balance.compareTo(a.balance);
    });
  for (final j in debtors) {
    out.add(j.isOverdue ? Todo(TodoKind.overdue, j, daysSince(j.dueDate!)) : Todo(TodoKind.collect, j, 0));
  }
  final quotes = store.jobs.where((j) => j.status == JobStatus.quote && daysSince(j.createdAt) >= 3).toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  for (final j in quotes) {
    out.add(Todo(TodoKind.quote, j, daysSince(j.createdAt)));
  }
  for (final j in store.maintenanceDueSoon()) {
    out.add(Todo(TodoKind.maintenance, j, 0));
  }
  return out;
}

class _TodoList extends StatefulWidget {
  final List<Todo> todos;
  const _TodoList({required this.todos});

  @override
  State<_TodoList> createState() => _TodoListState();
}

class _TodoListState extends State<_TodoList> {
  static const _limit = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final shown = _all ? widget.todos : widget.todos.take(_limit).toList();
    final more = widget.todos.length - shown.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ...shown.map((t) => _TodoCard(todo: t)),
      if (more > 0)
        TextButton(onPressed: () => setState(() => _all = true), child: Text(l.t('todoMore', {'n': '$more'}))),
    ]);
  }
}

class _TodoCard extends StatelessWidget {
  final Todo todo;
  const _TodoCard({required this.todo});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final s = store.settings;
    final l = context.l;
    final j = todo.job;
    final c = store.customerById(j.customerId);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    final (String tag, Color color, String action, IconData icon, VoidCallback onAction) = switch (todo.kind) {
      TodoKind.overdue => (
          l.t('todoOverdue', {'n': '${todo.days}'}),
          AppColors.red,
          l.t('todoRemind'),
          Icons.chat,
          () => sendReminderWhatsApp(context, j),
        ),
      TodoKind.collect => (
          l.t('todoCollect'),
          AppColors.orange,
          l.t('todoTakePayment'),
          Icons.payments_outlined,
          () => showAddPaymentDialog(context, j),
        ),
      TodoKind.quote => (
          l.t('todoQuote', {'n': '${todo.days}'}),
          AppColors.purple,
          l.t('call'),
          Icons.call,
          (c?.phone ?? '').isEmpty
              ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: j.id)))
              : () => callCustomer(context, c!.phone),
        ),
      TodoKind.maintenance => (
          '${l.t('todoMaint')} · ${maintenanceDueText(l, j.maintenanceDue!)}',
          AppColors.teal,
          l.t('todoMessage'),
          Icons.send,
          () => sendMaintenanceReminder(context, j),
        ),
    };
    final amount = switch (todo.kind) {
      TodoKind.overdue || TodoKind.collect => formatMoney(j.balance, s),
      TodoKind.quote => formatMoney(j.total, s),
      TodoKind.maintenance => null,
    };
    final tagColor = dark ? Color.lerp(color, Colors.white, 0.35)! : color;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: j.id))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tag.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.3, color: tagColor)),
                const SizedBox(height: 3),
                Row(children: [
                  Flexible(
                    child: Text(c?.name ?? l.t('jobNo', {'no': '${j.no}'}),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  if (amount != null) Text(' · $amount', style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                Text(j.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
              ]),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                backgroundColor: color.withValues(alpha: dark ? 0.30 : 0.12),
                foregroundColor: dark ? Colors.white : color,
              ),
              onPressed: onAction,
              icon: Icon(icon, size: 18),
              label: Text(action),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Ana sayfadaki bugünün işi: saat, müşteri, adres ve hızlı eylemler.
class TodayJobCard extends StatelessWidget {
  final Job job;
  final bool isNext;
  const TodayJobCard({super.key, required this.job, this.isNext = false});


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
      shape: isNext
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16), side: const BorderSide(color: AppColors.amber, width: 2))
          : null,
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
                    decoration: BoxDecoration(
                        color: isNext ? AppColors.amber : AppColors.navy, borderRadius: BorderRadius.circular(10)),
                    child: Column(children: [
                      Text(hasTime(d) ? formatTime(d) : '—',
                          style: TextStyle(
                              color: isNext ? AppColors.navy : Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                      if (isNext)
                        Text(l.t('nextJob'),
                            style: const TextStyle(color: AppColors.navy, fontSize: 11, fontWeight: FontWeight.w600)),
                    ]),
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
