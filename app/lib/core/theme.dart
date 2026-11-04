import 'package:flutter/material.dart';

/// Uygulama renkleri.
abstract final class Renk {
  static const ana = Color(0xFF0E6B52);
  static const anaKoyu = Color(0xFF0A3D30);
  static const anaAcik = Color(0xFFE1F1EB);
  static const kirmizi = Color(0xFFC4321F);
  static const kirmiziAcik = Color(0xFFFCEBE7);
  static const sari = Color(0xFF9A5B00);
  static const sariAcik = Color(0xFFFDF3DC);
  static const mavi = Color(0xFF2563A8);
  static const maviAcik = Color(0xFFE5EFFA);
  static const mor = Color(0xFF6B4BB5);
  static const morAcik = Color(0xFFEEE9F9);
  static const zemin = Color(0xFFF4F5F1);
  static const cizgi = Color(0xFFE4E6E0);
  static const soluk = Color(0xFF6B726C);
  static const yazi = Color(0xFF1B211D);
}

ThemeData uygulamaTemasi() {
  final renkler = ColorScheme.fromSeed(
    seedColor: Renk.ana,
    primary: Renk.ana,
    error: Renk.kirmizi,
    surface: Colors.white,
    onSurface: Renk.yazi,
    outline: Renk.cizgi,
  );
  final yuvarlak14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const dugmeYazisi = TextStyle(fontFamily: 'Manrope', fontSize: 15, fontWeight: FontWeight.w700);

  return ThemeData(
    colorScheme: renkler,
    fontFamily: 'Manrope',
    scaffoldBackgroundColor: Renk.zemin,
    dividerColor: Renk.cizgi,
    appBarTheme: const AppBarTheme(
      backgroundColor: Renk.zemin,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'Manrope', color: Renk.yazi, fontSize: 20, fontWeight: FontWeight.w800),
    ),
    // Kenarlıksız beyaz kartlar: ayrımı açık zemin sağlar
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    // Büyük, kolay dokunulan butonlar
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), textStyle: dugmeYazisi, shape: yuvarlak14),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        textStyle: dugmeYazisi,
        shape: yuvarlak14,
        side: const BorderSide(color: Renk.cizgi),
        backgroundColor: Colors.white,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700), shape: yuvarlak14),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: Renk.ana,
      foregroundColor: Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Renk.cizgi)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Renk.cizgi)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Renk.ana, width: 1.6)),
      disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Renk.cizgi)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: Renk.ana,
      checkmarkColor: Colors.white,
      side: const BorderSide(color: Renk.cizgi),
      shape: const StadiumBorder(),
      labelStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w600, fontSize: 13, color: Renk.yazi),
      secondaryLabelStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700, fontSize: 13, color: Colors.white),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(yuvarlak14),
        side: const WidgetStatePropertyAll(BorderSide(color: Renk.cizgi)),
        backgroundColor: WidgetStateProperty.resolveWith((d) => d.contains(WidgetState.selected) ? Renk.ana : Colors.white),
        foregroundColor: WidgetStateProperty.resolveWith((d) => d.contains(WidgetState.selected) ? Colors.white : Renk.yazi),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700, fontSize: 13)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Renk.anaAcik,
      elevation: 0,
      height: 70,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (d) => TextStyle(
          fontFamily: 'Manrope',
          fontSize: 12,
          fontWeight: d.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
          color: d.contains(WidgetState.selected) ? Renk.ana : Renk.soluk,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (d) => IconThemeData(color: d.contains(WidgetState.selected) ? Renk.ana : Renk.soluk),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
