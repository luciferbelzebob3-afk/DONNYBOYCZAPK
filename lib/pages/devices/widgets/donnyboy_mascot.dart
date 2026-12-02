import 'dart:math' as math;
import 'package:flutter/material.dart';

enum DonnyMood { sleeping, searching, connected, updating, done }

class DonnyBoyMascot extends StatefulWidget {
  const DonnyBoyMascot({super.key, required this.mood});
  final DonnyMood mood;
  @override
  State<DonnyBoyMascot> createState() => _DonnyBoyMascotState();
}

class _DonnyBoyMascotState extends State<DonnyBoyMascot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this, duration: const Duration(seconds: 4),
  )..repeat();
  @override
  void dispose() { _clock.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Semantics(
    label: switch (widget.mood) {
      DonnyMood.sleeping => 'Flipper není připojen',
      DonnyMood.searching => 'Hledám Flipper',
      DonnyMood.connected => 'Flipper připojen',
      DonnyMood.updating => 'Nahrávám firmware',
      DonnyMood.done => 'Firmware nainstalován',
    },
    child: Container(
      color: Colors.black,
      height: MediaQuery.sizeOf(context).height * .4,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _clock,
        builder: (context, _) => CustomPaint(
          painter: _DonnyPainter(widget.mood,
            MediaQuery.disableAnimationsOf(context) ? .25 : _clock.value),
        ),
      ),
    ),
  );
}

class _DonnyPainter extends CustomPainter {
  _DonnyPainter(this.mood, this.t);
  final DonnyMood mood;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 300, size.height / 300);
    canvas.translate((size.width - 300 * scale) / 2, (size.height - 300 * scale) / 2);
    canvas.scale(scale);
    final white = Paint()..color = Colors.white..style = PaintingStyle.stroke
      ..strokeWidth = 5..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    final black = Paint()..color = Colors.black;
    canvas.translate(0, mood == DonnyMood.sleeping ? 2 * math.sin(t * math.pi * 2) : 0);
    final hood = Path()..moveTo(150, 25)..cubicTo(95, 34, 52, 86, 54, 145)
      ..quadraticBezierTo(58, 181, 94, 195)..lineTo(69, 218)
      ..quadraticBezierTo(47, 241, 53, 273)..lineTo(247, 273)
      ..quadraticBezierTo(253, 241, 231, 218)..lineTo(206, 195)
      ..quadraticBezierTo(242, 181, 246, 145)
      ..cubicTo(248, 86, 205, 34, 150, 25)..close();
    canvas.drawPath(hood, black); canvas.drawPath(hood, white);
    final inner = Path()..moveTo(150, 49)..cubicTo(95, 65, 77, 104, 80, 148)
      ..quadraticBezierTo(83, 180, 119, 191)..moveTo(150, 49)
      ..cubicTo(205, 65, 223, 104, 220, 148)
      ..quadraticBezierTo(217, 180, 181, 191);
    canvas.drawPath(inner, white);
    canvas.drawLine(const Offset(95, 215), const Offset(125, 248), white);
    canvas.drawLine(const Offset(205, 215), const Offset(175, 248), white);
    final shift = mood == DonnyMood.searching ? 9 * math.sin(t * math.pi * 2) : 0.0;
    final closed = mood == DonnyMood.sleeping || (mood == DonnyMood.connected && t > .91 && t < .97);
    for (final x in [125.0, 175.0]) {
      final eye = x + shift;
      if (closed) {
        canvas.drawLine(Offset(eye - 10, 136), Offset(eye + 10, 136), white);
      } else {
        canvas.drawLine(Offset(eye, 125), Offset(eye, 147), white);
        if (mood == DonnyMood.done || mood == DonnyMood.updating) {
          final side = x < 150 ? 1 : -1;
          canvas.drawLine(Offset(eye - 13 * side, 111), Offset(eye + 13 * side, 121), white);
        } else {
          canvas.drawLine(Offset(eye - 10, 113), Offset(eye + 10, 113), white);
        }
      }
    }
    void text(String value, Offset at, double fontSize) {
      final painter = TextPainter(text: TextSpan(text: value, style: TextStyle(
        color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr)..layout();
      painter.paint(canvas, at);
    }
    text('DONNY BOY', const Offset(101, 218), 17);
    if (mood == DonnyMood.sleeping) text('ZzzZz', Offset(220, 55 - 20 * t), 22);
    if (mood == DonnyMood.updating) {
      for (var i = 0; i < 8; i++) {
        if (i <= (t * 8).floor()) canvas.drawRect(Rect.fromLTWH(90 + i * 16, 252, 12, 8), Paint()..color = Colors.white);
      }
    }
  }
  @override
  bool shouldRepaint(covariant _DonnyPainter oldDelegate) => oldDelegate.t != t || oldDelegate.mood != mood;
}
