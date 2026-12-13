import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart' show matchQuery;
import '../widgets.dart';
import 'job_detail_screen.dart';
import 'voice_job.dart';

/// Sahada tek ekranda iş kaydı: müşteri (rehberden), kısa başlık, gün/saat.
Future<void> showQuickJob(BuildContext context) async {
  final store = context.read<AppStore>();
  if (!store.canCreateJob) {
    await showProDialog(context, reason: context.l.t('limitReached', {'limit': '${AppStore.freeMonthlyJobLimit}'}));
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _QuickJobSheet(),
  );
}

class _QuickJobSheet extends StatefulWidget {
  const _QuickJobSheet();

  @override
  State<_QuickJobSheet> createState() => _QuickJobSheetState();
}

class _QuickJobSheetState extends State<_QuickJobSheet> {
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _phone = TextEditingController();
  final _title = TextEditingController();
  int _day = 0; // 0 bugün, 1 yarın, -1 tarihsiz
  TimeOfDay? _time;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _phone.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickContact() async {
    try {
      final c = await FlutterNativeContactPicker().selectPhoneNumber();
      if (c == null) return;
      setState(() {
        if ((c.fullName ?? '').isNotEmpty) _name.text = c.fullName!;
        final p = c.selectedPhoneNumber ?? ((c.phoneNumbers?.isNotEmpty ?? false) ? c.phoneNumbers!.first : null);
        if (p != null) _phone.text = p;
      });
    } catch (e) {
      if (mounted) showSnack(context, '${context.l.t('contactFailed')} ($e)');
    }
  }

  void _save() {
    final l = context.l;
    if (_title.text.trim().isEmpty) {
      setState(() => _error = l.t('required'));
      return;
    }
    final store = context.read<AppStore>();
    Customer? c;
    if (_name.text.trim().isNotEmpty) c = store.findOrAddCustomer(_name.text, _phone.text);
    DateTime? date;
    if (_day >= 0) {
      final base = DateTime.now().add(Duration(days: _day));
      date = DateTime(base.year, base.month, base.day, _time?.hour ?? 0, _time?.minute ?? 0);
    }
    final job = store.createJob(
      title: _title.text.trim(),
      customerId: c?.id,
      address: c?.address ?? '',
      scheduledDate: date,
    );
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    nav.pop();
    messenger.showSnackBar(SnackBar(
      content: Text(l.t('quickSaved')),
      action: SnackBarAction(
        label: l.t('open'),
        onPressed: () => nav.push(MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: job.id))),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const IconBadge(Icons.bolt, AppColors.amber),
              const SizedBox(width: 12),
              Expanded(child: Text(l.t('quickJob'), style: Theme.of(context).textTheme.titleLarge)),
            ]),
            const SizedBox(height: 4),
            Text(l.t('quickHint'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.red),
                  onPressed: () {
                    final ctx = Navigator.of(context).context;
                    Navigator.pop(context);
                    showVoiceJob(ctx);
                  },
                  icon: const Icon(Icons.mic),
                  label: FittedBox(child: Text(l.t('speakIt'))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.blue),
                  onPressed: _pickContact,
                  icon: const Icon(Icons.contacts_outlined),
                  label: FittedBox(child: Text(l.t('pickContact'))),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                // Yazmaya başlayınca kayıtlı müşteriler önerilir; seçilince telefon da dolar
                child: RawAutocomplete<Customer>(
                  textEditingController: _name,
                  focusNode: _nameFocus,
                  displayStringForOption: (c) => c.name,
                  optionsBuilder: (v) {
                    final q = v.text.trim();
                    if (q.length < 2) return const Iterable<Customer>.empty();
                    return context.read<AppStore>().customers.where((c) => matchQuery(q, [c.name, c.phone])).take(6);
                  },
                  onSelected: (c) {
                    if (c.phone.isNotEmpty) _phone.text = c.phone;
                  },
                  fieldViewBuilder: (ctx, controller, focus, onSubmit) => TextField(
                    controller: controller,
                    focusNode: focus,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: l.t('customer'), prefixIcon: const Icon(Icons.person_outline)),
                  ),
                  optionsViewBuilder: (ctx, onSelected, options) => Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 260, maxWidth: 320),
                        child: ListView(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          children: [
                            for (final c in options)
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.person_outline),
                                title: Text(c.name),
                                subtitle: c.phone.isEmpty ? null : Text(c.phone),
                                onTap: () => onSelected(c),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: l.t('phone'), prefixIcon: const Icon(Icons.phone_outlined)),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.t('whatJob'),
                prefixIcon: const Icon(Icons.handyman_outlined),
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final d in [(0, l.t('today')), (1, l.t('tomorrow')), (-1, l.t('noDate'))])
                  ChoiceChip(
                    label: Text(d.$2),
                    selected: _day == d.$1,
                    onSelected: (_) => setState(() => _day = d.$1),
                  ),
                if (_day >= 0)
                  ActionChip(
                    avatar: const Icon(Icons.schedule, size: 18),
                    label: Text(_time == null ? l.t('time') : _time!.format(context)),
                    onPressed: () async {
                      final t = await showTimePicker(
                          context: context, initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0));
                      if (t != null) setState(() => _time = t);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: _save,
              icon: const Icon(Icons.bolt),
              label: Text(l.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
