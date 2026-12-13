import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../assistant.dart';
import '../widgets.dart';

/// Kutuların renkleri (1, 2, 3, 4…).
const markColors = [Color(0xFFFFB300), Color(0xFF00E5FF), Color(0xFFFF4081), Color(0xFF76FF03), Color(0xFFFF6E40), Color(0xFFE040FB)];

/// Fotoğraf + yapay zekânın işaretlediği yerler (numaralı kutular).
/// Dokununca tam ekranda yakınlaştırılabilir hâli açılır.
class MarkedPhoto extends StatefulWidget {
  final File file;
  final List<PhotoMark> marks;
  final double maxHeight;
  const MarkedPhoto({super.key, required this.file, required this.marks, this.maxHeight = 320});

  @override
  State<MarkedPhoto> createState() => _MarkedPhotoState();
}

class _MarkedPhotoState extends State<MarkedPhoto> {
  double? _aspect; // genişlik / yükseklik

  @override
  void initState() {
    super.initState();
    _loadSize();
  }

  Future<void> _loadSize() async {
    try {
      final bytes = await widget.file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final a = frame.image.width / frame.image.height;
      frame.image.dispose();
      if (mounted) setState(() => _aspect = a);
    } catch (_) {
      if (mounted) setState(() => _aspect = 4 / 3);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _aspect;
    if (a == null) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => _MarkedPhotoFull(file: widget.file, marks: widget.marks, aspect: a)),
          ),
          child: LayoutBuilder(builder: (context, c) {
            var w = c.maxWidth;
            var h = w / a;
            if (h > widget.maxHeight) {
              h = widget.maxHeight;
              w = h * a;
            }
            return ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: w, height: h, child: _MarkedImage(file: widget.file, marks: widget.marks)),
            );
          }),
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < widget.marks.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(children: [
              _Num(i + 1, markColors[i % markColors.length]),
              const SizedBox(width: 6),
              Expanded(child: Text(widget.marks[i].label, style: const TextStyle(fontWeight: FontWeight.w600))),
            ]),
          ),
      ],
    );
  }
}

class _MarkedImage extends StatelessWidget {
  final File file;
  final List<PhotoMark> marks;
  const _MarkedImage({required this.file, required this.marks});

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        Image.file(file, fit: BoxFit.fill, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image)),
        CustomPaint(painter: _MarkPainter(marks)),
      ]);
}

class _MarkPainter extends CustomPainter {
  final List<PhotoMark> marks;
  _MarkPainter(this.marks);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = (size.shortestSide / 110).clamp(2.0, 5.0);
    for (var i = 0; i < marks.length; i++) {
      final m = marks[i];
      final color = markColors[i % markColors.length];
      final r = Rect.fromLTRB(
        m.xmin / 1000 * size.width,
        m.ymin / 1000 * size.height,
        m.xmax / 1000 * size.width,
        m.ymax / 1000 * size.height,
      );
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(6));
      // Koyu gölge + renkli çerçeve: her renkte fotoğrafta görünsün
      canvas.drawRRect(rr, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 2.5
        ..color = Colors.black54);
      canvas.drawRRect(rr, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = color);
      // Numara rozeti
      final rad = (size.shortestSide / 28).clamp(9.0, 16.0);
      var c = Offset(r.left, r.top);
      c = Offset(c.dx.clamp(rad, size.width - rad), c.dy.clamp(rad, size.height - rad));
      canvas.drawCircle(c, rad + 1.5, Paint()..color = Colors.black54);
      canvas.drawCircle(c, rad, Paint()..color = color);
      final tp = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.w800, fontSize: rad * 1.2, fontFamily: 'Roboto'),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.marks != marks;
}

class _Num extends StatelessWidget {
  final int n;
  final Color color;
  const _Num(this.n, this.color);
  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Text('$n', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800, fontSize: 12)),
      );
}

class _MarkedPhotoFull extends StatelessWidget {
  final File file;
  final List<PhotoMark> marks;
  final double aspect;
  const _MarkedPhotoFull({required this.file, required this.marks, required this.aspect});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: Column(children: [
          Expanded(
            child: InteractiveViewer(
              maxScale: 6,
              child: Center(
                child: AspectRatio(aspectRatio: aspect, child: _MarkedImage(file: file, marks: marks)),
              ),
            ),
          ),
          Container(
            color: AppColors.navy,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < marks.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        _Num(i + 1, markColors[i % markColors.length]),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(marks[i].label,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                        ),
                      ]),
                    ),
                ],
              ),
            ),
          ),
        ]),
      );
}
