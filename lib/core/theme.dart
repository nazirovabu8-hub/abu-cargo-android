import 'package:material_ui/material_ui.dart';

/// Colors from the Abu Cargo design (abu-cargo-project.zip, 2026-11-19).
class Brand {
  static const blue = Color(0xFF1F6E9E); // header / accent
  static const blueDark = Color(0xFF0F3F63);
  static const blueSoft = Color(0xFFCDE5F8); // add button, nav indicator
  static const bg = Color(0xFFF4F6FA);
  static const text = Color(0xFF1B2430);
  static const textMuted = Color(0xFF5B6573);
  static const textSoft = Color(0xFF4A5462);
  static const headerSub = Color(0xFFE3EEF6);
  static const tile = Color(0xFFE4E8EE);
  static const line = Color(0xFFD5DAE1);
  static const navBg = Color(0xFFECEFF4);

  static const green = Color(0xFF1E7B45);
  static const orange = Color(0xFFC2570C);
  static const orangeText = Color(0xFF8A3F06);
  static const orangeBg = Color(0xFFFDEBD7);
  static const orangeHalo = Color(0xFFFBD9B5);
  static const chinaText = Color(0xFF134B7A);
  static const chinaBg = Color(0xFFDCEBF7);
  static const red = Color(0xFFC62828);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Brand.blue, primary: Brand.blue, surface: Colors.white);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: Brand.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: Brand.blue,
      foregroundColor: Colors.white,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: Colors.white),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 1,
      shadowColor: const Color(0x14141E32),
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Brand.navBg,
      indicatorColor: Brand.blueSoft,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
          color: s.contains(WidgetState.selected) ? Brand.text : Brand.textSoft,
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: Brand.blueSoft,
      foregroundColor: Brand.blueDark,
      extendedTextStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      filled: true,
      fillColor: Colors.white,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      ),
    ),
  );
}
