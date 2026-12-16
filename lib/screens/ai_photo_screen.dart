import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../ai_assist.dart';
import '../manage_actions.dart';
import '../ai_quota.dart';
import '../cloud_sync.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../utils.dart';
import '../widgets.dart';

/// Fotoğraftan olası arıza ve malzeme önerisi (Gemini). Usta onaylamadan hiçbir şey kaydedilmez.
class AiPhotoScreen extends StatefulWidget {
  final String? jobId;
  const AiPhotoScreen({super.key, this.jobId});

  @override
  State<AiPhotoScreen> createState() => _AiPhotoScreenState();
}

class _AiPhotoScreenState extends State<AiPhotoScreen> {
  static const dailyLimit = 60;
  String? _photoPath;
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;
  AiSuggestion? _result;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource src) async {
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1280, imageQuality: 80);
    if (x == null) return;
    setState(() {
      _photoPath = x.path;
      _result = null;
      _error = null;
    });
  }

  Future<void> _analyze() async {
    final store = context.read<AppStore>();
    final l = context.l;
    if (_photoPath == null) return;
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
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await File(_photoPath!).readAsBytes();
      final r = await suggestFromPhoto(bytes, note: _note.text, lang: store.settings.languageCode);
      AiQuota.commit();
      if (mounted) setState(() => _result = r);
    } catch (e) {
      store.refundAiQuota(); // başarısız istek günlük haktan düşülmez
      final msg = '$e';
      if (mounted) {
        setState(() => _error = msg.contains('App Check') || msg.contains('app-check') || msg.contains('403')
            ? l.t('aiAppCheck')
            : '${l.t('aiFailed')} ($msg)');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _addToJob() {
    final store = context.read<AppStore>();
    final l = context.l;
    final job = widget.jobId == null ? null : store.jobById(widget.jobId!);
    final r = _result;
    if (job == null || r == null) return;
    var n = 0;
    for (final m in r.materials.where((m) => m.include)) {
      final cat = store.catalog.where((c) => c.name.toLowerCase() == m.name.toLowerCase());
      job.materials.add(MaterialItem(
        name: m.name,
        qty: m.qty,
        unit: materialUnits.contains(m.unit) ? m.unit : 'pcs',
        unitPrice: cat.isEmpty ? 0 : cat.first.unitPrice,
        costPrice: cat.isEmpty ? 0 : cat.first.costPrice,
      ));
      n++;
    }
    if (job.description.trim().isEmpty && r.problem.isNotEmpty) job.description = r.problem;
    store.updateJob(job);
    showSnack(context, l.t('aiAdded', {'count': '$n'}));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final s = context.read<AppStore>().settings;
    final theme = Theme.of(context);
    final r = _result;
    final confColor = switch (r?.confidence) {
      'high' => AppColors.green,
      'medium' => AppColors.orange,
      _ => AppColors.red,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l.t('aiTitle'))),
      bottomNavigationBar: r != null && widget.jobId != null && r.materials.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: _addToJob,
                  icon: const Icon(Icons.add_shopping_cart),
                  label: Text(l.t('aiAddToJob')),
                ),
              ),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            color: AppColors.amber.withValues(alpha: 0.15),
            child: ListTile(
              leading: const Icon(Icons.info_outline, color: AppColors.orange),
              title: Text(l.t('aiDisclaimer'), style: theme.textTheme.bodySmall),
            ),
          ),
          if (_photoPath != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(File(_photoPath!), height: 220, fit: BoxFit.cover),
            ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                onPressed: _busy ? null : () => _pick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera),
                label: Text(l.t('camera')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(l.t('gallery')),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            maxLines: 2,
            decoration: InputDecoration(labelText: l.t('aiNote'), prefixIcon: const Icon(Icons.edit_note)),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.purple, minimumSize: const Size.fromHeight(48)),
            onPressed: _photoPath == null || _busy ? null : _analyze,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.auto_awesome),
            label: Text(_busy ? l.t('aiWorking') : l.t('aiAnalyze')),
          ),
          if (_error != null)
            Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: const TextStyle(color: AppColors.red))),
          if (r != null) ...[
            if (r.safety.trim().isNotEmpty)
              Card(
                color: AppColors.red.withValues(alpha: 0.15),
                child: ListTile(
                  leading: const Icon(Icons.warning_amber_rounded, color: AppColors.red),
                  title: Text(r.safety, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            SectionTitle(l.t('aiProblem')),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.problem),
                    const SizedBox(height: 8),
                    InfoPill(icon: Icons.speed, text: '${l.t('aiConfidence')}: ${l.t('conf_${r.confidence}')}', color: confColor),
                    if (r.laborEstimate != null) ...[
                      const SizedBox(height: 6),
                      InfoPill(
                        icon: Icons.handyman_outlined,
                        text: '${l.t('aiLabor')}: ~${formatMoney(r.laborEstimate!, s)}',
                        color: AppColors.blue,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (r.steps.isNotEmpty) ...[
              SectionTitle(l.t('aiSteps')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < r.steps.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${i + 1}. ', style: const TextStyle(fontWeight: FontWeight.bold)),
                            Expanded(child: Text(r.steps[i])),
                          ]),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            if (r.materials.isNotEmpty) ...[
              SectionTitle(l.t('aiMaterials')),
              ...r.materials.map((m) => Card(
                    child: CheckboxListTile(
                      value: m.include,
                      onChanged: (v) => setState(() => m.include = v ?? true),
                      title: Text(m.name),
                      subtitle: Text(qtyWithUnit(l, m.qty, materialUnits.contains(m.unit) ? m.unit : 'pcs')),
                    ),
                  )),
            ],
          ],
        ],
      ),
    );
  }
}
