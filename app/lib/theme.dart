import 'package:flutter/material.dart';

const bwBg = Color(0xFF080F1B);
const bwSurface = Color(0xFF101C2D);
const bwGold = Color(0xFFF2B01E);
const bwLime = Color(0xFFDBFF69);
const bwTeal = Color(0xFF56E0DE);
const bwRed = Color(0xFFFF7987);
const bwBlue = Color(0xFF77A8FF);

ThemeData bwDarkTheme() => _arenaTheme(Brightness.dark);
ThemeData bwLightTheme() => _arenaTheme(Brightness.light);

ThemeData _arenaTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final ink = dark ? const Color(0xFFF4F7FC) : const Color(0xFF14243B);
  final muted = dark ? const Color(0xFFA4B5CC) : const Color(0xFF536782);
  final line = dark ? const Color(0xFF283A52) : const Color(0xFFD2DEEE);
  final surface = dark ? bwSurface : Colors.white;
  final background = dark ? bwBg : const Color(0xFFEDF3FA);
  final primary = dark ? bwLime : const Color(0xFF356100);
  final scheme = ColorScheme.fromSeed(seedColor: bwBlue, brightness: brightness).copyWith(
    primary: primary,
    onPrimary: dark ? const Color(0xFF152001) : Colors.white,
    secondary: bwTeal,
    surface: surface,
    onSurface: ink,
    onSurfaceVariant: muted,
    surfaceContainerHighest: dark ? const Color(0xFF192B40) : const Color(0xFFE1EBF6),
    outline: line,
    error: dark ? bwRed : const Color(0xFFB3203A),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  final border = OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: line));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    dividerColor: line,
    appBarTheme: AppBarTheme(backgroundColor: surface, foregroundColor: ink, elevation: 0, scrolledUnderElevation: 0),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: line)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: background,
      border: border,
      enabledBorder: border,
      labelStyle: TextStyle(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 17),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: shape, minimumSize: const Size(0, 48), textStyle: const TextStyle(fontWeight: FontWeight.w700)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: shape, minimumSize: const Size(0, 44), side: BorderSide(color: line)),
    ),
    tabBarTheme: TabBarThemeData(labelColor: primary, indicatorColor: primary, unselectedLabelColor: muted, dividerColor: line),
    floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: primary, foregroundColor: scheme.onPrimary),
  );
}

class ArenaBackdrop extends StatelessWidget {
  const ArenaBackdrop({super.key, required this.child, this.radius = 24});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: Color(0xFF0A1930))),
        Positioned.fill(
          child: Image.asset('assets/arena.jpg', fit: BoxFit.cover, alignment: Alignment.centerRight,
            errorBuilder: (context, error, stack) => const SizedBox.shrink()),
        ),
        const Positioned.fill(
          child: DecoratedBox(decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFA081525), Color(0xCC081525), Color(0x22081525)],
              stops: [0, .47, 1],
            ),
          )),
        ),
        child,
      ],
    ),
  );
}

class BwLogo extends StatelessWidget {
  final double size;
  const BwLogo({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _LogoPainter()));
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final rect = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, w), Radius.circular(w * 0.22));
    canvas.drawRRect(
      rect,
      Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF16324F), Color(0xFF070B11)]).createShader(Rect.fromLTWH(0, 0, w, w)),
    );
    canvas.drawRRect(rect, Paint()..style = PaintingStyle.stroke..strokeWidth = w * 0.025..color = bwGold);
    final bar = Paint()..color = bwGold;
    final bw = w * 0.13;
    final base = w * 0.74;
    for (var i = 0; i < 3; i++) {
      final h = w * (0.18 + 0.13 * i);
      final x = w * 0.2 + i * (bw + w * 0.07);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, base - h, bw, h), Radius.circular(w * 0.02)), bar);
    }
    final arrow = Paint()
      ..color = bwTeal
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.18, w * 0.5), Offset(w * 0.8, w * 0.2), arrow);
    final head = Path()
      ..moveTo(w * 0.82, w * 0.19)
      ..lineTo(w * 0.66, w * 0.2)
      ..moveTo(w * 0.82, w * 0.19)
      ..lineTo(w * 0.77, w * 0.34);
    canvas.drawPath(head, arrow);
    final tp = TextPainter(
      text: TextSpan(text: 'BW', style: TextStyle(color: Colors.white, fontSize: w * 0.16, fontWeight: FontWeight.w900, letterSpacing: w * 0.01)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((w - tp.width) / 2, w * 0.8));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Color tierColor(String tier) {
  switch (tier) {
    case 'or':
      return const Color(0xFFFFC83D);
    case 'argent':
      return const Color(0xFFC9D1D9);
    case 'bronze':
      return const Color(0xFFCD7F32);
  }
  return bwTeal;
}

class MedalChip extends StatelessWidget {
  final String tier;
  final String title;
  final String? subtitle;
  const MedalChip({super.key, required this.tier, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final c = tierColor(tier);
    return Container(
      margin: const EdgeInsets.only(right: 8, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: c.withAlpha(36), borderRadius: BorderRadius.circular(20), border: Border.all(color: c)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(tier == 'special' ? Icons.workspace_premium : Icons.military_tech, color: c, size: 20),
        const SizedBox(width: 6),
        Flexible(child: Text(subtitle == null || subtitle!.isEmpty ? title : '$title · $subtitle', style: TextStyle(color: c, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}
