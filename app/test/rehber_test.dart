import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stok_cari/features/oturum/profil.dart';

import 'yardimci.dart';

Future<SharedPreferences> _bos() {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

void main() {
  for (final (ad, rol, ekran) in [
    ('yönetici telefon', Rol.patron, const Size(412, 915)),
    ('yönetici dar telefon', Rol.patron, const Size(340, 600)),
    ('yönetici masaüstü', Rol.patron, const Size(1280, 800)),
    ('satış', Rol.satis, const Size(412, 915)),
    ('depo', Rol.depo, const Size(412, 915)),
  ]) {
    testWidgets('Tur ilk açılışta baştan sona yürür: $ad', (t) async {
      final tercih = await _bos();
      await uygulamayiAc(t, rol: rol, ekran: ekran, tercihler: tercih);
      expect(find.textContaining('hoş geldiniz'), findsOneWidget);
      await t.tap(find.text('1 dakikada tanıyalım'));
      await t.pumpAndSettle();
      var adim = 0;
      while (find.text('Hazırsınız').evaluate().isEmpty && adim < 15) {
        expect(t.takeException(), isNull, reason: '$adim. adım');
        expect(find.textContaining('${adim + 1} / '), findsOneWidget);
        final dugme = find.text('İleri').evaluate().isEmpty ? find.text('Bitir') : find.text('İleri');
        expect(t.getRect(dugme).bottom, lessThanOrEqualTo(ekran.height), reason: '$adim. adım düğmesi ekranda');
        await t.tap(dugme);
        await t.pumpAndSettle();
        adim++;
      }
      expect(adim, greaterThanOrEqualTo(4));
      expect(find.text('İlk kuruluma geç'), rol.yonetici ? findsOneWidget : findsNothing);

      // Bir daha açılmaz
      await t.pumpWidget(const SizedBox());
      await uygulamayiAc(t, rol: rol, ekran: ekran, tercihler: tercih);
      expect(find.textContaining('hoş geldiniz'), findsNothing);
    });
  }

  testWidgets('Atlanır, menüden yeniden açılır, önceki adıma dönülür', (t) async {
    await uygulamayiAc(t, rol: Rol.patron, tercihler: await _bos());
    await t.tap(find.text('Atla'));
    await t.pumpAndSettle();
    expect(find.textContaining('hoş geldiniz'), findsNothing);
    await t.tap(find.byTooltip('Hesap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kullanım rehberi'));
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    await t.tap(find.text('1 dakikada tanıyalım'));
    await t.pumpAndSettle();
    await t.tap(find.text('İleri'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Önceki adım'));
    await t.pumpAndSettle();
    expect(find.text('Kasanız bir bakışta'), findsOneWidget);
  });

  testWidgets('Sondaki düğme ilk kurulumu açar', (t) async {
    await uygulamayiAc(t, rol: Rol.patron, tercihler: await _bos());
    await t.tap(find.text('1 dakikada tanıyalım'));
    await t.pumpAndSettle();
    while (find.text('Hazırsınız').evaluate().isEmpty) {
      await t.tapAt(const Offset(5, 5)); // boş yere dokunmak da ilerletir
      await t.pumpAndSettle();
    }
    await t.tap(find.text('İlk kuruluma geç'));
    await t.pumpAndSettle();
    expect(find.text('İlk Kurulum'), findsOneWidget);
  });
}
