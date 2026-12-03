import 'package:flutter/material.dart';

abstract final class Palette {
  static const background = Color(0xFFF7F5EF);
  static const surface = Color(0xFFFFFEFB);
  static const ink = Color(0xFF192A27);
  static const muted = Color(0xFF56655F);
  static const line = Color(0xFFE2E3D8);
  static const petrol = Color(0xFF153F42);
  static const green = Color(0xFFE3ECE3);
  static const cream = Color(0xFFF2E7D5);
  static const apricot = Color(0xFFEABC85);
  static const error = Color(0xFF9D392B);
}

ThemeData appTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: Palette.petrol,
    primary: Palette.petrol,
    onPrimary: Colors.white,
    surface: Palette.surface,
    onSurface: Palette.ink,
    error: Palette.error,
  );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: Palette.background,
    useMaterial3: true,
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.background,
      foregroundColor: Palette.ink,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        side: const BorderSide(color: Palette.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.child, this.maxWidth = 560});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color = Palette.surface,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Palette.line),
    ),
    child: child,
  );
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: Palette.petrol,
      borderRadius: BorderRadius.circular(13),
    ),
    child: const Icon(
      Icons.document_scanner_outlined,
      color: Palette.apricot,
      size: 22,
    ),
  );
}
