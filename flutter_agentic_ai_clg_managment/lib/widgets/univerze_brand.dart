import 'package:material_ui/material_ui.dart';

/// A compact vector interpretation of the supplied Univerze mark.
class UniverzeLogoMark extends StatelessWidget {
  const UniverzeLogoMark({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _UniverzeMarkPainter(dark: dark)),
    );
  }
}

class UniverzeBrand extends StatelessWidget {
  const UniverzeBrand({super.key, this.markSize = 40, this.fontSize = 22});

  final double markSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      UniverzeLogoMark(size: markSize),
      SizedBox(width: markSize * .22),
      UniverzeWordmark(fontSize: fontSize),
    ],
  );
}

class UniverzeWordmark extends StatelessWidget {
  const UniverzeWordmark({super.key, this.fontSize = 22});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          letterSpacing: -.7,
        ),
        children: [
          TextSpan(
            text: 'Uni',
            style: TextStyle(
              color: dark ? const Color(0xFFDAE2FF) : const Color(0xFF172D8C),
            ),
          ),
          TextSpan(
            text: 'verze',
            style: TextStyle(
              color: dark ? const Color(0xFF3DE0C9) : const Color(0xFF0AAE9E),
            ),
          ),
        ],
      ),
    );
  }
}

class _UniverzeMarkPainter extends CustomPainter {
  const _UniverzeMarkPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 100;
    canvas.save();
    canvas.scale(scale, scale);

    final u = Path()
      ..moveTo(27, 34)
      ..lineTo(40, 34)
      ..lineTo(40, 61)
      ..cubicTo(40, 73, 60, 73, 60, 61)
      ..lineTo(60, 34)
      ..lineTo(73, 34)
      ..lineTo(73, 62)
      ..cubicTo(73, 84, 27, 84, 27, 62)
      ..close();
    canvas.drawPath(
      u,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1677E8), Color(0xFF3526B7), Color(0xFF08B5A4)],
          stops: [0, .58, 1],
        ).createShader(const Rect.fromLTWH(20, 30, 60, 58)),
    );

    final cap = Path()
      ..moveTo(25, 22)
      ..lineTo(49, 11)
      ..quadraticBezierTo(50, 10.5, 51, 11)
      ..lineTo(75, 22)
      ..lineTo(50, 33)
      ..close();
    canvas.drawPath(
      cap,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF12358E), Color(0xFF3824A8)],
        ).createShader(const Rect.fromLTWH(15, 7, 70, 28))
        ..colorFilter = dark
            ? const ColorFilter.mode(Color(0xFFB8B3FF), BlendMode.srcIn)
            : null,
    );
    final capBand = Path()
      ..moveTo(33, 25)
      ..quadraticBezierTo(50, 32, 67, 25)
      ..lineTo(67, 30)
      ..quadraticBezierTo(50, 36, 33, 30)
      ..close();
    canvas.drawPath(
      capBand,
      Paint()..color = dark ? const Color(0xFF7167D2) : const Color(0xFF262F9D),
    );

    final tassel = Paint()
      ..color = dark ? const Color(0xFFC5C0FF) : const Color(0xFF3225A2)
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(74, 23), const Offset(74, 32), tassel);
    canvas.drawCircle(
      const Offset(74, 34),
      2,
      Paint()..color = dark ? const Color(0xFFC5C0FF) : const Color(0xFF3225A2),
    );

    final orbit = Path()
      ..moveTo(10, 70)
      ..cubicTo(27, 80, 64, 59, 91, 47);
    canvas.drawPath(
      orbit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(
          colors: [Color(0xFF1375E8), Color(0xFF08C3AD)],
        ).createShader(const Rect.fromLTWH(10, 47, 81, 33)),
    );

    final star = Path()
      ..moveTo(91, 33)
      ..lineTo(93, 36)
      ..lineTo(96, 38)
      ..lineTo(93, 40)
      ..lineTo(91, 43)
      ..lineTo(89, 40)
      ..lineTo(86, 38)
      ..lineTo(89, 36)
      ..close();
    canvas.drawPath(star, Paint()..color = const Color(0xFF08B5A4));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _UniverzeMarkPainter oldDelegate) =>
      oldDelegate.dark != dark;
}
