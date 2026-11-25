import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:stok_cari/core/config.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/urun/urun.dart';

import 'yardimci.dart';

const _genis = Size(1440, 900);

void main() {
  group('Tarayıcıda telefona özel özellikler', () {
    testWidgets('Müşteride ara, rehber düğmeleri çıkmaz; numara görünür', (tester) async {
      webGibi();
      await uygulamayiAc(tester, rol: Rol.patron, ekran: _genis);
      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      expect(find.text('0555 333 33 33'), findsOneWidget);
      expect(find.byIcon(Icons.call_outlined), findsNothing);

      await tester.tap(find.text('Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      expect(find.text('Ara'), findsNothing);
      expect(find.text('Rehbere Kaydet'), findsNothing);
    });

    testWidgets('Müşteri formunda rehberden seçme yok', (tester) async {
      webGibi();
      await uygulamayiAc(tester, rol: Rol.patron, ekran: _genis);
      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Müşteri Ekle'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Rehberden seç'), findsNothing);
    });

    testWidgets('Mal girişinde kamera yok; irsaliye metni yapıştırılarak okunur', (tester) async {
      webGibi();
      await uygulamayiAc(tester, rol: Rol.patron, ekran: _genis);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Mal Geldi'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Kamerayla barkod okut'), findsNothing);
      expect(find.text('İrsaliyeden oku (yapay zeka)'), findsNothing);
      expect(find.widgetWithText(TextField, 'Ürün ara veya barkod yaz'), findsOneWidget);

      await tester.tap(find.text('İrsaliye metnini yapıştır'));
      await tester.pumpAndSettle();
      expect(find.text('İrsaliye Metni'), findsOneWidget);
      expect(find.text('Fotoğraf Çek'), findsNothing);
      expect(find.text('Galeriden Seç'), findsNothing);

      await tester.tap(find.text('İrsaliye metnini yapıştır'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'GÜNLÜK SÜT 1 LT 24 AD 30,00 720,00');
      await tester.tap(find.text('Oku'));
      await tester.pumpAndSettle();
      expect(find.text('İrsaliye Kontrolü'), findsOneWidget);
    });

    testWidgets('Fire ekranında kamera düğmesi yok', (tester) async {
      webGibi();
      await uygulamayiAc(tester, rol: Rol.depo, ekran: _genis);
      expect(find.text('İrsaliye Okut'), findsNothing);
      expect(find.text('İrsaliye Metni'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Fire'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Kamerayla barkod okut'), findsNothing);
    });
  });

  group('Adresle veya yenilenerek açılan sayfa (altında sayfa yok)', () {
    Future<void> ac(WidgetTester tester, String yol, SahteIslemDeposu depo) async {
      await uygulamayiAc(tester, rol: Rol.patron, ekran: _genis, islemDeposu: depo);
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go(yol);
      await tester.pumpAndSettle();
    }

    testWidgets('Kayıt hatasız biter, tek kez yazılır ve ana sayfaya dönülür', (tester) async {
      final depo = SahteIslemDeposu();
      await ac(tester, '/alis', depo);
      await tester.tap(find.text('Ürün seçmeden devam: sadece tutar gir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Tutar (₺)'), '720');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nakit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Ödenen tutar (₺)'), '720');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alışı Kaydet'));
      await tester.pumpAndSettle();

      expect(find.text('Beklenmeyen bir hata oluştu.'), findsNothing);
      expect(depo.kaydedilenler, hasLength(1));
      expect(find.text('Son işlemler'), findsOneWidget);
    });

    testWidgets('Ödeme adımından geri okuyla ürün adımına dönülür', (tester) async {
      await ac(tester, '/alis', SahteIslemDeposu());
      await tester.tap(find.text('Ürün seçmeden devam: sadece tutar gir'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
    });
  });

  group('Masaüstü düzeni', () {
    testWidgets('Giriş ekranı geniş pencerede tanıtım paneliyle açılır', (tester) async {
      await uygulamayiAc(tester, ekran: _genis);
      expect(find.text('İşletmenin stoğu ve veresiye defteri tek yerde'), findsOneWidget);
      expect(find.text('Giriş Yap'), findsOneWidget);
    });

    testWidgets('Geniş ekranda alt menü yerine yan menü çıkar; rol yalnızca kendi bölümlerini görür', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron, ekran: _genis);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Raporlar'), findsOneWidget);
      expect(find.text('Çalışanlar'), findsOneWidget);
      expect(find.text('Son işlemler'), findsOneWidget);
    });

    testWidgets('Satış elemanı yan menüde rapor ve çalışan görmez', (tester) async {
      await uygulamayiAc(tester, rol: Rol.satis, ekran: _genis);
      expect(find.text('Müşteriler'), findsOneWidget);
      expect(find.text('Raporlar'), findsNothing);
      expect(find.text('Çalışanlar'), findsNothing);
    });

    testWidgets('Telefon boyutunda alt menü korunur', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Son işlemler'), findsNothing);
    });

    testWidgets('Yan çevrilmiş telefon masaüstü düzenine geçmez', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron, ekran: const Size(915, 412));
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('Dar pencerede yan menü simgelere iner ve taşma olmaz', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron, ekran: const Size(800, 700));
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Cariler'), findsNothing);
      expect(find.byTooltip('Cariler'), findsOneWidget);
      await tester.tap(find.byTooltip('Cariler'));
      await tester.pumpAndSettle();
      expect(find.text('Telefon'), findsOneWidget);
    });

    testWidgets('Cariler ve ürünler tablo olarak listelenir', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron, ekran: _genis);
      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      expect(find.text('Telefon'), findsOneWidget);
      expect(find.text('Bakiye'), findsOneWidget);
      expect(find.text('Ahmet Yılmaz'), findsOneWidget);

      await tester.tap(find.text('Ürünler'));
      await tester.pumpAndSettle();
      expect(find.text('Kritik seviye'), findsOneWidget);
      expect(find.text('Alış'), findsOneWidget);
    });

    testWidgets('Sunucu alış fiyatını göndermezse tabloda alış sütunu çıkmaz', (tester) async {
      await uygulamayiAc(
        tester,
        rol: Rol.satis,
        ekran: _genis,
        urunler: const [Urun(id: 'u1', ad: 'Süt', satisFiyati: 40, stok: 5)],
      );
      await tester.tap(find.text('Ürünler'));
      await tester.pumpAndSettle();
      expect(find.text('Kritik seviye'), findsOneWidget);
      expect(find.text('Satış'), findsWidgets);
      expect(find.text('Alış'), findsNothing);
    });

    testWidgets('Yarım kalan satıştan menüyle çıkarken onay istenir', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron, ekran: _genis);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Satış'));
      await tester.pumpAndSettle();
      expect(find.text('Sepet (0)'), findsOneWidget);

      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      expect(find.text('Girilen bilgiler kaydedilmeyecek.'), findsOneWidget);
      await tester.tap(find.text('Devam et'));
      await tester.pumpAndSettle();
      expect(find.text('Sepet (0)'), findsOneWidget);

      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Çık'));
      await tester.pumpAndSettle();
      expect(find.text('Telefon'), findsOneWidget);
    });
  });
}

void webGibi() {
  Config.telefonOzellikleri = false;
  addTearDown(() => Config.telefonOzellikleri = true);
}
