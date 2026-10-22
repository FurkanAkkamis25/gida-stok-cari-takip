import 'package:flutter/material.dart';

/// Ekran taslaklarındaki (docs/wireframes) renkler.
abstract final class Renk {
  static const ana = Color(0xFF0F766E);
  static const anaAcik = Color(0xFFCCEBE7);
  static const kirmizi = Color(0xFFB42318);
  static const kirmiziAcik = Color(0xFFFDE4E1);
  static const sari = Color(0xFFA15C07);
  static const sariAcik = Color(0xFFFDF0D5);
  static const cizgi = Color(0xFFD4D8DD);
  static const soluk = Color(0xFF6B7280);
}

ThemeData uygulamaTemasi() {
  final renkler = ColorScheme.fromSeed(
    seedColor: Renk.ana,
    primary: Renk.ana,
    error: Renk.kirmizi,
    surface: Colors.white,
  );
  final kenar = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: const BorderSide(color: Renk.cizgi),
  );

  return ThemeData(
    colorScheme: renkler,
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Colors.black87,
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: kenar,
    ),
    // Büyük, kolay dokunulan butonlar
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Renk.anaAcik,
    ),
  );
}
