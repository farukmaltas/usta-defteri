import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../actions.dart';
import '../l10n.dart';
import '../store.dart';
import '../utils.dart';
import '../voice_parser.dart';
import '../widgets.dart';
import 'job_detail_screen.dart';

/// Sesli iş kaydı: usta konuşur, alanlar kendiliğinden dolar, usta kontrol edip kaydeder.
Future<void> showVoiceJob(BuildContext context) async {
  final store = context.read<AppStore>();
  if (!store.canCreateJob) {
    await showProDialog(context, reason: context.l.t('limitReached', {'limit': '${AppStore.freeMonthlyJobLimit}'}));
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _VoiceJobSheet(),
  );
}

class _VoiceJobSheet extends StatefulWidget {
  const _VoiceJobSheet();

  @override
  State<_VoiceJobSheet> createState() => _VoiceJobSheetState();
}

class _VoiceJobSheetState extends State<_VoiceJobSheet> {
  final SpeechToText _speech = SpeechToText();
  final _transcript = TextEditingController();
  final _customer = TextEditingController();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  String? _customerId;
  DateTime? _date;
  bool _hasTime = false;
  bool _listening = false;
  bool _available = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _speech.cancel();
    for (final c in [_transcript, _customer, _title, _amount]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _start() async {
    final lang = context.read<AppStore>().settings.languageCode;
    try {
      final ok = await _speech.initialize(
        onStatus: (s) {
          if (!mounted) return;
          if (s == 'done' || s == 'notListening') setState(() => _listening = false);
        },
        onError: (e) {
          if (mounted) setState(() => _listening = false);
        },
      );
      if (!mounted) return;
      if (!ok) {
        setState(() => _available = false);
        return;
      }
      setState(() {
        _listening = true;
        _error = null;
      });
      await _speech.listen(
        onResult: _onResult,
        localeId: lang == 'tr' ? 'tr_TR' : 'en_US',
        listenFor: const Duration(seconds: 40),
        pauseFor: const Duration(seconds: 4),
        listenOptions: SpeechListenOptions(partialResults: true, listenMode: ListenMode.dictation, cancelOnError: true),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _available = false;
          _listening = false;
        });
      }
    }
  }

  void _onResult(SpeechRecognitionResult r) {
    if (!mounted) return;
    setState(() => _transcript.text = r.recognizedWords);
    _parse();
  }

  void _parse() {
    final store = context.read<AppStore>();
    final d = parseVoice(_transcript.text, store.customers);
    setState(() {
      _customer.text = d.customerName;
      _customerId = d.customerId;
      _title.text = d.title;
      _amount.text = d.amount == null ? '' : formatQty(d.amount!);
      _date = d.date;
      _hasTime = d.hasTime;
    });
  }

  Future<void> _stop() async {
    await _speech.stop();
    if (mounted) setState(() => _listening = false);
  }

  void _save() {
    final l = context.l;
    if (_title.text.trim().isEmpty) {
      setState(() => _error = l.t('required'));
      return;
    }
    final store = context.read<AppStore>();
    var cid = _customerId;
    final cname = _customer.text.trim();
    if (cid != null && store.customerById(cid)?.name != cname) cid = null; // usta adı değiştirdiyse
    if (cid == null && cname.isNotEmpty) cid = store.findOrAddCustomer(cname, '').id;
    final c = store.customerById(cid);
    final job = store.createJob(
      title: _title.text.trim(),
      customerId: cid,
      address: c?.address ?? '',
      scheduledDate: _date,
      laborCost: parseAmount(_amount.text) ?? 0,
      description: l.t('voiceNote', {'text': _transcript.text.trim()}),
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

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: _hasTime && _date != null ? TimeOfDay.fromDateTime(_date!) : const TimeOfDay(hour: 9, minute: 0),
    );
    setState(() {
      _date = DateTime(d.year, d.month, d.day, t?.hour ?? 0, t?.minute ?? 0);
      _hasTime = t != null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final s = context.read<AppStore>().settings;
    final theme = Theme.of(context);
    final parsed = _transcript.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const IconBadge(Icons.mic, AppColors.red),
              const SizedBox(width: 12),
              Expanded(child: Text(l.t('voiceJob'), style: theme.textTheme.titleLarge)),
            ]),
            const SizedBox(height: 6),
            Text(l.t('voiceExample'), style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            Center(
              child: GestureDetector(
                onTap: _listening ? _stop : _start,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: _listening ? 96 : 84,
                  height: _listening ? 96 : 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _listening ? AppColors.red : AppColors.navy,
                    boxShadow: _listening
                        ? [BoxShadow(color: AppColors.red.withValues(alpha: 0.4), blurRadius: 24, spreadRadius: 6)]
                        : null,
                  ),
                  child: Icon(_listening ? Icons.stop : Icons.mic, color: Colors.white, size: 40),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              !_available ? l.t('voiceUnavailable') : (_listening ? l.t('listening') : l.t('tapToSpeak')),
              textAlign: TextAlign.center,
              style: TextStyle(color: !_available ? AppColors.red : theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _transcript,
              maxLines: 2,
              decoration: InputDecoration(labelText: l.t('whatYouSaid'), prefixIcon: const Icon(Icons.record_voice_over_outlined)),
              onChanged: (_) => _parse(),
            ),
            if (parsed) ...[
              const SizedBox(height: 14),
              Row(children: [
                const Icon(Icons.auto_awesome, size: 18, color: AppColors.amber),
                const SizedBox(width: 6),
                Text(l.t('voiceFilled'), style: theme.textTheme.titleSmall),
              ]),
              const SizedBox(height: 8),
              TextField(
                controller: _customer,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: l.t('customer'),
                  prefixIcon: Icon(_customerId != null ? Icons.verified_user : Icons.person_outline,
                      color: _customerId != null ? AppColors.green : null),
                  helperText: _customerId != null ? l.t('voiceKnownCustomer') : null,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: l.t('whatJob'), prefixIcon: const Icon(Icons.handyman_outlined), errorText: _error),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.event),
                    label: Text(_date == null
                        ? l.t('noDate')
                        : '${formatDate(_date!, s.languageCode)}${_hasTime ? '  ${formatTime(_date!)}' : ''}'),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 130,
                  child: TextField(
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: l.t('labor'), suffixText: s.currencySymbol),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: _save,
                icon: const Icon(Icons.check),
                label: Text(l.t('save')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
