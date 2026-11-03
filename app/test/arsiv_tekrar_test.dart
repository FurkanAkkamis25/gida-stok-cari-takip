import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:stok_cari/core/hata.dart';
import 'package:stok_cari/features/islem/islem.dart';
import 'package:stok_cari/features/islem/islem_deposu.dart';
import 'package:stok_cari/features/islem/islem_ekrani.dart';
import 'package:stok_cari/features/oturum/oturum.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/urun/urun_deposu.dart';
import 'package:stok_cari/shared/ana_iskelet.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'yardimci.dart';

/// Açık ürün kartının listesi (arkadaki liste ekranı değil)
final _form = find.descendant(of: find.byType(Form), matching: find.byType(ListView));

Future<void> _urunKartiniAc(WidgetTester tester, String ad) async {
  await tester.tap(find.text('Ürünler'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(ad));
  await tester.pumpAndSettle();
}

void main() {
  test('Geçmişi olan ürünü silme hatası anlaşılır mesaja çevrilir', () {
    expect(hataMesaji(const PostgrestException(message: 'x', code: '23503')), contains('Arşivleyebilirsiniz'));
  });

  group('Arşivleme ve silme', () {
    testWidgets('Yönetici stoklu ürünü uyarıyla arşivler', (tester) async {
      final depo = SahteUrunDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, urunDeposu: depo);
      await _urunKartiniAc(tester, 'Günlük Süt 1 L');

      await tester.dragUntilVisible(find.text('Arşivle'), _form, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Arşivle'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Stokta 58 ad var'), findsOneWidget);

      await tester.tap(find.text('Arşivle').last);
      await tester.pumpAndSettle();
      expect(depo.arsivIslemleri.single, ('u1', false));
    });

    testWidgets('Geçmişi olan ürün silinemez, anlaşılır mesaj çıkar', (tester) async {
      final depo = SahteUrunDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, urunDeposu: depo);
      await _urunKartiniAc(tester, 'Günlük Süt 1 L');

      await tester.dragUntilVisible(find.text('Kalıcı Olarak Sil'), _form, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kalıcı Olarak Sil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sil'));
      await tester.pumpAndSettle();

      expect(find.textContaining('silinemez. Arşivleyebilirsiniz'), findsOneWidget);
      expect(depo.silinenler, isEmpty);
    });

    testWidgets('Geçmişi olmayan ürün silinir', (tester) async {
      final depo = SahteUrunDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, urunDeposu: depo);
      await _urunKartiniAc(tester, 'Pirinç 1 kg');

      await tester.dragUntilVisible(find.text('Kalıcı Olarak Sil'), _form, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kalıcı Olarak Sil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sil'));
      await tester.pumpAndSettle();
      expect(depo.silinenler, ['u3']);
    });

    testWidgets('Arşiv filtresinden ürün açılır ve arşivden çıkarılır', (tester) async {
      final depo = SahteUrunDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, urunDeposu: depo);
      await tester.tap(find.text('Ürünler'));
      await tester.pumpAndSettle();
      expect(find.text('Eski Ürün'), findsNothing);

      await tester.tap(find.text('Arşiv 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eski Ürün'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bu ürün arşivde'), findsOneWidget);

      await tester.dragUntilVisible(find.text('Arşivden Çıkar'), _form, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Arşivden Çıkar'));
      await tester.pumpAndSettle();
      expect(depo.arsivIslemleri.single, ('u9', true));
    });

    testWidgets('Yönetici olmayan arşiv ve sil butonlarını görmez', (tester) async {
      await uygulamayiAc(tester, rol: Rol.satis);
      await tester.tap(find.text('Ürünler'));
      await tester.pumpAndSettle();
      expect(find.text('Arşiv 1'), findsNothing);
      await tester.tap(find.text('Günlük Süt 1 L'));
      await tester.pumpAndSettle();
      await tester.drag(_form, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(find.text('Arşivle'), findsNothing);
      expect(find.text('Kalıcı Olarak Sil'), findsNothing);
    });
  });

  group('İşlemi tekrarlama', () {
    testWidgets('Satış aynı ürün, miktar, fiyat ve müşteriyle hazırlanır; kullanıcı onaylayınca kaydedilir', (tester) async {
      final islem = SahteIslemDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, islemDeposu: islem);
      await tester.tap(find.byTooltip('İşlem geçmişi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Satış · Ahmet Yılmaz'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Bu İşlemi Tekrarla'));
      await tester.pumpAndSettle();
      expect(islem.kaydedilenler, isEmpty, reason: 'Kullanıcı onaylamadan kayıt yapılmaz');
      expect(find.text('Devam · 520,00 ₺'), findsOneWidget);

      await tester.tap(find.text('Devam · 520,00 ₺'));
      await tester.pumpAndSettle();
      expect(find.text('Ahmet Yılmaz'), findsOneWidget);
      await tester.tap(find.text('Veresiye'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();

      final yeni = islem.kaydedilenler.single;
      expect(yeni['cari_id'], 'c1');
      expect((yeni['kalemler'] as List).single, allOf(containsPair('miktar', 13.0), containsPair('birim_fiyat', 40.0)));
    });

    testWidgets('Ürünsüz (sabit tutarlı) işlem doğrudan ödeme adımında, tutarı dolu açılır', (tester) async {
      final islem = SahteIslemDeposu();
      await tester.pumpWidget(ProviderScope(
        retry: (_, _) => null,
        overrides: [
          profilProvider.overrideWith((ref) async => profil(Rol.patron)),
          urunListesiProvider.overrideWith((ref) async => ornekUrunler),
          islemDeposuProvider.overrideWithValue(islem),
          oturumAcikProvider.overrideWithValue(true),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(routes: [
            GoRoute(path: '/', builder: (_, _) => const SizedBox()),
            GoRoute(
              path: '/satis',
              builder: (_, _) => const ProfilKapisi(child: IslemEkrani(tip: IslemTip.satis, taslak: IslemTaslagi(urunsuzTutar: 150))),
            ),
          ], initialLocation: '/satis'),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, '150'), findsWidgets);
      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();
      expect(islem.kaydedilenler.single, allOf(containsPair('tutar', 150.0), containsPair('odenen_tutar', 150.0)));
    });

    testWidgets('Depocu satışı tekrarlayamaz', (tester) async {
      await uygulamayiAc(tester, rol: Rol.depo);
      await tester.tap(find.byTooltip('İşlem geçmişi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Satış · Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      expect(find.text('Bu İşlemi Tekrarla'), findsNothing);
    });
  });
}
