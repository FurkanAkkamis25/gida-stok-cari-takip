import 'package:flutter/material.dart';

import '../shared/masaustu.dart';

/// Uygulama renkleri. [koyu] görünüme göre değişir; görünüm değişince ekranın
/// yeniden çizilmesini StokCariApp sağlar.
abstract final class Renk {
  static bool koyu = false;

  static Color _sec(int acik, int koyuRenk) => Color(koyu ? koyuRenk : acik);

  /// Yazı ve simgelerde vurgu rengi
  static Color get ana => _sec(0xFF0E6B52, 0xFF3CCB9F);

  /// Üzerine beyaz yazılan dolgular; iki görünümde de koyudur
  static const anaZemin = Color(0xFF0E6B52);
  static const kirmiziZemin = Color(0xFFC4321F);
  static const anaKoyu = Color(0xFF0A3D30);

  static Color get anaAcik => _sec(0xFFE1F1EB, 0xFF143A2F);
  static Color get kirmizi => _sec(0xFFC4321F, 0xFFF58E7F);
  static Color get kirmiziAcik => _sec(0xFFFCEBE7, 0xFF401E19);
  static Color get sari => _sec(0xFF9A5B00, 0xFFE8B75F);
  static Color get sariAcik => _sec(0xFFFDF3DC, 0xFF382C14);
  static Color get mavi => _sec(0xFF2563A8, 0xFF86B7F2);
  static Color get maviAcik => _sec(0xFFE5EFFA, 0xFF182C43);
  static Color get mor => _sec(0xFF6B4BB5, 0xFFB9A4F3);
  static Color get morAcik => _sec(0xFFEEE9F9, 0xFF2A2245);
  static Color get zemin => _sec(0xFFF4F5F1, 0xFF0F1512);

  /// Kart, alan, menü zemini
  static Color get yuzey => _sec(0xFFFFFFFF, 0xFF1A231F);
  static Color get tabloBasligi => _sec(0xFFFAFBF8, 0xFF212C27);
  static Color get cizgi => _sec(0xFFE4E6E0, 0xFF303B35);
  static Color get soluk => _sec(0xFF6B726C, 0xFF9DA9A2);
  static Color get yazi => _sec(0xFF1B211D, 0xFFE8EDEA);
}

ThemeData uygulamaTemasi() {
  final renkler = ColorScheme.fromSeed(
    seedColor: Renk.anaZemin,
    brightness: Renk.koyu ? Brightness.dark : Brightness.light,
    primary: Renk.ana,
    onPrimary: Renk.koyu ? const Color(0xFF06281D) : Colors.white,
    error: Renk.kirmizi,
    surface: Renk.yuzey,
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
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {for (final p in TargetPlatform.values) p: const UyarlanirGecis()},
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Renk.zemin,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'Manrope', color: Renk.yazi, fontSize: 20, fontWeight: FontWeight.w800),
    ),
    // Kenarlıksız beyaz kartlar: ayrımı açık zemin sağlar
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Renk.yuzey,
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
        side: BorderSide(color: Renk.cizgi),
        backgroundColor: Renk.yuzey,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700), shape: yuvarlak14),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: Renk.anaZemin,
      foregroundColor: Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Renk.yuzey,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Renk.cizgi)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Renk.cizgi)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Renk.ana, width: 1.6)),
      disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Renk.cizgi)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Renk.yuzey,
      selectedColor: Renk.anaZemin,
      checkmarkColor: Colors.white,
      side: BorderSide(color: Renk.cizgi),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w600, fontSize: 13, color: Renk.yazi),
      secondaryLabelStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700, fontSize: 13, color: Colors.white),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(yuvarlak14),
        side: WidgetStatePropertyAll(BorderSide(color: Renk.cizgi)),
        backgroundColor: WidgetStateProperty.resolveWith((d) => d.contains(WidgetState.selected) ? Renk.anaZemin : Renk.yuzey),
        foregroundColor: WidgetStateProperty.resolveWith((d) => d.contains(WidgetState.selected) ? Colors.white : Renk.yazi),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700, fontSize: 13)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Renk.yuzey,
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
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Renk.yuzey,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Renk.yuzey,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Renk.yuzey,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
