import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cihazda saklanan tercihler. main içinde verilir; testlerde null'dır, seçimler bellekte kalır.
final tercihDeposuProvider = Provider<SharedPreferences?>((_) => null);

final temaProvider = NotifierProvider<TemaSecimi, ThemeMode>(TemaSecimi.new);

/// Açık / koyu görünüm; varsayılan telefonun ayarıdır
class TemaSecimi extends Notifier<ThemeMode> {
  static const _anahtar = 'tema';

  @override
  ThemeMode build() =>
      ThemeMode.values.asNameMap()[ref.watch(tercihDeposuProvider)?.getString(_anahtar)] ?? ThemeMode.system;

  void sec(ThemeMode m) {
    state = m;
    ref.read(tercihDeposuProvider)?.setString(_anahtar, m.name);
  }
}

enum CariSirasi {
  bakiye('Bakiyeye göre'),
  isim('İsme göre (A-Z)'),
  sonIslem('Son işleme göre');

  const CariSirasi(this.etiket);
  final String etiket;
}

final cariSirasiProvider = NotifierProvider<CariSirasiSecimi, CariSirasi>(CariSirasiSecimi.new);

class CariSirasiSecimi extends Notifier<CariSirasi> {
  static const _anahtar = 'cari_sirasi';

  @override
  CariSirasi build() =>
      CariSirasi.values.asNameMap()[ref.watch(tercihDeposuProvider)?.getString(_anahtar)] ?? CariSirasi.bakiye;

  void sec(CariSirasi s) {
    state = s;
    ref.read(tercihDeposuProvider)?.setString(_anahtar, s.name);
  }
}

final gizliUyariProvider = NotifierProvider<GizliUyari, String>(GizliUyari.new);

/// Ana sayfadaki uyarı satırı gün boyu gizlenebilir. Ertesi gün veya gizlendiğinden
/// beri yeni uyarı eklendiyse yeniden görünür.
class GizliUyari extends Notifier<String> {
  static const _anahtar = 'gizli_uyari';

  @override
  String build() => ref.watch(tercihDeposuProvider)?.getString(_anahtar) ?? '';

  static String _gun(DateTime t) => '${t.year}-${t.month}-${t.day}';

  bool gizli(List<int> sayilar, DateTime simdi) {
    final p = state.split('|');
    if (p.length != sayilar.length + 1 || p.first != _gun(simdi)) return false;
    for (var i = 0; i < sayilar.length; i++) {
      if (sayilar[i] > (int.tryParse(p[i + 1]) ?? 0)) return false;
    }
    return true;
  }

  void gizle(List<int> sayilar, DateTime simdi) {
    state = [_gun(simdi), ...sayilar].join('|');
    ref.read(tercihDeposuProvider)?.setString(_anahtar, state);
  }
}
