import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/islem/barkod.dart';
import 'package:stok_cari/features/islem/islem.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/urun/urun.dart';

import 'yardimci.dart';

void main() {
  group('Barkod çözümleme', () {
    test('Adet ve koli barkodu', () {
      expect(barkodCoz('8690000000011', ornekBarkodlar)!.miktar, 1);
      final koli = barkodCoz(' 8690000000028 ', ornekBarkodlar)!;
      expect((koli.urunId, koli.miktar), ('u1', 12));
    });

    test('Terazi barkodu ağırlığı kg olarak verir', () {
      // 27 00012 01250 7 -> ürün kodu 2700012, 1250 gram
      final s = barkodCoz('2700012012507', ornekBarkodlar)!;
      expect((s.urunId, s.miktar), ('u2', 1.25));
    });

    test('Tanınmayan barkod null döner', () {
      expect(barkodCoz('8691234567890', ornekBarkodlar), isNull);
      expect(barkodCoz('2799999012507', ornekBarkodlar), isNull);
    });
  });

  group('Sepet', () {
    const sut = Urun(id: 'u1', ad: 'Süt', satisFiyati: 40);

    test('Aynı ürün eklenince miktar artar', () {
      var sepet = sepeteEkle(const [], sut, 1, 40);
      sepet = sepeteEkle(sepet, sut, 12, 40);
      expect(sepet.length, 1);
      expect(sepet.single.miktar, 13);
      expect(sepetToplami(sepet), 520);
    });

    test('Satır iskontosu kuruşa yuvarlanır', () {
      const k = SepetKalemi(urun: sut, miktar: 3, birimFiyat: 33.33, iskontoOrani: 10);
      expect(k.satirToplam, 89.99); // 99,99 × 0,9 = 89,991
    });

    test('Ürünsüz veresiye işlemi doğru parametreyle gönderilir', () {
      final j = islemJson(
        tip: IslemTip.satis,
        sepet: const [],
        urunsuzTutar: 500,
        cariId: 'c1',
        yontem: OdemeYontemi.veresiye,
        odenen: 0,
        vade: DateTime(2026, 11, 8),
        iskontoTutar: 0,
        aciklama: '',
      );
      expect(j['tutar'], 500);
      expect(j['kalemler'], isEmpty);
      expect(j['vade_tarihi'], '2026-11-08');
      expect(j.containsKey('odeme_yontemi'), isFalse);
      expect(j.containsKey('aciklama'), isFalse);
    });
  });

  group('Satış ekranı', () {
    testWidgets('Listeden ve barkodla ürün eklenir, veresiye müşteri seçilerek kaydedilir', (tester) async {
      final depo = SahteIslemDeposu();
      await uygulamayiAc(tester, rol: Rol.satis, islemDeposu: depo);
      await tester.tap(find.text('Satış').last); // hızlı işlem butonu (özet kartında da 'Satış' yazar)
      await tester.pumpAndSettle();

      // Listeden ekle
      await tester.tap(find.text('Günlük Süt 1 L'));
      await tester.pumpAndSettle();
      // Elle koli barkodu yaz
      await tester.enterText(find.byType(TextField), '8690000000028');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Devam · 520,00 ₺'), findsOneWidget);

      await tester.tap(find.text('Devam · 520,00 ₺'));
      await tester.pumpAndSettle();
      expect(find.text('520,00 ₺'), findsOneWidget);

      // Müşterisiz veresiye engellenir
      await tester.tap(find.text('Veresiye'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Veresiye için müşteri seçin'), findsOneWidget);

      await tester.tap(find.text('Perakende satış'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      expect(find.text('Kalan 520,00 ₺ müşterinin borcuna yazılacak'), findsOneWidget);

      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();

      final islem = depo.kaydedilenler.single;
      expect(islem['tip'], 'satis');
      expect(islem['cari_id'], 'c1');
      expect(islem['odenen_tutar'], 0);
      expect((islem['kalemler'] as List).single, containsPair('miktar', 13.0));
    });

    testWidgets('Tanınmayan barkodda seçenekler sunulur', (tester) async {
      await uygulamayiAc(tester, rol: Rol.satis);
      await tester.tap(find.text('Satış').last); // hızlı işlem butonu (özet kartında da 'Satış' yazar)
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '8691234567890');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(find.text('Barkod mevcut değil, lütfen ekleyin'), findsOneWidget);
      expect(find.text('Yeni ürün olarak ekle'), findsOneWidget);
      expect(find.text('Mevcut bir ürüne bağla'), findsOneWidget);
    });

    testWidgets('Hatalı yazılan barkod eklenmeye çalışılmaz', (tester) async {
      await uygulamayiAc(tester, rol: Rol.satis);
      await tester.tap(find.text('Satış').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '8691234567891');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.textContaining('Barkod bulunamadı'), findsOneWidget);
      expect(find.text('Yeni ürün olarak ekle'), findsNothing);
    });

    testWidgets('Fire ekranında kayıtlı olmayan barkod için ekleme sunulur', (tester) async {
      await uygulamayiAc(tester, rol: Rol.depo);
      await tester.ensureVisible(find.text('Fire').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fire').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '8691234567890');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Barkod mevcut değil, lütfen ekleyin'), findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
    });

    test('Barkod kontrol rakamı', () {
      for (final k in ['8691234567890', '96385074', '036000291452', 'RAF-12', '2700012', '123456']) {
        expect(barkodGecerli(k), isTrue, reason: k);
      }
      for (final k in ['8691234567891', '96385075', '', ' ']) {
        expect(barkodGecerli(k), isFalse, reason: k);
      }
    });

    testWidgets('Tutar girerek satış perakende başlar; müşteri seçilince veresiye, kaldırılınca nakit olur', (tester) async {
      final depo = SahteIslemDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, islemDeposu: depo);
      await tester.tap(find.text('Satış').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ürün seçmeden devam: sadece tutar gir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Tutar (₺)'), '150');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perakende satış'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      expect(find.text('Kalan 150,00 ₺ müşterinin borcuna yazılacak'), findsOneWidget);
      await tester.tap(find.byTooltip('Seçimi kaldır'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();
      expect(depo.kaydedilenler.single, allOf(containsPair('odenen_tutar', 150.0), isNot(containsPair('cari_id', 'c1'))));
    });

    testWidgets('Sadece tutar girilerek ürünsüz satış yapılır; perakendede eksik ödeme engellenir', (tester) async {
      final depo = SahteIslemDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, islemDeposu: depo);
      await tester.tap(find.text('Satış').last); // hızlı işlem butonu (özet kartında da 'Satış' yazar)
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ürün seçmeden devam: sadece tutar gir'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Tutar (₺)'), '150');
      await tester.tap(find.text('Nakit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Alınan tutar (₺)'), '100');
      await tester.pumpAndSettle();
      expect(find.textContaining('tutarın tamamı alınmalı'), findsOneWidget);

      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();
      expect(depo.kaydedilenler, isEmpty);

      await tester.enterText(find.widgetWithText(TextField, 'Alınan tutar (₺)'), '150');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();
      expect(depo.kaydedilenler.single, allOf(containsPair('tutar', 150.0), containsPair('odenen_tutar', 150.0)));
    });
  });

  group('İnternet kesintisi', () {
    testWidgets('Kayıt başarısız olursa girilenler kaybolmaz, bağlantı gelince tekrar kaydedilir', (tester) async {
      final depo = SahteIslemDeposu()..hata = TimeoutException('bağlantı yok');
      await uygulamayiAc(tester, rol: Rol.patron, islemDeposu: depo);
      await tester.tap(find.text('Satış'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Günlük Süt 1 L'));
      await tester.tap(find.text('Günlük Süt 1 L'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Devam · 80,00 ₺'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();
      expect(find.text('İnternet bağlantınızı kontrol edin.'), findsOneWidget);
      // Ekran ve bilgiler yerinde
      expect(find.text('80,00 ₺'), findsOneWidget);
      expect(depo.kaydedilenler, isEmpty);

      depo.hata = null; // bağlantı geri geldi
      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();
      expect((depo.kaydedilenler.single['kalemler'] as List).single, containsPair('miktar', 2.0));
    });
  });

  group('Alış ekranı', () {
    testWidgets('Depocu miktar, fiyat ve SKT girerek mal kabul eder', (tester) async {
      final depo = SahteIslemDeposu();
      await uygulamayiAc(tester, rol: Rol.depo, islemDeposu: depo);
      await tester.tap(find.text('Mal Geldi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Günlük Süt 1 L'));
      await tester.pumpAndSettle();

      // Alışta kalem penceresi her zaman açılır
      await tester.enterText(find.widgetWithText(TextFormField, 'Miktar (ad)'), '24');
      await tester.enterText(find.widgetWithText(TextFormField, 'Birim fiyat (₺)'), '30');
      await tester.tap(find.text('+7 gün'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tamam'));
      await tester.pumpAndSettle();
      // Sepet satırı: miktar × fiyat ve girilen SKT
      expect(find.textContaining(RegExp(r'24 ad × 30,00 ₺ · SKT \d'), findRichText: true), findsOneWidget);
      expect(find.text('Devam · 720,00 ₺'), findsOneWidget);

      await tester.tap(find.text('Devam · 720,00 ₺'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alışı Kaydet'));
      await tester.pumpAndSettle();

      final islem = depo.kaydedilenler.single;
      expect(islem['tip'], 'alis');
      expect(islem['odenen_tutar'], 720);
      expect(islem['odeme_yontemi'], 'nakit');
      final kalem = (islem['kalemler'] as List).single as Map;
      expect(kalem['skt'], isNotNull);
      expect(kalem['birim_fiyat'], 30);
    });
  });
}
