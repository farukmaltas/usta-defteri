import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../l10n.dart';
import '../store.dart';
import '../widgets.dart';

/// Müşterinin parmağıyla imza attığı ekran. İmza PNG olarak işe kaydedilir.
class SignatureScreen extends StatefulWidget {
  final String jobId;
  const SignatureScreen({super.key, required this.jobId});

  @override
  State<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends State<SignatureScreen> {
  final _boundary = GlobalKey();
  final List<List<Offset>> _strokes = [];
  bool _saving = false;

  Future<void> _save() async {
    if (_strokes.isEmpty || _saving) return;
    setState(() => _saving = true);
    final store = context.read<AppStore>();
    final l = context.l;
    try {
      final ro = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await ro.toImage(pixelRatio: 2.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final job = store.jobById(widget.jobId);
      if (data != null && job != null) {
        await store.setSignature(job, data.buffer.asUint8List());
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        showSnack(context, '${l.t('backupFailed')} ($e)');
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final store = context.read<AppStore>();
    final job = store.jobById(widget.jobId);
    final customer = store.customerById(job?.customerId);
    return Scaffold(
      appBar: AppBar(title: Text(l.t('signature'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => setState(_strokes.clear),
                  icon: const Icon(Icons.cleaning_services_outlined),
                  label: Text(l.t('clear')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _strokes.isEmpty || _saving ? null : _save,
                  icon: const Icon(Icons.check),
                  label: Text(l.t('save')),
                ),
              ),
            ],
          ),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (job != null) Text(job.title, style: Theme.of(context).textTheme.titleMedium),
            if (customer != null) Text(customer.name),
            const SizedBox(height: 8),
            Text(l.t('signatureInstruction'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: RepaintBoundary(
                  key: _boundary,
                  child: Container(
                    color: Colors.white,
                    child: GestureDetector(
                      onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
                      onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
                      child: CustomPaint(
                        painter: _SignaturePainter(_strokes),
                        size: Size.infinite,
                        child: _strokes.isEmpty
                            ? Center(
                                child: Text(l.t('signHere'),
                                    style: const TextStyle(color: Colors.black26, fontSize: 22)),
                              )
                            : const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Divider(color: AppColors.navy, thickness: 1.2),
          ],
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;
  _SignaturePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0D1B2A)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length == 1) {
        canvas.drawCircle(s.first, 1.5, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (final p in s.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter old) => true;
}
