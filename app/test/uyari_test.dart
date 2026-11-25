import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/core/tercihler.dart';
import 'package:stok_cari/features/analiz/analiz.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/stok/stok.dart';

import 'yardimci.dart';

void main() {
  test('Gizlenen uyarı ertesi gün veya yeni uyarı gelince döner', () {
    final kap = ProviderContainer();
    addTearDown(kap.dispose);
    final g = kap.read(gizliUyariProvider.notifier);
    final bugun = DateTime(2026, 11, 25, 9);
    g.gizle([1, 2, 14], bugun);
    expect(g.gizli([1, 2, 14], DateTime(2026, 11, 25, 23)), isTrue);
    expect(g.gizli([1, 0, 13], bugun), isTrue); // azaldı
    expect(g.gizli([2, 2, 14], bugun), isFalse); // yeni SKT riski
    expect(g.gizli([1, 2, 14], DateTime(2026, 11, 26)), isFalse);
  });

  testWidgets('Uyarılar tek satırdır, gizlenir; kritik uyarısı süzülmüş listeyi açar', (t) async {
    await uygulamayiAc(t, rol: Rol.patron);
    await t.tap(find.text('Kritik 4'));
    await t.pumpAndSettle();
    expect(find.text('Pirinç 1 kg'), findsOneWidget);
    expect(find.text('Günlük Süt 1 L'), findsNothing);
    await t.tap(find.textContaining('Tümü'));
    await t.pumpAndSettle();
    expect(find.text('Günlük Süt 1 L'), findsOneWidget);
    await t.tap(find.text('Ana Sayfa'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kritik 4')); // ikinci kez de süzer
    await t.pumpAndSettle();
    expect(find.text('Günlük Süt 1 L'), findsNothing);
    await t.tap(find.text('Ana Sayfa'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Bugün gösterme'));
    await t.pumpAndSettle();
    expect(find.text('Kritik 4'), findsNothing);
  });

  SktRiski risk(String id) => SktRiski.json({
        'lot_id': 'l1', 'urun_id': id, 'urun_ad': 'Günlük Süt 1 L', 'lot_no': 'L-ESKI', 'skt': '2020-01-01', 'kalan': 8,
        'kalan_gun': -9, 'gunluk_hiz': 1, 'tahmini_fire': 8, 'risk_seviye': 'suresi_gecti',
      });

  testWidgets('SKT riskinden fire: ürün, parti, miktar ve sebep hazır gelir', (t) async {
    final d = SahteStokDeposu();
    await uygulamayiAc(t, rol: Rol.patron, stokDeposu: d, sktRiskleri: [risk('u1')]);
    await t.tap(find.text('SKT 3'));
    await t.pumpAndSettle();
    await t.tap(find.text('Fire kaydet'));
    await t.pumpAndSettle();
    expect(find.text('Fire verilecek ürünü ara veya okut'), findsNothing);
    expect(find.widgetWithText(TextField, '8'), findsOneWidget);
    await t.tap(find.text('Fireyi Kaydet'));
    await t.pumpAndSettle();
    expect(d.fireGirisleri.single, {'urun': 'u1', 'miktar': 8.0, 'neden': FireNeden.sktGecti, 'lot': 'l1'});
    expect(find.text('Akıllı Öneriler'), findsOneWidget); // listeye döner
  });

  testWidgets('Ürün bulunamazsa arama açılır; depo yetkisi yoksa fire düğmesi çıkmaz', (t) async {
    await uygulamayiAc(t, rol: Rol.patron, sktRiskleri: [risk('yok')]);
    await t.tap(find.text('SKT 3'));
    await t.pumpAndSettle();
    await t.tap(find.text('Fire kaydet'));
    await t.pumpAndSettle();
    expect(find.text('Fire verilecek ürünü ara veya okut'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await uygulamayiAc(t, rol: Rol.satis, sktRiskleri: [risk('u1')]);
    await t.tap(find.text('SKT 3'));
    await t.pumpAndSettle();
    expect(find.text('Fire kaydet'), findsNothing);
  });
}
