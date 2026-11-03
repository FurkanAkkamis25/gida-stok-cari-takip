import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/islem/islem.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/stok/stok.dart';
import 'package:stok_cari/features/urun/urun.dart';

import 'yardimci.dart';

void main() {
  group('Parti sırası (FEFO)', () {
    test('SKT\'si en yakın önce, SKT\'siz en sona', () {
      final lotlar = [
        const Lot(id: 'c', urunId: 'u', lotNo: 'SKT yok', kalan: 1),
        Lot(id: 'b', urunId: 'u', lotNo: 'geç', kalan: 1, skt: DateTime(2027, 1, 1)),
        Lot(id: 'a', urunId: 'u', lotNo: 'erken', kalan: 1, skt: DateTime(2026, 11, 10)),
      ]..sort(fefoSirasi);
      expect(lotlar.map((l) => l.lotNo), ['erken', 'geç', 'SKT yok']);
    });

    test('SKT geçmiş parti tanınır', () {
      expect(Lot(id: 'x', urunId: 'u', lotNo: 'x', kalan: 1, skt: DateTime(2020, 1, 1)).sktGecti, isTrue);
      expect(Lot(id: 'y', urunId: 'u', lotNo: 'y', kalan: 1, skt: DateTime.now()).sktGecti, isFalse); // bugün son gün
    });
  });

  group('İade parametresi', () {
    const kalem = IslemKalemi(
      urunId: 'u1', urunAd: 'Süt', birim: Birim.adet, miktar: 13, birimFiyat: 40, iskontoOrani: 10, satirToplam: 468,
    );

    test('Seçilmeyen kalemler gönderilmez; fiyat ve iskonto aslındaki gibi kalır', () {
      final asil = IslemOzeti(id: 'i', tip: 'satis', tarih: DateTime(2026, 11, 1), genelToplam: 468, iptal: false, cariId: 'c1', kalemSayisi: 2);
      final j = iadeJson(asil: asil, iadeMiktarlari: [(kalem, 2), (kalem, 0)], paraIadesi: false, toplam: 72);
      expect(j['tip'], 'satis_iade');
      expect(j['cari_id'], 'c1');
      expect(j['kalemler'], [
        {'urun_id': 'u1', 'miktar': 2.0, 'birim_fiyat': 40.0, 'iskonto_orani': 10.0},
      ]);
      expect(j['odenen_tutar'], 0);
    });

    test('Para iadesinde tutar kasadan ödenir; alış iadesi alis_iade olur', () {
      final asil = IslemOzeti(id: 'i', tip: 'alis', tarih: DateTime(2026, 11, 1), genelToplam: 100, iptal: false, kalemSayisi: 1);
      final j = iadeJson(asil: asil, iadeMiktarlari: [(kalem, 1)], paraIadesi: true, toplam: 36);
      expect((j['tip'], j['odenen_tutar'], j['odeme_yontemi']), ('alis_iade', 36.0, 'nakit'));
      expect(j.containsKey('cari_id'), isFalse);
    });

    test('Ürünsüz veya iptal edilmiş işlem iade edilemez', () {
      expect(IslemOzeti(id: 'i', tip: 'satis', tarih: DateTime(2026), genelToplam: 1, iptal: false).iadeEdilebilir, isFalse);
      expect(IslemOzeti(id: 'i', tip: 'satis', tarih: DateTime(2026), genelToplam: 1, iptal: true, kalemSayisi: 1).iadeEdilebilir, isFalse);
    });
  });

  group('Fire', () {
    testWidgets('SKT\'si geçmiş parti ve "SKT geçti" sebebi otomatik önerilir', (tester) async {
      final stok = SahteStokDeposu();
      await uygulamayiAc(tester, rol: Rol.depo, stokDeposu: stok);
      await tester.tap(find.text('Fire'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'süt');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Günlük Süt 1 L'));
      await tester.pumpAndSettle();

      expect(find.text('SKT geçti 01.01.2020'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Miktar (ad)'), '20');
      await tester.tap(find.text('Fireyi Kaydet'));
      await tester.pumpAndSettle();
      // Seçili eski partide yalnızca 8 adet var
      expect(find.text('Bu partide 8 ad var'), findsOneWidget);
      expect(stok.fireler, isEmpty);

      await tester.enterText(find.widgetWithText(TextField, 'Miktar (ad)'), '8');
      await tester.tap(find.text('Fireyi Kaydet'));
      await tester.pumpAndSettle();
      expect(stok.fireler.single, {'urun': 'u1', 'miktar': 8.0, 'neden': FireNeden.sktGecti, 'lot': 'l1'});
    });
  });

  group('Sayım', () {
    testWidgets('Sayım başlatılır, ürün sayılır, fark gösterilir ve tamamlanır', (tester) async {
      final stok = SahteStokDeposu();
      await uygulamayiAc(tester, rol: Rol.depo, stokDeposu: stok);
      await tester.tap(find.text('Sayım'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sayım Başlat'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'pirinç');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pirinç 1 kg'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Sayılan (ad)'), '6');
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();

      // Sistemde 4, sayılan 6 -> +2
      expect(find.text('+2 ad'), findsOneWidget);
      await tester.tap(find.text('Sayımı Tamamla (1 ürün)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 üründe fark var'), findsOneWidget);
      await tester.tap(find.text('Tamamla'));
      await tester.pumpAndSettle();
      expect(stok.sayilanlar, {'u3': 6.0});
      expect(stok.tamamlandi, isTrue);
    });
  });

  group('İşlem geçmişi, iade ve iptal', () {
    testWidgets('Satıştan kısmi iade alınır; yönetici işlemi iptal edebilir', (tester) async {
      final islem = SahteIslemDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, islemDeposu: islem);
      await tester.tap(find.byTooltip('İşlem geçmişi'));
      await tester.pumpAndSettle();
      expect(find.text('Alış (iptal) · perakende'), findsOneWidget);

      await tester.tap(find.text('Satış · Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      expect(find.text('13 ad × 40,00 ₺'), findsOneWidget);

      await tester.tap(find.text('Müşteriden İade Al'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Artır'));
      await tester.tap(find.byTooltip('Artır'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('İadeyi Kaydet · 80,00 ₺'));
      await tester.pumpAndSettle();
      final iade = islem.kaydedilenler.single;
      expect((iade['tip'], iade['odenen_tutar']), ('satis_iade', 0));

      await tester.tap(find.text('İşlemi İptal Et'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('İptal Et'));
      await tester.pumpAndSettle();
      expect(find.text('Neden yazın'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'yanlış müşteri');
      await tester.tap(find.text('İptal Et'));
      await tester.pumpAndSettle();
      expect(islem.iptalEdilenler.single, ('i1', 'yanlış müşteri'));
    });

    testWidgets('Satış elemanı iptal butonunu görmez', (tester) async {
      await uygulamayiAc(tester, rol: Rol.satis);
      await tester.tap(find.byTooltip('İşlem geçmişi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Satış · Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      expect(find.text('Müşteriden İade Al'), findsOneWidget);
      expect(find.text('İşlemi İptal Et'), findsNothing);
    });
  });
}
