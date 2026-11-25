import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:stok_cari/features/analiz/analiz.dart';
import 'package:stok_cari/features/bildirim/bildirim.dart';
import 'package:stok_cari/features/cari/cari.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/rapor/rapor.dart';
import 'package:stok_cari/features/rapor/rapor_ekrani.dart';

import 'yardimci.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  group('Rapor dönemleri', () {
    final bugun = DateTime(2026, 3, 31, 15, 30);

    test('Bu ay, önceki ayın aynı günleriyle karşılaştırılır (ay sonu taşmaz)', () {
      expect(RaporDonemi.buAy.aralik(bugun), (DateTime(2026, 3, 1), DateTime(2026, 3, 31)));
      expect(RaporDonemi.buAy.oncekiAralik(bugun), (DateTime(2026, 2, 1), DateTime(2026, 2, 28)));
    });

    test('Geçen ay ve ondan önceki ay', () {
      expect(RaporDonemi.gecenAy.aralik(bugun), (DateTime(2026, 2, 1), DateTime(2026, 2, 28)));
      expect(RaporDonemi.gecenAy.oncekiAralik(bugun), (DateTime(2026, 1, 1), DateTime(2026, 1, 31)));
    });

    test('Son 7 gün, hemen önceki 7 günle karşılaştırılır', () {
      expect(RaporDonemi.son7.aralik(bugun), (DateTime(2026, 3, 25), DateTime(2026, 3, 31)));
      expect(RaporDonemi.son7.oncekiAralik(bugun), (DateTime(2026, 3, 18), DateTime(2026, 3, 24)));
    });

    test('Yıl başından bugüne, geçen yılın aynı dönemiyle', () {
      expect(RaporDonemi.buYil.oncekiAralik(bugun), (DateTime(2025, 1, 1), DateTime(2025, 3, 31)));
    });

    test('Değişim yüzdesi', () {
      expect(degisim(120, 100), 20);
      expect(degisim(80, 100), -20);
      expect(degisim(50, -100), isNull); // zarara göre yüzde anlamsız
      expect(degisim(7073, 100), isNull); // %6973 yazılmaz
      expect(degisim(1090, 100), 990);
      final bas = DateTime(2026, 10, 1);
      expect(karsilastirilabilir(DateTime(2026, 11, 20), bas), isFalse); // önceki dönemde kullanılmıyordu
      expect(karsilastirilabilir(DateTime(2026, 10, 20), bas), isFalse); // dönemin ortasında başladı
      expect(karsilastirilabilir(DateTime(2026, 10, 3), bas), isTrue);
      expect(karsilastirilabilir(DateTime(2026, 5, 1), bas), isTrue);
      expect(degisim(10, 0), isNull);
    });
  });

  testWidgets('Rapor ekranı kârı, karşılaştırmayı ve en çok satanları gösterir', (tester) async {
    tester.view.physicalSize = const Size(412, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final bugun = DateTime(2026, 11, 15);
    final buAy = RaporDonemi.buAy.aralik(bugun);
    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        raporProvider.overrideWith((ref, aralik) async => aralik == buAy
            ? RaporOzeti.json({
                'satis_toplam': 402, 'urunsuz_satis': 100, 'satis_net': 267.97, 'maliyet': 189.11,
                'brut_kar': 78.86, 'gider': 50, 'tahmini_kar': 28.86, 'nakit_giris': 442, 'nakit_cikis': 690,
                'fire_miktar': 1, 'fire_tutar': 30, 'stok_degeri': 360, 'satis_sayisi': 2,
                'gider_turleri': [{'ad': 'Kira', 'tutar': 50}],
                'en_cok_satanlar': [{'ad': 'Deterjan', 'miktar': 2, 'tutar': 198, 'kar': 65}],
              })
            : RaporOzeti.json({'satis_toplam': 335, 'gider': 100, 'tahmini_kar': -10, 'fire_tutar': 0})),
      ],
      child: MaterialApp(home: RaporEkrani(bugun: bugun)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('28,86 ₺'), findsOneWidget); // tahmini net kâr
    expect(find.text('− 189,11 ₺'), findsOneWidget); // maliyet
    expect(find.textContaining('100,00 ₺ satışın maliyeti bilinmediği'), findsOneWidget);
    expect(find.text('360 ₺'), findsOneWidget); // stok değeri
    expect(find.text('+%20'), findsOneWidget); // satış 335 -> 402
    expect(find.text('-%50'), findsOneWidget); // gider 100 -> 50 (iyi, yeşil)
    expect(find.text('Deterjan'), findsOneWidget);
    expect(find.text('Kira'), findsOneWidget);

    // Takvimle aralık: hazır dönemin yerine geçer, hazır döneme dokununca kalkar
    await tester.ensureVisible(find.text('Tarih seç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tarih seç'));
    await tester.pumpAndSettle();
    final gun = find.text('${DateTime.now().day}').last;
    await tester.tap(gun);
    await tester.pumpAndSettle();
    await tester.tap(gun);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uygula'));
    await tester.pumpAndSettle();
    expect(find.text('28,86 ₺'), findsNothing);
    await tester.ensureVisible(find.text('Bu ay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bu ay'));
    await tester.pumpAndSettle();
    expect(find.text('28,86 ₺'), findsOneWidget);
    expect(find.text('Tarih seç'), findsOneWidget);
  });

  group('Bildirimler', () {
    test('Acil olanlar (SKT geçti, vade geçti) önce gelir', () {
      final b = bildirimleriOlustur(
        [
          SktRiski.json({
            'urun_id': 'u1', 'urun_ad': 'Yoğurt', 'lot_no': 'L1', 'skt': '2026-11-20', 'kalan': 40,
            'kalan_gun': 5, 'gunluk_hiz': 5, 'tahmini_fire': 15, 'risk_seviye': 'yuksek',
          }),
          SktRiski.json({
            'urun_id': 'u2', 'urun_ad': 'Ayran', 'lot_no': 'L2', 'skt': '2026-11-01', 'kalan': 3,
            'kalan_gun': -2, 'gunluk_hiz': 1, 'tahmini_fire': 3, 'risk_seviye': 'suresi_gecti',
          }),
          SktRiski.json({
            'urun_id': 'u3', 'urun_ad': 'Süt', 'lot_no': 'L3', 'skt': '2026-12-20', 'kalan': 5,
            'kalan_gun': 35, 'gunluk_hiz': 1, 'tahmini_fire': 0, 'risk_seviye': 'dusuk',
          }),
        ],
        [const Cari(id: 'c1', tip: CariTip.musteri, ad: 'Ahmet', bakiye: 900, gecikenTutar: 500)],
        [
          SiparisOnerisi.json({'urun_id': 'u4', 'ad': 'Pirinç', 'stok': 4, 'kritik_stok': 10, 'gunluk_hiz': 2, 'kac_gun_yeter': 2, 'onerilen_miktar': 24}),
          SiparisOnerisi.json({'urun_id': 'u5', 'ad': 'Un', 'stok': 50, 'kritik_stok': 10, 'gunluk_hiz': 5, 'kac_gun_yeter': 6, 'onerilen_miktar': 20}),
        ],
      );
      expect(b.map((x) => x.baslik), [
        'Ayran: SKT geçti',
        'Ahmet: vadesi geçen borç',
        'Yoğurt: SKT riski yüksek',
        'Pirinç: tükenmek üzere', // Un 6 gün yeter, bildirim yok; düşük risk de yok
      ]);
      expect(b[1].aciklama, '500,00 ₺ tahsil edilmedi');
    });

    testWidgets('Zil bekleyen bildirim sayısını gösterir; depocu vade bildirimi görmez', (tester) async {
      final riskler = [
        SktRiski.json({
          'urun_id': 'u1', 'urun_ad': 'Yoğurt', 'lot_no': 'L1', 'skt': '2026-11-20', 'kalan': 40,
          'kalan_gun': 5, 'gunluk_hiz': 5, 'tahmini_fire': 15, 'risk_seviye': 'yuksek',
        }),
      ];
      // Örnek carilerde Ahmet Yılmaz'ın vadesi geçmiş borcu var
      await uygulamayiAc(tester, rol: Rol.patron, sktRiskleri: riskler);
      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.byTooltip('Bildirimler'));
      await tester.pumpAndSettle();
      expect(find.text('Ahmet Yılmaz: vadesi geçen borç'), findsOneWidget);
      expect(find.text('Yoğurt: SKT riski yüksek'), findsOneWidget);
    });

    testWidgets('Depocu yalnızca stok bildirimlerini görür', (tester) async {
      await uygulamayiAc(tester, rol: Rol.depo);
      await tester.tap(find.byTooltip('Bildirimler'));
      await tester.pumpAndSettle();
      expect(find.text('Her şey yolunda'), findsOneWidget);
    });
  });
}
