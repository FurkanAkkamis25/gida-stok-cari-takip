import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/core/hata.dart';
import 'package:stok_cari/features/ana_sayfa/hizli_islemler.dart';
import 'package:stok_cari/features/islem/islem.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/urun/urun.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'yardimci.dart';

Rol _rol(Set<Yetki> y) => Rol.ozel(id: 'r1', etiket: 'Garson', yetkiler: y);

void main() {
  test('Hata mesajındaki sayılar Türkçe okunur', () {
    expect(sayilariDuzelt('Yetersiz stok (mevcut: 5.000, istenen: 12.0)'), 'Yetersiz stok (mevcut: 5, istenen: 12)');
    expect(sayilariDuzelt('mevcut: 2.500 kg.'), 'mevcut: 2,5 kg.');
    expect(sayilariDuzelt('kalan: 6.000)'), 'kalan: 6)');
    expect(sayilariDuzelt('SKT 31.12.2027 geçti'), 'SKT 31.12.2027 geçti');
    expect(sayilariDuzelt('Süt 1 L: yetersiz stok (mevcut: 5, istenen: 12)'), 'Süt 1 L: yetersiz stok (mevcut: 5, istenen: 12)');
    expect(hataMesaji(const PostgrestException(message: 'mevcut: 5.000', code: 'P0001')), 'mevcut: 5');
  });

  test('Sepet stoğu aşınca uyarılır; aynı ürünün kalemleri toplanır, üretilen ürün sayılmaz', () {
    const sut = Urun(id: 'a', ad: 'Süt', stok: 5), pasta = Urun(id: 'b', ad: 'Pasta', tur: UrunTur.uretim);
    SepetKalemi k(Urun u, double m) => SepetKalemi(urun: u, miktar: m, birimFiyat: 1);
    expect(stokUyarilari([k(sut, 5), k(pasta, 9)]), isEmpty);
    expect(stokUyarilari([k(sut, 5), k(sut, 7)]), ['Süt: stokta 5 ad var, sepette 12 ad']);
  });

  test('Yetkiye göre hızlı işlemler; bilinmeyen rolün yetkisi yoktur', () {
    List<String> adlar(Rol r) => hizliIslemler(r).map((i) => i.$1).toList();
    expect(adlar(_rol({Yetki.satis})), ['Satış']);
    expect(adlar(_rol({Yetki.rapor})), isEmpty);
    expect(adlar(_rol({Yetki.kasa, Yetki.depo})), containsAll(['Ödeme', 'Fire', 'Gider']));
    expect(Rol.oku('ozel', rolId: 'yok').yetkiler, isEmpty);
    expect(Rol.oku('yeni_bir_rol').yonetici, isFalse);
  });

  testWidgets('Her yetki birleşimi telefonda ve masaüstünde hatasız açılır', (t) async {
    for (final ekran in [const Size(412, 915), const Size(1280, 800)]) {
      for (final y in [<Yetki>{}, for (final y in Yetki.values) {y}, Yetki.values.toSet(), {Yetki.satis, Yetki.depo}]) {
        await uygulamayiAc(t, rol: _rol(y), ekran: ekran);
        expect(t.takeException(), isNull, reason: '$y');
        expect(find.text('Çalışanlar'), findsNothing);
        await t.tap(find.text(y.contains(Yetki.depo) && !y.contains(Yetki.satis) ? 'Stok' : 'Ürünler').last);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$y ürünler');
        await t.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('Rol oluşturulur; ad ve yetki zorunlu, aynı ad reddedilir', (t) async {
    final depo = SahteCalisanDeposu();
    await uygulamayiAc(t, rol: Rol.patron, calisanDeposu: depo);
    await t.tap(find.byTooltip('Hesap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Çalışanlar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Roller'));
    await t.pumpAndSettle();
    await t.tap(find.text('Rol Ekle'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Rol adı'), 'depocu');
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.text('Bu adda bir rol var'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Rol adı'), 'Garson');
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.text('En az bir yetki seçin'), findsOneWidget);
    await t.tap(find.widgetWithText(CheckboxListTile, 'Satış'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(depo.ozelRoller.single.yetkiler, {Yetki.satis});
    expect(find.text('Garson'), findsOneWidget);
  });

  testWidgets('Çalışan eklerken yeni rol açılıp seçilir', (t) async {
    final depo = SahteCalisanDeposu();
    await uygulamayiAc(t, rol: Rol.patron, calisanDeposu: depo, ekran: const Size(412, 1200));
    await t.tap(find.byTooltip('Hesap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Çalışanlar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Çalışan Ekle'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Ad soyad'), 'Can');
    await t.enterText(find.widgetWithText(TextFormField, 'E-posta (giriş için)'), 'can@ornek.com');
    await t.enterText(find.widgetWithText(TextFormField, 'Şifre'), 'gecici-123');
    await t.tap(find.text('Yeni rol oluştur'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Rol adı'), 'Garson');
    await t.tap(find.widgetWithText(CheckboxListTile, 'Satış'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Ekle'));
    await t.pumpAndSettle();
    expect(depo.eklenenler.single.$3.etiket, 'Garson');
  });
}
