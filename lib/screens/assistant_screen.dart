import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../actions.dart';
import '../assistant.dart';
import '../cloud_sync.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../manage_actions.dart';
import '../ai_quota.dart';
import '../trades.dart';
import 'marked_photo.dart';
import '../ai_report.dart';
import '../utils.dart';
import '../widgets.dart';

/// İş bilgisini yapay zekâya bağlam olarak verir.
String jobContextText(AppStore store, Job job) {
  final l = L10n(store.settings.languageCode);
  return [
    '${l.t('jobTitle')}: ${job.title}',
    if (job.description.isNotEmpty) '${l.t('description')}: ${job.description}',
    if (job.materials.isNotEmpty)
      '${l.t('materials')}: ${job.materials.map((m) => '${m.name} ${qtyWithUnit(l, m.qty, m.unit)}').join(', ')}',
  ].join('\n');
}

class AssistantScreen extends StatefulWidget {
  final String? jobId;
  final String? conversationId;
  final String? initialPhoto; // photos/ içindeki dosya adı (iş fotoğrafından)
  const AssistantScreen({super.key, this.jobId, this.conversationId, this.initialPhoto});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  static const dailyLimit = 60;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final SpeechToText _speech = SpeechToText();
  Conversation? _convo;
  String? _pendingImage; // dosya adı
  bool _busy = false;
  bool _listening = false;
  String? _error;
  StreamSubscription<String>? _sub;

  @override
  void initState() {
    super.initState();
    _pendingImage = widget.initialPhoto;
    _init();
  }

  Future<void> _init() async {
    final as = AssistantStore.instance;
    await as.load();
    if (!mounted) return;
    setState(() {
      if (widget.conversationId != null) {
        final found = as.conversations.where((c) => c.id == widget.conversationId);
        _convo = found.isEmpty ? null : found.first;
      }
    });
  }

  @override
  void dispose() {
    // Cevap yazılırken çıkılırsa: gelen kısım kaydedilir, istek durdurulur
    if (_busy) {
      _sub?.cancel();
      AssistantStore.instance.touch();
    }
    _sub?.cancel();
    _speech.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 200,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _attach(ImageSource src) async {
    final store = context.read<AppStore>();
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1024, imageQuality: 75);
    if (x == null) return;
    final name = 'ai_${store.newId()}.jpg';
    await File(x.path).copy(store.photoFile(name).path);
    if (!mounted) return;
    setState(() => _pendingImage = name);
  }

  Future<void> _voice() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    final lang = context.read<AppStore>().settings.languageCode;
    try {
      final ok = await _speech.initialize(onStatus: (s) {
        if (mounted && (s == 'done' || s == 'notListening')) setState(() => _listening = false);
      });
      if (!ok) return;
      setState(() => _listening = true);
      await _speech.listen(
        onResult: (r) {
          if (mounted) setState(() => _input.text = r.recognizedWords);
        },
        localeId: lang == 'tr' ? 'tr_TR' : 'en_US',
        listenFor: const Duration(seconds: 40),
        pauseFor: const Duration(seconds: 4),
        listenOptions: SpeechListenOptions(partialResults: true, listenMode: ListenMode.dictation),
      );
    } catch (_) {
      setState(() => _listening = false);
    }
  }

  Future<void> _send([String? preset]) async {
    final store = context.read<AppStore>();
    final l = context.l;
    final text = (preset ?? _input.text).trim();
    if (_busy || (text.isEmpty && _pendingImage == null)) return;
    if (!store.isProActive) {
      await showProDialog(context);
      return;
    }
    if (!CloudSync.instance.ready) {
      setState(() => _error = l.t('aiUnavailable'));
      return;
    }
    if (!await ensureAiConsent(context) || !mounted) return;
    if (!await AiQuota.hasLeft(dailyLimit) || !mounted || !store.useAiQuota(dailyLimit)) {
      if (mounted) setState(() => _error = l.t('aiLimit', {'n': '$dailyLimit'}));
      return;
    }
    final as = AssistantStore.instance;
    final convo = _convo ?? as.create(jobId: widget.jobId);
    if (convo.title.isEmpty) {
      convo.title = text.isEmpty ? l.t('asstPhotoQuestion') : (text.length > 48 ? '${text.substring(0, 48)}…' : text);
    }
    convo.messages.add(ChatMessage(role: 'user', text: text, image: _pendingImage));
    final answer = ChatMessage(role: 'model', text: '');
    convo.messages.add(answer);
    setState(() {
      _convo = convo;
      _input.clear();
      _pendingImage = null;
      _busy = true;
      _error = null;
    });
    _toBottom();

    final job = widget.jobId == null ? null : store.jobById(widget.jobId!);
    final prompt = assistantSystemPrompt(
      store.settings.languageCode,
      jobContext: job == null ? null : jobContextText(store, job),
      businessName: store.settings.businessName,
      trade: tradeById(store.settings.trade)?.label(store.settings.languageCode),
    );
    final history = Conversation(id: convo.id, messages: convo.messages.sublist(0, convo.messages.length - 1));
    _sub = askAssistant(
      convo: history,
      systemPrompt: prompt,
      readImage: (name) async {
        final f = store.photoFile(name);
        return await f.exists() ? await f.readAsBytes() : null;
      },
    ).listen(
      (chunk) {
        answer.text += chunk;
        if (!mounted) return;
        setState(() {});
        _toBottom();
      },
      onError: (e) {
        final msg = '$e';
        if (answer.text.isEmpty) store.refundAiQuota(); // cevap gelmediyse hak geri verilir
        if (!mounted) {
          if (answer.text.isEmpty) convo.messages.remove(answer);
          as.touch();
          return;
        }
        setState(() {
          _busy = false;
          _error = msg.contains('App Check') || msg.contains('app-check') || msg.contains('403')
              ? l.t('aiAppCheck')
              : '${l.t('aiFailed')} ($msg)';
          if (answer.text.isEmpty) convo.messages.remove(answer);
        });
        as.touch();
      },
      onDone: () {
        if (answer.text.isNotEmpty) AiQuota.commit(); // sadece cevap geldiyse sayılır
        as.touch();
        if (mounted) setState(() => _busy = false);
      },
    );
  }

  void _stop() {
    _sub?.cancel();
    setState(() => _busy = false);
    AssistantStore.instance.touch();
  }

  Future<void> _history() async {
    final as = AssistantStore.instance;
    final l = context.l;
    final s = context.read<AppStore>().settings;
    final picked = await showModalBottomSheet<Conversation>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.7,
          child: StatefulBuilder(
            builder: (ctx, setS) => as.conversations.isEmpty
                ? EmptyState(l.t('asstNoHistory'), icon: Icons.forum_outlined)
                : ListView(
                    children: as.conversations
                        .map((c) => ListTile(
                              leading: const Icon(Icons.forum_outlined),
                              title: Text(c.title.isEmpty ? l.t('asstTitle') : c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text('${formatDate(c.createdAt, s.languageCode)} • ${c.messages.length ~/ 2} ${l.t('asstQuestions')}'),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => setS(() => as.delete(c)),
                              ),
                              onTap: () => Navigator.pop(ctx, c),
                            ))
                        .toList(),
                  ),
          ),
        ),
      ),
    );
    if (picked != null) setState(() => _convo = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final store = context.read<AppStore>();
    final theme = Theme.of(context);
    final job = widget.jobId == null ? null : store.jobById(widget.jobId!);
    final msgs = _convo?.messages ?? const <ChatMessage>[];
    final suggestions = [
      l.t('asstQ1'), l.t('asstQ2'), l.t('asstQ3'), l.t('asstQ4'), l.t('asstQ5'), l.t('asstQ6'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          const Icon(Icons.smart_toy_outlined),
          const SizedBox(width: 8),
          Flexible(child: Text(l.t('asstTitle'), overflow: TextOverflow.ellipsis)),
        ]),
        actions: [
          IconButton(tooltip: l.t('asstHistory'), icon: const Icon(Icons.history), onPressed: _history),
          IconButton(
            tooltip: l.t('asstNew'),
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: _busy ? null : () => setState(() => _convo = null),
          ),
        ],
      ),
      body: Column(
        children: [
          if (job != null)
            Container(
              width: double.infinity,
              color: theme.colorScheme.primaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(l.t('asstJobContext', {'title': job.title}),
                  style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
            ),
          Expanded(
            child: msgs.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const SizedBox(height: 12),
                      const Center(child: IconBadge(Icons.smart_toy_outlined, AppColors.purple)),
                      const SizedBox(height: 12),
                      Text(l.t('asstWelcome'), textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Text(l.t('asstWelcomeHint'), textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: suggestions
                            .map((q) => ActionChip(
                                  avatar: const Icon(Icons.chat_bubble_outline, size: 16),
                                  label: Text(q),
                                  onPressed: () => _send(q),
                                ))
                            .toList(),
                      ),
                      const SizedBox(height: 18),
                      Text(l.t('asstDisclaimer'), textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                    ],
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    itemCount: msgs.length,
                    itemBuilder: (ctx, i) => _Bubble(
                      msg: msgs[i],
                      markPhoto: msgs[i].role == 'model' && i > 0 ? activePhoto(msgs, i - 1) : null,
                      question: msgs[i].role == 'model' && i > 0 ? msgs[i - 1].text : '',
                      typing: _busy && i == msgs.length - 1 && msgs[i].role == 'model',
                    ),
                  ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(_error!, style: const TextStyle(color: AppColors.red)),
            ),
          if (_pendingImage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(store.photoFile(_pendingImage!), width: 56, height: 56, fit: BoxFit.cover),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(l.t('asstPhotoAttached'), style: theme.textTheme.bodySmall)),
                IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _pendingImage = null)),
              ]),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  PopupMenuButton<ImageSource>(
                    tooltip: l.t('asstAttach'),
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    onSelected: _attach,
                    itemBuilder: (_) => [
                      PopupMenuItem(value: ImageSource.camera, child: ListTile(leading: const Icon(Icons.photo_camera), title: Text(l.t('camera')))),
                      PopupMenuItem(value: ImageSource.gallery, child: ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(l.t('gallery')))),
                    ],
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: _listening ? l.t('listening') : l.t('asstHint'),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l.t('voiceJob'),
                    icon: Icon(_listening ? Icons.stop_circle_outlined : Icons.mic_none, color: _listening ? AppColors.red : null),
                    onPressed: _voice,
                  ),
                  _busy
                      ? IconButton.filled(onPressed: _stop, icon: const Icon(Icons.stop))
                      : IconButton.filled(onPressed: () => _send(), icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage msg;
  final bool typing;
  /// Cevaptaki işaretlerin çizileceği fotoğraf (sorunun ait olduğu fotoğraf)
  final String? markPhoto;
  final String question;
  const _Bubble({required this.msg, this.typing = false, this.markPhoto, this.question = ''});

  @override
  Widget build(BuildContext context) {
    final mine = msg.role == 'user';
    final theme = Theme.of(context);
    final store = context.read<AppStore>();
    final l = context.l;
    final bg = mine ? AppColors.navy : theme.cardTheme.color ?? theme.colorScheme.surface;
    final fg = mine ? Colors.white : theme.colorScheme.onSurface;
    final (text, marks) = mine ? (msg.text, const <PhotoMark>[]) : splitMarks(msg.text);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.85),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
          border: mine ? null : Border.all(color: theme.dividerColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (msg.image != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(store.photoFile(msg.image!), height: 180, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(Icons.broken_image)),
                ),
              ),
            if (msg.text.isEmpty && typing)
              Row(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8),
                StreamBuilder<int>(
                  stream: Stream.periodic(const Duration(seconds: 1), (i) => i + 1),
                  builder: (_, snap) => Text(
                    snap.hasData ? '${l.t('asstThinking')} ${snap.data} sn' : l.t('asstThinking'),
                    style: TextStyle(color: fg),
                  ),
                ),
              ])
            else if (msg.reported && !typing)
              _ReportedAnswer(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (text.isNotEmpty) RichAnswer(text, color: fg),
                ]),
              )
            else ...[
              // Gaz/elektrik konusunda sabit güvenlik kartı (H-1)
              if (!mine && !typing && text.isNotEmpty)
                if (safetyKind(question, text) case final kind?) _SafetyCard(kind: kind),
              // Yapay zekânın fotoğrafta gösterdiği yerler
              if (marks.isNotEmpty && markPhoto != null && !typing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: MarkedPhoto(file: store.photoFile(markPhoto!), marks: marks),
                ),
              if (text.isNotEmpty) mine ? Text(text, style: TextStyle(color: fg)) : RichAnswer(text, color: fg),
            ],
            if (!mine && msg.text.isNotEmpty && !typing)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!msg.reported)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: l.t('aiReport'),
                      icon: const Icon(Icons.flag_outlined, size: 18),
                      onPressed: () => _reportAnswer(context, msg, text, question, markPhoto != null),
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: l.t('copy'),
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: text));
                      showSnack(context, l.t('copied'));
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Basit biçimlendirme: **kalın**, madde (- / *), numaralı satırlar, başlık (#).
class RichAnswer extends StatelessWidget {
  final String text;
  final Color color;
  const RichAnswer(this.text, {super.key, required this.color});

  List<InlineSpan> _inline(String s, TextStyle base) {
    final spans = <InlineSpan>[];
    final re = RegExp(r'\*\*(.+?)\*\*');
    var last = 0;
    for (final m in re.allMatches(s)) {
      if (m.start > last) spans.add(TextSpan(text: s.substring(last, m.start)));
      spans.add(TextSpan(text: m.group(1), style: base.copyWith(fontWeight: FontWeight.bold)));
      last = m.end;
    }
    if (last < s.length) spans.add(TextSpan(text: s.substring(last)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(color: color, fontSize: 15, height: 1.4);
    final lines = text.split('\n');
    final children = <Widget>[];
    for (final raw in lines) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        children.add(const SizedBox(height: 6));
        continue;
      }
      final h = RegExp(r'^#{1,4}\s+(.*)$').firstMatch(line.trim());
      final bullet = RegExp(r'^\s*[-*•]\s+(.*)$').firstMatch(line);
      final numbered = RegExp(r'^\s*(\d+)[.)]\s+(.*)$').firstMatch(line);
      if (h != null) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 2),
          child: Text.rich(TextSpan(children: _inline(h.group(1)!, base)),
              style: base.copyWith(fontWeight: FontWeight.bold, fontSize: 16)),
        ));
      } else if (bullet != null || numbered != null) {
        final marker = bullet != null ? '•' : '${numbered!.group(1)}.';
        final content = bullet != null ? bullet.group(1)! : numbered!.group(2)!;
        children.add(Padding(
          padding: const EdgeInsets.only(left: 4, top: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 22, child: Text(marker, style: base.copyWith(fontWeight: FontWeight.bold))),
            Expanded(child: Text.rich(TextSpan(children: _inline(content, base)), style: base)),
          ]),
        ));
      } else {
        children.add(Text.rich(TextSpan(children: _inline(line, base)), style: base));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }
}


/// Bildirilen cevap: üstü kapalı gösterilir, istenirse açılır.
class _ReportedAnswer extends StatefulWidget {
  final Widget child;
  const _ReportedAnswer({required this.child});
  @override
  State<_ReportedAnswer> createState() => _ReportedAnswerState();
}

class _ReportedAnswerState extends State<_ReportedAnswer> {
  bool _show = false;
  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.flag, size: 18, color: AppColors.red),
        const SizedBox(width: 6),
        Expanded(child: Text(l.t('aiReportedHidden'), style: const TextStyle(fontStyle: FontStyle.italic))),
      ]),
      TextButton(
        style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
        onPressed: () => setState(() => _show = !_show),
        child: Text(_show ? l.t('aiReportHide') : l.t('aiReportShow')),
      ),
      if (_show) Opacity(opacity: 0.75, child: widget.child),
    ]);
  }
}

/// Google Play üretken yapay zekâ politikası: cevabı uygulama içinden bildirme.
Future<void> _reportAnswer(BuildContext context, ChatMessage msg, String answer, String question, bool hadPhoto) async {
  final l = context.l;
  final store = context.read<AppStore>();
  final note = TextEditingController();
  String reason = 'offensive';
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.t('aiReportTitle'), style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(l.t('aiReportHint'), style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 8),
              for (final r in aiReportReasons)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: r,
                  groupValue: reason,
                  onChanged: (v) => setS(() => reason = v ?? reason),
                  title: Text(l.t('aiReason_$r')),
                ),
              TextField(
                controller: note,
                maxLines: 3,
                maxLength: 1000,
                decoration: InputDecoration(labelText: l.t('aiReportNote'), border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.red, minimumSize: const Size.fromHeight(46)),
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.flag),
                label: Text(l.t('aiReportSend')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    await sendAiReport(
      reason: reason,
      note: note.text,
      answer: answer,
      question: question,
      hadPhoto: hadPhoto,
      lang: store.settings.languageCode,
    );
    msg.reported = true;
    AssistantStore.instance.touch();
    if (context.mounted) showSnack(context, l.t('aiReportThanks'));
  } catch (e) {
    if (context.mounted) showSnack(context, '${l.t('aiReportFailed')} ($e)');
  }
}


class _SafetyCard extends StatelessWidget {
  final SafetyKind kind;
  const _SafetyCard({required this.kind});
  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final gas = kind == SafetyKind.gas;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade300),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(gas ? Icons.local_fire_department : Icons.bolt, color: Colors.red.shade700),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            gas ? l.t('safetyGas') : l.t('safetyElectric'),
            style: TextStyle(color: Colors.red.shade900, fontSize: 13, height: 1.3),
          ),
        ),
      ]),
    );
  }
}
