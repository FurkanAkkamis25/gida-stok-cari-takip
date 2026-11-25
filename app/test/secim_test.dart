import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/cari/cari_ekstre_pdf.dart';
import 'package:stok_cari/features/kasa/kasa.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/rapor/rapor.dart';
import 'package:stok_cari/features/urun/kdv_secimi.dart';
import 'package:stok_cari/shared/tarih_araligi.dart';

import 'yardimci.dart';

void main() {
  test('Seçilen aralığın öncesi aynı uzunluktadır', () {
    expect(oncekiEsitAralik((DateTime(2026, 3, 10), DateTime(2026, 3, 19))), (DateTime(2026, 2, 28), DateTime(2026, 3, 9)));
    expect(oncekiEsitAralik((DateTime(2026, 3, 10), DateTime(2026, 3, 10))), (DateTime(2026, 3, 9), DateTime(2026, 3, 9)));
  });

  test('Bitiş günü aralığa dahildir', () {
    final a = (DateTime(2026, 3, 1), DateTime(2026, 3, 2));
    expect(aralikta(DateTime(2026, 3, 2, 23, 59), a), isTrue);
    expect(aralikta(DateTime(2026, 3, 3), a), isFalse);
    expect(aralikta(DateTime(2026, 2, 28, 23, 59), a), isFalse);
    expect(aralikta(DateTime(2000), null), isTrue);
  });

  test('Aralıklı ekstrede önceki hareketler devirdir, sonrakiler listelenmez', () {
    CariHareketi h(int gun, double etki) => CariHareketi(tarih: DateTime(2026, 3, gun), baslik: 'x', etki: etki);
    // 40 ₺ açıklanamayan devir + 100 + 50 − 30 + 20 = 180
    final e = ekstreHesapla(180, [h(1, 100), h(5, 50), h(6, -30), h(20, 20)], aralik: (DateTime(2026, 3, 5), DateTime(2026, 3, 10)));
    expect(e.devir, 140);
    expect(e.satirlar.map((s) => s.bakiye), [190, 160]);
  });

  testWidgets('KDV: hazır oran, özel oran ve geçersiz giriş', (t) async {
    var oran = 1.0;
    await t.pumpWidget(MaterialApp(
      home: StatefulBuilder(builder: (_, s) => Material(child: KdvSecimi(oran: oran, onSecim: (o) => s(() => oran = o)))),
    ));
    await t.tap(find.text('%10'));
    await t.pumpAndSettle();
    expect(oran, 10);
    await t.tap(find.text('Diğer'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '150');
    await t.tap(find.text('Tamam'));
    await t.pumpAndSettle();
    expect(find.textContaining('0 ile 100'), findsOneWidget);
    await t.enterText(find.byType(TextField), '%8,5');
    await t.tap(find.text('Tamam'));
    await t.pumpAndSettle();
    expect(oran, 8.5);
    expect(find.text('%8,5'), findsOneWidget);
  });

  Future<void> bugunuSec(WidgetTester t) async {
    await t.ensureVisible(find.text('Tarih seç'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tarih seç'));
    await t.pumpAndSettle();
    expect(find.text('Tarih aralığı'), findsOneWidget);
    final gun = find.text('${DateTime.now().day}').last;
    await t.tap(gun);
    await t.pumpAndSettle();
    await t.tap(gun);
    await t.pumpAndSettle();
    await t.tap(find.text('Uygula'));
    await t.pumpAndSettle();
  }

  for (final (ad, ekran) in [('telefonda', const Size(412, 915)), ('masaüstünde', const Size(1280, 800))]) {
    testWidgets('Kasa defterinde $ad takvimle süzülür ve kaldırılır', (t) async {
      await uygulamayiAc(t, rol: Rol.patron, ekran: ekran);
      if (ekran.width > 1000) {
        await t.tap(find.text('Kasa Defteri'));
      } else {
        await t.tap(find.byTooltip('İşlem geçmişi'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Kasa defteri'));
      }
      await t.pumpAndSettle();
      expect(find.textContaining('Kira'), findsOneWidget);
      await bugunuSec(t);
      expect(find.text('Bu filtrede kayıt yok'), findsOneWidget);
      await t.tap(find.byTooltip('Tarihi kaldır'));
      await t.pumpAndSettle();
      expect(find.textContaining('Kira'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Cari hareketleri takvimle süzülür', (t) async {
    await uygulamayiAc(t, rol: Rol.patron);
    await t.tap(find.text('Cariler').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Ahmet Yılmaz'));
    await t.pumpAndSettle();
    expect(find.text('Satış · ürünsüz'), findsOneWidget);
    await bugunuSec(t);
    expect(find.text('Bu tarihlerde hareket yok'), findsOneWidget);
  });

  testWidgets('Ürün kartında özel KDV girilebilir', (t) async {
    await uygulamayiAc(t, rol: Rol.patron);
    await t.tap(find.text('Ürünler').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Ürün Ekle'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Diğer'));
    await t.pumpAndSettle();
    await t.tap(find.text('Diğer'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Oran (%)'), '8');
    await t.tap(find.text('Tamam'));
    await t.pumpAndSettle();
    expect(find.text('%8'), findsOneWidget);
  });
}
