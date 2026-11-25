import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/kasa/kasa.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/personel/personel.dart';
import 'package:stok_cari/features/rapor/rapor_detay.dart';
import 'package:stok_cari/features/rapor/rapor_detay_ekrani.dart';
import 'package:stok_cari/features/stok/stok.dart';
import 'package:stok_cari/features/urun/urun.dart';

import 'yardimci.dart';

void main() {
  group('Personel hesabı', () {
    PersonelOdemesi o(OdemeTuru t, double tutar, int ay, {bool iptal = false}) => PersonelOdemesi(
        id: '$t$tutar', personelId: 'p', tarih: DateTime(2026, ay, 5), donem: DateTime(2026, ay), tur: t, tutar: tutar, yontem: KasaYontemi.nakit, iptal: iptal);
    final p = Personel(
      ad: 'Ali',
      iseGiris: DateTime(2026, 3, 15),
      maaslar: [MaasKaydi(DateTime(2026, 7), 40000), MaasKaydi(DateTime(2026, 1), 30000)],
      odemeler: [o(OdemeTuru.avans, 5000, 6), o(OdemeTuru.maas, 20000, 6), o(OdemeTuru.prim, 1000, 6), o(OdemeTuru.avans, 9000, 6, iptal: true), o(OdemeTuru.avans, 45000, 7)],
    );

    test('Zam önceki ayı değiştirmez; işe girişten önce maaş yoktur', () {
      expect(p.maas(DateTime(2026, 2)), 0);
      expect(p.maas(DateTime(2026, 3, 20)), 30000);
      expect(p.maas(DateTime(2026, 6, 30)), 30000);
      expect(p.maas(DateTime(2026, 7)), 40000);
      expect(p.maas(DateTime(2027)), 40000);
    });

    test('Avans düşülür, prim düşülmez, iptal sayılmaz; fazla ödeme eksi kalır', () {
      expect(p.kalan(DateTime(2026, 6)), 5000);
      expect(p.prim(DateTime(2026, 6)), 1000);
      expect(p.kalan(DateTime(2026, 7)), -5000);
    });
  });

  test('Rapor içerikleri', () {
    final v = vadeIcerigi([
      VadeSatiri(cariId: 'a', cariAd: 'A', alacak: true, vade: DateTime(2026, 11, 24), tutar: 100),
      VadeSatiri(cariId: 'b', cariAd: 'B', alacak: false, vade: DateTime(2026, 11, 25), tutar: 50),
      VadeSatiri(cariId: 'c', cariAd: 'C', alacak: true, vade: DateTime(2026, 12, 2), tutar: 1),
      VadeSatiri(cariId: 'd', cariAd: 'D', alacak: true, vade: DateTime(2026, 12, 3), tutar: 1),
    ], DateTime(2026, 11, 25, 15));
    expect(v.bolumler.map((b) => b.satirlar.length), [1, 2, 1]); // bugünkü vade gecikmiş değildir
    final k = kdvIcerigi(const KdvOzeti(satirlar: [KdvSatiri(oran: 10, satisMatrah: 200, satisKdv: 20, alisMatrah: 500, alisKdv: 50)], urunsuzSatis: 100));
    expect(k.ozet.last, ('Devreden', '30,00 ₺'));
    expect(k.not, contains('100,00 ₺ satış hesapta yok'));
    expect(borcIcerigi(ornekCariler).ozet.first, ('Alacak', '965,00 ₺'));
  });

  test('Aynı andaki fire satırları tek kayıttır', () {
    Map<String, dynamic> h(String id, num m, String t, {String? geri}) =>
        {'id': id, 'urun_id': 'u', 'miktar': m, 'fire_nedeni': 'bozuldu', 'tarih': t, 'geri_alindi': geri, 'urun': {'ad': 'Süt', 'birim': 'adet'}};
    final l = FireKaydi.grupla([h('1', -2, '2026-11-20T08:00:00Z'), h('2', -3, '2026-11-20T08:00:00Z'), h('3', -1, '2026-11-19T08:00:00Z', geri: 'x')]);
    expect(l.map((f) => (f.miktar, f.geriAlindi)), [(5.0, false), (1.0, true)]);
  });

  Future<void> satisYap(WidgetTester t) async {
    await t.tap(find.text('Satış').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Günlük Süt 1 L'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Devam ·'));
    await t.pumpAndSettle();
    await t.tap(find.text('Satışı Kaydet'));
    await t.pumpAndSettle();
  }

  testWidgets('Satış, sayfa kapandıktan sonra da geri alınır; yetkisizde düğme çıkmaz', (t) async {
    final d = SahteIslemDeposu();
    await uygulamayiAc(t, rol: Rol.patron, islemDeposu: d);
    await satisYap(t);
    expect(find.text('Hızlı işlemler'), findsOneWidget);
    await t.tap(find.text('GERİ AL'));
    await t.pumpAndSettle();
    expect(d.iptalEdilenler.single.$1, 'i1');
    expect(find.text('Geri alındı'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await uygulamayiAc(t, rol: Rol.satis);
    await satisYap(t);
    expect(find.textContaining('Satış kaydedildi'), findsOneWidget);
    expect(find.text('GERİ AL'), findsNothing);
  });

  testWidgets('Geri al bildirimi kendiliğinden kapanır', (t) async {
    await uygulamayiAc(t, rol: Rol.patron);
    await satisYap(t);
    await t.pump(const Duration(seconds: 9));
    await t.pumpAndSettle();
    expect(find.text('GERİ AL'), findsNothing);
  });

  testWidgets('Fire ve sayım geri alınır', (t) async {
    final d = SahteStokDeposu()
      ..fireKayitlari = [FireKaydi(id: 'f1', urunId: 'u1', urunAd: 'Süt', birim: Birim.adet, miktar: 3, neden: FireNeden.bozuldu, tarih: DateTime(2026, 11, 20))]
      ..sayimKayitlari = [GecmisSayim(id: 's9', tarih: DateTime(2026, 11, 20), urunSayisi: 4)];
    await uygulamayiAc(t, rol: Rol.patron, stokDeposu: d, ekran: const Size(412, 1400));
    await t.tap(find.text('Fire').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Geri al'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Geri al'));
    await t.pumpAndSettle();
    expect(d.geriAlinanFireler, ['f1']);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.text('Sayım').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Son sayımı geri al (4 ürün)'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Geri al'));
    await t.pumpAndSettle();
    expect(d.geriAlinanSayimlar, ['s9']);
  });

  testWidgets('Kaydedilmemiş ürün formundan çıkarken sorulur, boş formda sorulmaz', (t) async {
    await uygulamayiAc(t, rol: Rol.patron);
    await t.tap(find.text('Ürünler').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Ürün Ekle'));
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Yeni Ürün'), findsNothing);
    await t.tap(find.text('Ürün Ekle'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'Bal');
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Sayfadan çıkılsın mı?'), findsOneWidget);
    await t.tap(find.text('Devam et'));
    await t.pumpAndSettle();
    expect(find.text('Yeni Ürün'), findsOneWidget);
  });

  testWidgets('Maaş değiştirilir ve geri alınır; ödeme kalanla dolu gelir', (t) async {
    final d = SahtePersonelDeposu();
    await uygulamayiAc(t, rol: Rol.patron, personelDeposu: d);
    await t.tap(find.byTooltip('Hesap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Personel ve maaş'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ali Usta'));
    await t.pumpAndSettle();
    await t.tap(find.text('Maaşı Değiştir'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Maaş (₺)'), '35.000');
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(d.maaslar.single.$3, 35000);
    await t.tap(find.text('GERİ AL'));
    await t.pumpAndSettle();
    expect(d.silinenMaaslar, hasLength(1)); // o ay ilk kez yazılmıştı
    await t.tap(find.text('Ödeme Yap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Öde'));
    await t.pumpAndSettle();
    expect(d.odemeler.single, (OdemeTuru.maas, 30000.0));
  });

  testWidgets('Personel yetkisi olmayan maaşları göremez', (t) async {
    await uygulamayiAc(t, rol: Rol.satis);
    await t.tap(find.byTooltip('Hesap'));
    await t.pumpAndSettle();
    expect(find.text('Personel ve maaş'), findsNothing);
  });

  for (final ekran in [const Size(412, 915), const Size(340, 640), const Size(1280, 800)]) {
    testWidgets('Tüm raporlar açılır: ${ekran.width.toInt()}', (t) async {
      await uygulamayiAc(t, rol: Rol.patron, ekran: ekran);
      await t.tap(find.text('Raporlar').last);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      for (final r in RaporTuru.values) {
        await t.ensureVisible(find.text(r.baslik).first);
        await t.pumpAndSettle();
        await t.tap(find.text(r.baslik).first);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: r.baslik);
        expect(find.byTooltip('PDF olarak paylaş'), findsOneWidget, reason: r.baslik);
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
      }
    });
  }

  testWidgets('Rapor PDF üretilir', (t) async {
    final pdf = await t.runAsync(() => raporDetayPdf(
        firmaAd: 'F', baslik: 'KDV', altBaslik: 'x', icerik: borcIcerigi(ornekCariler), olusturma: DateTime(2026)));
    expect(pdf!.length, greaterThan(1000));
  });
}
