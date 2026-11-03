import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/rapor/rapor.dart';
import 'package:stok_cari/features/rapor/rapor_ekrani.dart';

import 'yardimci.dart';

/// Taşma hataları testte hata olarak yakalanır. Küçük telefon (320 genişlik) ve
/// büyük yazı boyutu (%130) en zorlu durumdur.
void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  void kucukEkran(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  testWidgets('Rapor kutuları dar ekranda ve büyük yazıda taşmaz', (tester) async {
    kucukEkran(tester);
    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        raporProvider.overrideWith((ref, aralik) async => RaporOzeti.json({
              'satis_toplam': 123456, 'stok_degeri': 987654, 'nakit_giris': 55000, 'nakit_cikis': 44000,
              'fire_miktar': 12.5, 'fire_tutar': 3200, 'tahmini_kar': 15000,
            })),
      ],
      child: const MaterialApp(home: RaporEkrani()),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Stok değeri'), findsOneWidget);
  });

  for (final rol in Rol.values) {
    testWidgets('Ana sayfa dar ekranda taşmaz: ${rol.etiket}', (tester) async {
      await uygulamayiAc(tester, rol: rol);
      kucukEkran(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Satış ve ödeme adımı dar ekranda taşmaz', (tester) async {
    await uygulamayiAc(tester, rol: Rol.patron);
    kucukEkran(tester);
    await tester.pumpAndSettle();
    // Küçük ekranda hızlı işlemler kaydırınca görünür
    await tester.dragUntilVisible(find.text('Satış'), find.byType(ListView).first, const Offset(0, -100));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Satış'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Günlük Süt 1 L'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.textContaining('Devam'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cari ve ürün listeleri dar ekranda taşmaz', (tester) async {
    await uygulamayiAc(tester, rol: Rol.patron);
    kucukEkran(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cariler'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Ürünler'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
