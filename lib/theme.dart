import 'package:material_ui/material_ui.dart';

const Color kPine = Color(0xFF14532D);
const Color kPineDeep = Color(0xFF0B2E1A);
const Color kBerry = Color(0xFFB3261E);
const Color kGold = Color(0xFFC9A227);
const Color kCream = Color(0xFFFBF6EC);
const Color kInk = Color(0xFF1F2A24);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kPine,
    primary: kPine,
    secondary: kBerry,
    tertiary: kGold,
    surface: kCream,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: kCream,
    appBarTheme: const AppBarTheme(
      backgroundColor: kCream,
      foregroundColor: kInk,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    textTheme: Typography.blackMountainView.apply(
      bodyColor: kInk,
      displayColor: kInk,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
    ),
  );
}
