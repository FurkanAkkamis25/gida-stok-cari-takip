import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/kurulum/aktarim.dart';
import 'package:stok_cari/features/kurulum/kurulum_deposu.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/rapor/rapor.dart';
import 'package:stok_cari/features/uretim/uretim.dart';
import 'package:stok_cari/features/urun/urun.dart';

import 'yardimci.dart';

const _urunler = [
  Urun(id: 'un', ad: 'Un', birim: Birim.kg, tur: UrunTur.malzeme, stok: 50, kritikStok: 5),
  Urun(id: 'pasta', ad: 'Pasta', satisFiyati: 500, tur: UrunTur.uretim),
  Urun(id: 'kola', ad: 'Kola', satisFiyati: 40, stok: 10),
];

void main() {
  test('Üretilen ürün kritik sayılmaz; tür yalnızca istenirse yazılır', () {
    expect(_urunler[1].kritikte, isFalse);
    expect(_urunler[1].yazilacak('f').containsKey('tur'), isFalse);
    expect(const Urun(ad: 'x', tur: UrunTur.malzeme, turYaz: true).yazilacak('f')['tur'], 'malzeme');
  });

  test('Çıkış satırları ürün başına toplanır, iptal satırları sayılmaz', () {
    Map<String, dynamic> h(String tur, num m) => {'tur': tur, 'miktar': m, 'urun': {'ad': 'Un', 'birim': 'kg'}};
    final c = MalzemeCikisi.json({
      'id': 'x', 'tarih': '2026-11-20T08:00:00Z', 'durum': 'iptal', 'aciklama': null,
      'stok_hareket': [h('kullanim', -30), h('kullanim', -5), h('iptal', 30), h('iptal', 5)],
    });
    expect(c.kalemler, [('Un', 35.0, 'kg')]);
  });

  test('Rapor: malzeme oranı ve kârı bilinmeyen üretim', () {
    final r = RaporOzeti.json({
      'satis_net': 1000, 'kullanim': 350,
      'en_cok_satanlar': [{'ad': 'Pasta', 'miktar': 2, 'tutar': 1000, 'kar': null}],
    });
    expect(r.malzemeOrani, '%35');
    expect(r.enCokSatanlar.single.kar, isNull);
  });

  test('Excel: ürün türü okunur, üretime stok yazılamaz', () {
    final t = [
      ['Ürün Adı', 'Stok', 'Ürün Türü'],
      ['Un', '50', 'Hammadde'],
      ['Pasta', '', 'Üretim'],
      ['Kek', '3', 'üretim'],
      ['Su', '5', ''],
      ['X', '', 'abc'],
    ];
    final s = urunleriHazirla(t, basliklariTani(t, AktarimTuru.urun));
    expect(s.kayitlar.map((k) => k['tur']), ['malzeme', 'uretim', null]);
    expect(s.hatalar, hasLength(2));
  });

  testWidgets('Üretim yapmayan işletme hiçbir şey görmez', (t) async {
    await uygulamayiAc(t, rol: Rol.patron);
    expect(find.text('Malzeme Çıkışı'), findsNothing);
    await t.tap(find.text('Ürünler').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Ürün Ekle'));
    await t.pumpAndSettle();
    expect(find.text('Bu ürünü ne yapıyorsunuz?'), findsNothing);
  });

  testWidgets('Satışta malzeme yok, üretilen ürün stoksuz satılır', (t) async {
    final depo = SahteIslemDeposu();
    await uygulamayiAc(t, rol: Rol.patron, urunler: _urunler, islemDeposu: depo, uretimDeposu: SahteUretimDeposu(yapar: true));
    await t.tap(find.text('Satış').last);
    await t.pumpAndSettle();
    expect(find.text('Un'), findsNothing);
    expect(find.text('Kendi üretimimiz'), findsOneWidget);
    await t.tap(find.text('Pasta'));
    await t.pumpAndSettle();
    expect(find.textContaining('Devam'), findsOneWidget);
  });

  testWidgets('Alışta üretilen ürün görünmez', (t) async {
    await uygulamayiAc(t, rol: Rol.depo, urunler: _urunler, uretimDeposu: SahteUretimDeposu(yapar: true));
    await t.tap(find.text('Mal Geldi').last);
    await t.pumpAndSettle();
    expect(find.text('Un'), findsOneWidget);
    expect(find.text('Pasta'), findsNothing);
  });

  Future<void> cikisAc(WidgetTester t, Rol rol, SahteUretimDeposu d, {Size ekran = const Size(412, 915)}) async {
    await uygulamayiAc(t, rol: rol, urunler: _urunler, uretimDeposu: d, ekran: ekran);
    await t.scrollUntilVisible(find.text('Malzeme Çıkışı'), 150, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Malzeme Çıkışı'));
    await t.pumpAndSettle();
    await t.tap(find.text('Malzeme Çıkışı'));
    await t.pumpAndSettle();
  }

  testWidgets('Malzeme çıkışı: hata olursa liste korunur, aynı kimlikle yeniden denenir', (t) async {
    final d = SahteUretimDeposu(yapar: true)..hata = Exception('ağ');
    await cikisAc(t, Rol.depo, d);
    await t.tap(find.widgetWithText(ActionChip, 'Un'));
    await t.pumpAndSettle();
    await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '2.500');
    await t.tap(find.text('Ekle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Çıkışı Kaydet (1 malzeme)'));
    await t.pumpAndSettle();
    expect(find.text('Çıkışı Kaydet (1 malzeme)'), findsOneWidget);
    d.hata = null;
    await t.tap(find.text('Çıkışı Kaydet (1 malzeme)'));
    await t.pumpAndSettle();
    expect(d.denenenKimlikler.toSet(), hasLength(1));
    expect(d.cikisListesi.single.$2, [('un', 2.5)]); // kg'da nokta ondalık
    expect(find.text('Malzeme seçin'), findsOneWidget);
  });

  testWidgets('Çıkışı yalnızca yönetici iptal eder', (t) async {
    final d = SahteUretimDeposu(yapar: true);
    await cikisAc(t, Rol.depo, d);
    await t.tap(find.text('Un 25 kg'));
    await t.pumpAndSettle();
    expect(find.textContaining('yalnızca yönetici'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await cikisAc(t, Rol.patron, d);
    await t.tap(find.text('Un 25 kg'));
    await t.pumpAndSettle();
    expect(find.text('Çıkış iptal edilsin mi?'), findsOneWidget);
  });

  testWidgets('Ürün kartında tür seçilince ilgisiz alanlar kalkar', (t) async {
    await uygulamayiAc(t, rol: Rol.patron, urunler: _urunler, uretimDeposu: SahteUretimDeposu(yapar: true));
    await t.tap(find.text('Ürünler').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Ürün Ekle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kendim üretiyorum'));
    await t.pumpAndSettle();
    expect(find.text('Alış fiyatı (₺)'), findsNothing);
    expect(find.text('Satış fiyatı (₺)'), findsOneWidget);
    await t.tap(find.text('Malzeme'));
    await t.pumpAndSettle();
    expect(find.text('Satış fiyatı (₺)'), findsNothing);
  });

  testWidgets('Kurulumda üretim açılır', (t) async {
    final d = SahteUretimDeposu();
    await uygulamayiAc(t, rol: Rol.patron, uretimDeposu: d, kurulumDeposu: SahteKurulumDeposu(durumu: const KurulumDurumu()));
    await t.tap(find.text('İlk kurulumu tamamlayın'));
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(d.yapar, isTrue);
  });

  testWidgets('Dar telefonda taşma olmaz', (t) async {
    await cikisAc(t, Rol.patron, SahteUretimDeposu(yapar: true), ekran: const Size(340, 640));
    expect(t.takeException(), isNull);
  });
}
