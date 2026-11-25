import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/kasa/kasa.dart';
import 'package:stok_cari/features/oturum/profil.dart';

import 'yardimci.dart';

void main() {
  group('Yardımcılar', () {
    test('WhatsApp numarası Türkiye biçimine çevrilir', () {
      expect(aranacakNumara('0555 333 33 33'), '05553333333');
      expect(aranacakNumara('+90 (555) 333 33 33'), '+905553333333');
      expect(aranacakNumara('-'), isNull);
      expect(aranacakNumara(null), isNull);
      expect(whatsappNumarasi('0555 333 33 33'), '905553333333');
      expect(whatsappNumarasi('555-333-3333'), '905553333333');
      expect(whatsappNumarasi('+90 (555) 333 33 33'), '905553333333');
      expect(whatsappNumarasi('0212 555 55 55'), isNull); // sabit hat
      expect(whatsappNumarasi(null), isNull);
    });

    test('Hareketlerin bakiyeye etkisi', () {
      final satis = islemHareketi({'tip': 'satis', 'tarih': '2026-10-20T10:00:00Z', 'genel_toplam': 500, 'durum': 'aktif', 'islem_kalemi': []});
      final alis = islemHareketi({'tip': 'alis', 'tarih': '2026-10-20T10:00:00Z', 'genel_toplam': 300, 'durum': 'aktif', 'islem_kalemi': [{}, {}]});
      final tahsilat = kasaHareketi({'tur': 'tahsilat', 'tarih': '2026-10-21T10:00:00Z', 'tutar': 200, 'yontem': 'kart', 'durum': 'aktif'});
      expect((satis.etki, satis.baslik), (500, 'Satış · ürünsüz'));
      expect((alis.etki, alis.baslik), (-300, 'Alış · 2 kalem'));
      expect((tahsilat.etki, tahsilat.baslik), (-200, 'Tahsilat · kart'));
    });
  });

  group('Tahsilat', () {
    testWidgets('Cari detayından gelince müşteri seçili; "Tamamı" borcu doldurur', (tester) async {
      final kasa = SahteKasaDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, kasaDeposu: kasa);
      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahmet Yılmaz'));
      await tester.pumpAndSettle();

      // Cari detayı: bakiye, geciken tutar, hareketler
      expect(find.text('Bize borcu'), findsOneWidget);
      expect(find.text('965,00 ₺'), findsOneWidget);
      expect(find.text('Vadesi geçen: 500,00 ₺'), findsOneWidget);
      expect(find.text('Satış · ürünsüz'), findsOneWidget);
      expect(find.text('−200,00 ₺'), findsOneWidget);

      await tester.tap(find.text('Tahsil Et'));
      await tester.pumpAndSettle();
      expect(find.text('Borcu: 965,00 ₺'), findsOneWidget);

      await tester.tap(find.text('Tamamı · 965,00 ₺'));
      await tester.tap(find.text('Kart'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tahsilatı Kaydet'));
      await tester.pumpAndSettle();

      expect(kasa.kaydedilenler.single, {
        'tur': KasaTur.tahsilat,
        'tutar': 965.0,
        'yontem': KasaYontemi.kart,
        'cari': 'c1',
        'kategori': null,
      });
    });

    testWidgets('Müşteri seçilmeden tahsilat kaydedilmez', (tester) async {
      final kasa = SahteKasaDeposu();
      await uygulamayiAc(tester, rol: Rol.satis, kasaDeposu: kasa);
      await tester.tap(find.text('Tahsilat').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '100');
      await tester.tap(find.text('Tahsilatı Kaydet'));
      await tester.pumpAndSettle();
      expect(find.text('Müşteri seçin'), findsOneWidget);
      expect(kasa.kaydedilenler, isEmpty);
    });
  });

  group('Gider', () {
    testWidgets('Gider türü seçilmeden kaydedilmez, seçilince kaydedilir', (tester) async {
      final kasa = SahteKasaDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, kasaDeposu: kasa);
      await tester.ensureVisible(find.text('Gider'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gider'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '1.500');
      await tester.tap(find.text('Gideri Kaydet'));
      await tester.pumpAndSettle();
      expect(find.text('Gider türünü seçin'), findsOneWidget);

      await tester.tap(find.text('Kira'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gideri Kaydet'));
      await tester.pumpAndSettle();
      expect(kasa.kaydedilenler.single, containsPair('kategori', 'g1'));
      expect(kasa.kaydedilenler.single, containsPair('tutar', 1500.0));
    });
  });

  group('Cari detayı', () {
    testWidgets('Depocu para göremediği için doğrudan kartı görür', (tester) async {
      await uygulamayiAc(tester, rol: Rol.depo);
      await tester.tap(find.text('Tedarikçiler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anadolu Süt Toptan'));
      await tester.pumpAndSettle();
      expect(find.text('Tedarikçi Kartı'), findsOneWidget);
      expect(find.textContaining('₺'), findsNothing);
    });
  });
}
