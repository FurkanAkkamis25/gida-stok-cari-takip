import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/analiz/analiz.dart';
import 'package:stok_cari/features/analiz/skt_riskleri_ekrani.dart';
import 'package:stok_cari/features/oturum/oturum.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/urun/urun_deposu.dart';

import 'yardimci.dart';

void main() {
  test('Risk seviyesi veritabanı adından okunur', () {
    expect(RiskSeviyesi.oku('suresi_gecti'), RiskSeviyesi.suresiGecti);
    expect(RiskSeviyesi.oku('yuksek'), RiskSeviyesi.yuksek);
  });

  testWidgets('Riskler önem sırasıyla, tahmini fire tutarıyla gösterilir; düşük risk gizlenir', (tester) async {
    final bugun = DateTime.now();
    final riskler = [
      SktRiski.json({
        'urun_id': 'u1', 'urun_ad': 'Günlük Süt 1 L', 'lot_no': 'L-TAZE', 'skt': '2099-01-01',
        'kalan': 10, 'kalan_gun': 30, 'gunluk_hiz': 5, 'tahmini_fire': 0, 'risk_seviye': 'dusuk',
      }),
      SktRiski.json({
        'urun_id': 'u1', 'urun_ad': 'Günlük Süt 1 L', 'lot_no': 'L-RISK', 'skt': '${bugun.year + 1}-01-01',
        'kalan': 40, 'kalan_gun': 5, 'gunluk_hiz': 5, 'tahmini_tukenme_gun': 8, 'tahmini_fire': 15, 'risk_seviye': 'yuksek',
      }),
    ];

    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        oturumAcikProvider.overrideWithValue(true),
        profilProvider.overrideWith((ref) async => profil(Rol.patron)),
        urunListesiProvider.overrideWith((ref) async => ornekUrunler),
        sktRiskleriProvider.overrideWith((ref) async => riskler),
        siparisOnerileriProvider.overrideWith((ref) async => [
              SiparisOnerisi.json({
                'urun_id': 'u3', 'ad': 'Pirinç 1 kg', 'stok': 4, 'kritik_stok': 10,
                'gunluk_hiz': 2, 'kac_gun_yeter': 2, 'onerilen_miktar': 24,
              }),
            ]),
      ],
      child: const MaterialApp(home: SktRiskleriEkrani()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Yüksek'), findsOneWidget);
    expect(find.text('Düşük'), findsNothing);
    // 15 adet × 30 ₺ alış fiyatı
    expect(find.textContaining('15 adet', findRichText: true), findsOneWidget);
    expect(find.textContaining('450,00 ₺', findRichText: true), findsOneWidget);

    await tester.tap(find.text('Düşük riskli partileri de göster'));
    await tester.pumpAndSettle();
    expect(find.text('Düşük'), findsOneWidget);

    await tester.tap(find.text('Sipariş Önerisi'));
    await tester.pumpAndSettle();
    expect(find.text('Pirinç 1 kg'), findsOneWidget);
    expect(find.text('+24'), findsOneWidget);
  });
}
