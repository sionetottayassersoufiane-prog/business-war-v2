import 'package:flutter/material.dart';

const ink = Color(0xff152b36);
const muted = Color(0xff4c6571);
const background = Color(0xffeef4f5);
const lightStroke = Color(0xffdce8ea);
const teal = Color(0xff006c63);
const mint = Color(0xffa5f0cf);
const nav = Color(0xff102b36);
const heroColor = Color(0xff133740);

ThemeData buildTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: teal,
  ).copyWith(primary: teal, onSurface: ink, surface: Colors.white);
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: background,
    dividerColor: lightStroke,
    textTheme: const TextTheme(
      titleLarge: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.3),
      titleMedium: TextStyle(fontWeight: FontWeight.w700),
      bodyMedium: TextStyle(fontSize: 15),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Color(0xfff8fbfc),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: lightStroke),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        side: const BorderSide(color: lightStroke),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.dark = false});
  final bool dark;
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: dark ? mint : teal,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            Icons.stacked_bar_chart_rounded,
            color: dark ? nav : Colors.white,
            size: 28,
          ),
        ),
        const SizedBox(width: 11),
        Text(
          'Business War',
          style: TextStyle(
            color: dark ? Colors.white : ink,
            fontSize: 19,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        Text(
          '  2.0',
          style: TextStyle(
            color: dark ? mint : teal,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(21),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: lightStroke),
      borderRadius: BorderRadius.circular(17),
    ),
    child: child,
  );
}

class MarketGrid extends CustomPainter {
  const MarketGrid({this.translucent = false});
  final bool translucent;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = Colors.white.withValues(alpha: translucent ? .06 : .09)
      ..strokeWidth = 1;
    for (double x = size.width % 30; x < size.width; x += 30) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), stroke);
    }
    for (double y = 16; y < size.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), stroke);
    }
    const values = [.68, .61, .65, .53, .56, .39, .43, .26, .31, .16];
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(size.width * (.07 + i * .091), size.height * values[i]),
    ];
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      line.lineTo(point.dx, point.dy);
    }
    final fill = Path.from(line)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x4674edbe), Color(0x0074edbe)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = mint.withValues(alpha: translucent ? .36 : .80)
        ..strokeWidth = 2.1
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    canvas.drawCircle(points.last, 5, Paint()..color = mint);
  }

  @override
  bool shouldRepaint(MarketGrid oldDelegate) =>
      translucent != oldDelegate.translucent;
}

String formatNumber(int number) {
  final raw = number.abs().toString();
  final output = StringBuffer(number < 0 ? '−' : '');
  for (var i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) output.write('\u202f');
    output.write(raw[i]);
  }
  return output.toString();
}

String fcfa(int amount) => '${formatNumber(amount)} FCFA';

String roleName(dynamic role) => switch (role) {
  'admin' => 'Super administrateur',
  'professor' => 'Professeur',
  _ => 'Étudiant',
};

String initials(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((part) => part.isNotEmpty)
    .take(2)
    .map((part) => part.characters.first.toUpperCase())
    .join();
