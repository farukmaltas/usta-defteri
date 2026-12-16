import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';
import 'expenses_screen.dart';
import 'job_edit_screen.dart';
import 'jobs_screen.dart';
import '../manage_actions.dart';
import 'signature_screen.dart';
import 'ai_photo_screen.dart';
import 'assistant_screen.dart';
import 'workers_screen.dart';

class JobDetailScreen extends StatelessWidget {
  final String jobId;
  const JobDetailScreen({super.key, required this.jobId});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final job = store.jobById(jobId);
    final l = context.l;
    if (job == null) return Scaffold(appBar: AppBar());
    final s = store.settings;
    final c = store.customerById(job.customerId);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('jobNo', {'no': '${job.no}'})),
        actions: [
          IconButton(
            tooltip: l.t('asstTitle'),
            icon: const Icon(Icons.smart_toy_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AssistantScreen(jobId: job.id))),
          ),
          IconButton(
            tooltip: l.t('edit'),
            icon: const Icon(Icons.edit),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JobEditScreen(jobId: job.id))),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'copy') {
                final copy = store.duplicateJob(job);
                Navigator.push(context, MaterialPageRoute(builder: (_) => JobEditScreen(jobId: copy.id)));
              } else if (v == 'delete') {
                final nav = Navigator.of(context);
                if (await deleteJobWithUndo(context, job)) nav.pop();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'copy',
                child: ListTile(leading: const Icon(Icons.copy_all_outlined), title: Text(l.t('duplicateJob'))),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: const Icon(Icons.delete_outline, color: AppColors.red),
                  title: Text(l.t('deleteJob'), style: const TextStyle(color: AppColors.red)),
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.paddingOf(context).bottom),
        children: [
          Text(job.title, style: theme.textTheme.headlineSmall),
          if (job.description.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text(job.description)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: JobStatus.values
                .map((st) => ChoiceChip(
                      label: Text(statusLabel(l, st)),
                      selected: job.status == st,
                      onSelected: (_) => changeJobStatus(context, job, st),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.person),
                  title: Text(c?.name ?? l.t('noCustomer')),
                  subtitle: c == null || c.phone.isEmpty ? null : Text(c.phone),
                  trailing: c == null || c.phone.isEmpty
                      ? null
                      : IconButton(
                          tooltip: l.t('phone'),
                          icon: const Icon(Icons.call),
                          onPressed: () => callCustomer(context, c.phone),
                        ),
                ),
                if (job.address.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.place),
                    title: Text(job.address),
                    onTap: () => openAddress(context, job.address),
                    trailing: IconButton(
                      tooltip: l.t('directions'),
                      icon: const Icon(Icons.directions, color: AppColors.blue),
                      onPressed: () => openAddress(context, job.address),
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.event),
                  title: Text(formatDate(job.scheduledDate ?? job.createdAt, s.languageCode) +
                      (job.scheduledDate != null && hasTime(job.scheduledDate!) ? '  ${formatTime(job.scheduledDate!)}' : '')),
                ),
              ],
            ),
          ),
          if (job.dueDate != null || job.warrantyMonths > 0 || job.invoiced)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (job.dueDate != null)
                    InfoPill(
                      icon: Icons.event_busy,
                      text: '${l.t('dueDate')}: ${formatDate(job.dueDate!, s.languageCode)}',
                      color: job.isOverdue ? AppColors.red : AppColors.orange,
                    ),
                  if (job.warrantyMonths > 0)
                    InfoPill(
                      icon: Icons.verified_user_outlined,
                      text: l.t('warrantyUntil', {'date': formatDate(job.warrantyEnd!, s.languageCode)}),
                      color: AppColors.teal,
                    ),
                  if (job.invoiced)
                    InfoPill(
                      icon: Icons.receipt_outlined,
                      text: job.invoiceNo.isEmpty ? l.t('invoiced') : '${l.t('invoiceNo')}: ${job.invoiceNo}',
                      color: AppColors.blue,
                    ),
                ],
              ),
            ),
          // ---- Tutarlar ----
          SectionTitle(l.t('total')),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  ...job.materials.map((m) => _row(
                      '${m.name}  (${qtyWithUnit(l, m.qty, m.unit)} x ${formatMoney(m.unitPrice, s)})', formatMoney(m.total, s))),
                  if (job.materials.isNotEmpty) const Divider(),
                  ...totalLines(job, l).map((e) => e.$3
                      ? Column(children: [const Divider(), _row(e.$1, formatMoney(e.$2, s), bold: true)])
                      : _row(e.$1, formatMoney(e.$2, s))),
                  _row(l.t('paid'), formatMoney(job.paid, s), color: Colors.green.shade700),
                  if (job.status == JobStatus.cancelled)
                    _row(l.t('cancelledKept'), formatMoney(job.paid, s), bold: true, color: Colors.blueGrey)
                  else if (job.overpaid)
                    _row(l.t('overpaid'), formatMoney(-job.balance, s), bold: true, color: Colors.deepOrange)
                  else
                    _row(l.t('balance'), formatMoney(job.balance, s),
                        bold: true, color: job.balance > 0.009 ? Colors.red.shade700 : Colors.green.shade700),
                  if (job.overpaid)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(l.t('overpaidHint'), style: theme.textTheme.bodySmall?.copyWith(color: Colors.deepOrange)),
                    ),
                  // Tahmini kâr: maliyet bilgisi varsa (tek tanım, KDV hariç)
                  if (job.hasCostPrices ||
                      store.expensesForJob(job.id).isNotEmpty ||
                      store.workEntriesForJob(job.id).any((w) => !w.isPayment)) ...[
                    const Divider(),
                    _row(l.t('revenueNet'), formatMoney(job.revenueNet, s)),
                    _row(l.t('jobCostNet'), '− ${formatMoney(store.jobCost(job), s)}'),
                    _row(l.t('profitNet'), formatMoney(store.jobProfit(job), s),
                        bold: true, color: store.jobProfit(job) >= 0 ? AppColors.teal : Colors.red.shade400),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                onPressed: () => sendQuoteWhatsApp(context, job),
                icon: const Icon(Icons.send),
                label: Text(l.t('sendQuoteWa')),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.blue),
                onPressed: () => sharePdfQuote(context, job),
                icon: Icon(store.isProActive ? Icons.picture_as_pdf : Icons.lock_outline),
                label: Text(l.t('pdfQuote')),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                onPressed: () => shareJobReport(context, job),
                icon: Icon(store.isProActive ? Icons.photo_library_outlined : Icons.lock_outline),
                label: Text(l.t('jobReport')),
              ),
              if (job.balance > 0.009 && job.status != JobStatus.quote)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
                  onPressed: () => sendReminderWhatsApp(context, job),
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: Text(l.t('sendReminder')),
                ),
              if (job.status == JobStatus.done)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.amber),
                  onPressed: () => requestReview(context, job),
                  icon: const Icon(Icons.star_outline),
                  label: Text(l.t('askReview')),
                ),
            ],
          ),
          // ---- Müşteri imzası ----
          SectionTitle(l.t('signature')),
          Card(
            child: job.signature == null
                ? ListTile(
                    leading: const IconBadge(Icons.draw_outlined, AppColors.purple),
                    title: Text(l.t('takeSignature')),
                    subtitle: Text(l.t('signatureHint')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SignatureScreen(jobId: job.id))),
                  )
                : ListTile(
                    leading: const IconBadge(Icons.draw_outlined, AppColors.purple),
                    title: Container(
                      height: 70,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                      child: Image.file(store.photoFile(job.signature!), fit: BoxFit.contain),
                    ),
                    subtitle: Text(l.t('signatureSaved')),
                    trailing: IconButton(
                      tooltip: l.t('takeSignature'),
                      icon: const Icon(Icons.refresh),
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SignatureScreen(jobId: job.id))),
                    ),
                  ),
          ),
          // ---- Periyodik bakım ----
          SectionTitle(l.t('maintenance')),
          Card(
            child: job.maintenanceDue == null
                ? ListTile(
                    leading: const IconBadge(Icons.event_repeat, AppColors.teal),
                    title: Text(l.t('maintenanceSet')),
                    subtitle: Text(l.t('maintHint')),
                    trailing: const Icon(Icons.add_alarm),
                    onTap: () => pickMaintenance(context, job),
                  )
                : Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          const IconBadge(Icons.event_repeat, AppColors.teal),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(l.t('maintenanceDue', {'date': formatDate(job.maintenanceDue!, s.languageCode)}),
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                                Text(
                                  '${maintenanceDueText(l, job.maintenanceDue!)} • ${job.maintenanceMonths > 0 ? l.t('maintRepeat', {'months': '${job.maintenanceMonths}'}) : l.t('maintOnce')}',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: l.t('maintRemove'),
                            icon: const Icon(Icons.close),
                            onPressed: () => store.setMaintenance(job, null),
                          ),
                        ]),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                              onPressed: () => sendMaintenanceReminder(context, job),
                              icon: const Icon(Icons.send),
                              label: Text(l.t('maintSendReminder')),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => openNewJob(context,
                                  customerId: job.customerId, title: '${l.t('maintPrefix')}${job.title}'),
                              icon: const Icon(Icons.add_task),
                              label: Text(l.t('maintNewJob')),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => store.completeMaintenance(job),
                              icon: const Icon(Icons.task_alt),
                              label: Text(l.t('maintDone')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
          // ---- Ödemeler ----
          SectionTitle(
            l.t('payments'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (job.paid > 0.009)
                TextButton.icon(
                  onPressed: () => showAddPaymentDialog(context, job, refund: true),
                  icon: const Icon(Icons.undo),
                  label: Text(l.t('addRefund')),
                ),
              TextButton.icon(
                onPressed: () => showAddPaymentDialog(context, job),
                icon: const Icon(Icons.add_card),
                label: Text(l.t('addPayment')),
              ),
            ]),
          ),
          if (job.payments.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(l.t('noPayments')))
          else
            ...job.payments.map((p) => Card(
                  child: ListTile(
                    dense: true,
                    leading: Icon(p.amount < 0 ? Icons.undo : Icons.payments_outlined,
                        color: p.amount < 0 ? Colors.deepOrange : null),
                    title: Text(p.amount < 0 ? '${l.t('refund')}: ${formatMoney(-p.amount, s)}' : formatMoney(p.amount, s)),
                    subtitle: Text([formatDate(p.date, s.languageCode), l.t('pm_${p.method}'), if (p.note.isNotEmpty) p.note].join(' • ')),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (await confirmDialog(context, l.t('confirmDeletePayment'))) store.removePayment(job, p);
                      },
                    ),
                    onTap: () => _editPayment(context, job, p),
                  ),
                )),
          // ---- Masraflar ----
          SectionTitle(
            l.t('jobCosts'),
            trailing: TextButton.icon(
              onPressed: () => showExpenseDialog(context, jobId: job.id),
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(l.t('addExpense')),
            ),
          ),
          ...store.expensesForJob(job.id).map((e) => Card(child: ExpenseTile(expense: e, showJob: false))),
          // ---- Çalışanlar ----
          if (store.workers.isNotEmpty) ...[
            SectionTitle(
              l.t('jobWorkers'),
              trailing: TextButton.icon(
                onPressed: () => showWorkerEntryDialog(context, jobId: job.id),
                icon: const Icon(Icons.engineering_outlined),
                label: Text(l.t('addWorkDay')),
              ),
            ),
            ...store.workEntriesForJob(job.id).map((e) => Card(child: WorkerEntryTile(entry: e, showWorker: true))),
          ],
          // ---- Fotoğraflar ----
          SectionTitle(
            l.t('photos'),
            trailing: TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AiPhotoScreen(jobId: job.id))),
              icon: const Icon(Icons.auto_awesome, color: AppColors.purple),
              label: Text(l.t('aiShort')),
            ),
          ),
          _PhotoSection(job: job, after: false, title: l.t('photosBefore')),
          const SizedBox(height: 8),
          _PhotoSection(job: job, after: true, title: l.t('photosAfter')),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false, Color? color}) {
    final style = TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }

  Future<void> _editPayment(BuildContext context, Job job, Payment p) async {
    final store = context.read<AppStore>();
    final refund = p.amount < 0;
    final result = await showDialog<(double, String, String)>(
      context: context,
      builder: (_) => _PaymentDialog(initial: p.amount.abs(), note: p.note, method: p.method, editing: true, refund: refund),
    );
    if (result == null) return;
    store.updatePayment(job, p, amount: refund ? -result.$1 : result.$1, note: result.$2, method: result.$3);
  }

}

/// Durum değişikliği. "Tamamlandı" yapılınca ve kalan borç varsa tahsilat penceresi açılır (D-3).
Future<void> changeJobStatus(BuildContext context, Job job, JobStatus st) async {
  final store = context.read<AppStore>();
  final old = job.status;
  store.setStatus(job, st);
  if (st == JobStatus.done && old != JobStatus.done && job.balance > 0.009 && context.mounted) {
    await showAddPaymentDialog(context, job, afterDone: true);
  }
}

/// Ödeme veya iade ekleme. Kalandan fazla ödeme girilirse sorar (G-6).
Future<void> showAddPaymentDialog(BuildContext context, Job job, {bool refund = false, bool afterDone = false}) async {
  final store = context.read<AppStore>();
  final l = context.l;
  final s = store.settings;
  final initial = refund ? job.paid : (job.balance > 0 ? job.balance : 0.0);
  final result = await showDialog<(double, String, String)>(
    context: context,
    builder: (_) => _PaymentDialog(initial: initial, refund: refund, afterDone: afterDone),
  );
  if (result == null || !context.mounted) return;
  var amount = result.$1;
  if (refund) {
    amount = -amount;
  } else if (amount > job.balance + 0.009 && job.status != JobStatus.cancelled) {
    final over = amount - (job.balance > 0 ? job.balance : 0);
    final ok = await confirmDialog(context, l.t('overpayConfirm', {'over': formatMoney(over, s)}));
    if (!ok) return;
  }
  // Aynı gün aynı tutar ikinci kez girilirse sor (çift kayıt önlemi)
  final now = DateTime.now();
  final dup = job.payments.any((p) =>
      (p.amount - amount).abs() < 0.009 && p.date.year == now.year && p.date.month == now.month && p.date.day == now.day);
  if (dup && context.mounted && !await confirmDialog(context, l.t('duplicatePayment'))) return;
  store.addPayment(job, amount, note: result.$2, method: result.$3);
}

class _PaymentDialog extends StatefulWidget {
  final double initial;
  final String note;
  final String method;
  final bool editing;
  final bool refund;
  final bool afterDone;
  const _PaymentDialog(
      {required this.initial, this.note = '', this.method = 'cash', this.editing = false, this.refund = false, this.afterDone = false});

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount;
  final TextEditingController _note = TextEditingController();
  String _method = 'cash';

  @override
  void initState() {
    super.initState();
    _note.text = widget.note;
    _method = widget.method;
    _amount = TextEditingController(text: widget.initial > 0 ? formatQty(widget.initial) : '');
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final symbol = context.read<AppStore>().settings.currencySymbol;
    return AlertDialog(
      icon: widget.afterDone ? const Icon(Icons.task_alt, color: Colors.green, size: 36) : null,
      title: Text(widget.afterDone
          ? l.t('doneCollect')
          : widget.refund
              ? l.t('addRefund')
              : (widget.editing ? l.t('editPayment') : l.t('addPayment'))),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l.t('amount'), suffixText: symbol),
              validator: (v) {
                final a = parseAmount(v ?? '');
                return (a == null || a <= 0) ? l.t('invalidNumber') : null;
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: paymentMethods
                  .map((m) => ChoiceChip(
                        avatar: Icon(paymentMethodIcon(m), size: 18),
                        label: Text(l.t('pm_$m')),
                        selected: _method == m,
                        onSelected: (_) => setState(() => _method = m),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _note, decoration: InputDecoration(labelText: l.t('note'))),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
            label: Text(widget.afterDone ? l.t('later') : l.t('cancel'))),
        FilledButton.icon(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, (parseAmount(_amount.text)!, _note.text.trim(), _method));
          },
          icon: const Icon(Icons.check),
          label: Text(l.t('save')),
        ),
      ],
    );
  }
}

class _PhotoSection extends StatelessWidget {
  final Job job;
  final bool after;
  final String title;
  const _PhotoSection({required this.job, required this.after, required this.title});

  Future<void> _add(BuildContext context) async {
    final l = context.l;
    final store = context.read<AppStore>();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(children: [
          ListTile(leading: const Icon(Icons.photo_camera), title: Text(l.t('camera')), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library), title: Text(l.t('gallery')), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    final x = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 80);
    if (x == null) return;
    await store.addPhoto(job, x.path, after: after);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final l = context.l;
    final photos = after ? job.afterPhotos : job.beforePhotos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(left: 4, bottom: 6), child: Text(title, style: Theme.of(context).textTheme.labelLarge)),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ...photos.map((name) => GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        backgroundColor: Colors.black,
                        appBar: AppBar(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          actions: [
                            TextButton.icon(
                              style: TextButton.styleFrom(foregroundColor: Colors.white),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AssistantScreen(jobId: job.id, initialPhoto: name),
                                ),
                              ),
                              icon: const Icon(Icons.smart_toy_outlined),
                              label: Text(l.t('asstAsk')),
                            ),
                            Builder(
                              builder: (vctx) => IconButton(
                                tooltip: l.t('delete'),
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  if (await confirmDialog(vctx, l.t('deletePhoto'))) {
                                    await store.removePhoto(job, name);
                                    if (vctx.mounted) Navigator.pop(vctx);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        body: Center(child: InteractiveViewer(child: Image.file(store.photoFile(name)))),
                      ),
                    ),
                  ),
                  onLongPress: () async {
                    if (await confirmDialog(context, l.t('deletePhoto'))) await store.removePhoto(job, name);
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      store.photoFile(name),
                      width: 92,
                      height: 92,
                      fit: BoxFit.cover,
                      cacheWidth: 240,
                      errorBuilder: (_, __, ___) => const SizedBox(width: 92, height: 92, child: Icon(Icons.broken_image)),
                    ),
                  ),
                )),
            InkWell(
              onTap: () => _add(context),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  border: Border.all(color: Theme.of(context).colorScheme.outline),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.add_a_photo_outlined),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
