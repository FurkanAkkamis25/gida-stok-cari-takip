import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/core/format.dart';
import 'package:stok_cari/core/tercihler.dart';
import 'package:stok_cari/core/theme.dart';
import 'package:stok_cari/features/cari/cari.dart';
import 'package:stok_cari/features/cari/cari_listesi_ekrani.dart';
import 'package:stok_cari/features/oturum/profil.dart';

import 'yardimci.dart';

double _kontrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
}

void main() {
  tearDown(() => Renk.koyu = false);

  test('Türkçe alfabe sırası', () {
    final l = ['Zeki', 'Çelik', 'İpek', 'Işık', 'Cem', '3 Kardeş', 'Şule', 'Sinan', 'Öz', 'Oya', 'Ümit', 'Uğur']..sort(turkceKarsilastir);
    expect(l, ['3 Kardeş', 'Cem', 'Çelik', 'Işık', 'İpek', 'Oya', 'Öz', 'Sinan', 'Şule', 'Uğur', 'Ümit', 'Zeki']);
  });

  test('Cari sıralaması', () {
    Cari c(String ad, double b, [int? gun]) =>
        Cari(id: ad, tip: CariTip.musteri, ad: ad, bakiye: b, sonIslem: gun == null ? null : DateTime(2026, 11, gun));
    final l = [c('Veli', 10, 5), c('Çetin', -50), c('Cem', 10, 9)];
    List<String> s(CariSirasi x) => carileriSirala(l, x).map((c) => c.ad).toList();
    expect(s(CariSirasi.bakiye), ['Çetin', 'Cem', 'Veli']);
    expect(s(CariSirasi.isim), ['Cem', 'Çetin', 'Veli']);
    expect(s(CariSirasi.sonIslem), ['Cem', 'Veli', 'Çetin']);
  });

  test('Yazılar iki görünümde de okunur (kontrast en az 4,5)', () {
    for (final koyu in [false, true]) {
      Renk.koyu = koyu;
      for (final zemin in [Renk.zemin, Renk.yuzey]) {
        for (final y in [Renk.yazi, Renk.soluk, Renk.ana, Renk.kirmizi, Renk.sari, Renk.mavi, Renk.mor]) {
          expect(_kontrast(y, zemin), greaterThan(4.5), reason: 'koyu=$koyu $y');
        }
      }
      for (final (y, z) in [(Renk.ana, Renk.anaAcik), (Renk.kirmizi, Renk.kirmiziAcik), (Renk.sari, Renk.sariAcik), (Renk.mavi, Renk.maviAcik), (Renk.mor, Renk.morAcik), (Renk.yazi, Renk.sariAcik), (Renk.yazi, Renk.kirmiziAcik), (Renk.yazi, Renk.maviAcik), (Colors.white, Renk.anaZemin), (Colors.white, Renk.kirmiziZemin)]) {
        expect(_kontrast(y, z), greaterThan(4.5), reason: 'koyu=$koyu $y / $z');
      }
    }
  });

  testWidgets('Sağ üstten sıralanır; bakiye göremeyen bakiyeye göre sıralayamaz', (t) async {
    await uygulamayiAc(t, rol: Rol.patron);
    await t.tap(find.text('Cariler').last);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Sırala'));
    await t.pumpAndSettle();
    expect(find.text('Bakiyeye göre'), findsOneWidget);
    await t.tap(find.text('İsme göre (A-Z)'));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('Ahmet Yılmaz')).dy, lessThan(t.getTopLeft(find.text('Köşe Kafe')).dy));
    await t.pumpWidget(const SizedBox());
    await uygulamayiAc(t, rol: Rol.depo);
    await t.tap(find.text('Tedarikçiler').last);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Sırala'));
    await t.pumpAndSettle();
    expect(find.text('Bakiyeye göre'), findsNothing);
    expect(find.text('Son işleme göre'), findsOneWidget);
  });

  testWidgets('Koyu görünüm seçilir; telefon ayarı değişince sepet kaybolmaz', (t) async {
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await uygulamayiAc(t, rol: Rol.patron);
    Color zemin() => Theme.of(t.element(find.byType(Scaffold).last)).scaffoldBackgroundColor;
    expect(zemin(), const Color(0xFFF4F5F1));
    await t.tap(find.byTooltip('Hesap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Görünüm'));
    await t.pumpAndSettle();
    await t.tap(find.text('Koyu'));
    await t.pumpAndSettle();
    expect(zemin(), const Color(0xFF0F1512));
    await t.tap(find.text('Telefonun ayarı'));
    await t.pumpAndSettle();
    expect(zemin(), const Color(0xFFF4F5F1));
    await t.tap(find.text('Tamam'));
    await t.pumpAndSettle();

    await t.tap(find.text('Satış').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Günlük Süt 1 L'));
    await t.pumpAndSettle();
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await t.pumpAndSettle();
    expect(zemin(), const Color(0xFF0F1512));
    expect(find.text('Sepet (1)'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
