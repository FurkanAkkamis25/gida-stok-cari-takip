import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/core/format.dart';
import 'package:stok_cari/features/oturum/profil.dart';

import 'yardimci.dart';

/// Açık formun listesi (arkada duran liste ekranı değil)
final _form = find.descendant(of: find.byType(Form), matching: find.byType(ListView));

void main() {
  group('Oturum', () {
    testWidgets('Giriş yapılmamışsa giriş ekranı açılır', (tester) async {
      await uygulamayiAc(tester);
      expect(find.text('Giriş Yap'), findsOneWidget);
      expect(find.text('Alacak'), findsNothing);
    });

    testWidgets('Boş form gönderilince uyarı verir', (tester) async {
      await uygulamayiAc(tester);
      await tester.tap(find.text('Giriş Yap'));
      await tester.pump();
      expect(find.text('Geçerli bir e-posta girin'), findsOneWidget);
      expect(find.text('Şifrenizi girin'), findsOneWidget);
    });
  });

  group('Rol bazlı ana sayfa', () {
    testWidgets('Yönetici özet kartını, 6 işlemi ve Raporlar sekmesini görür', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron);
      expect(find.text('Demo Gıda Market'), findsOneWidget);
      expect(find.text('Alacak'), findsOneWidget);
      expect(find.text('12.450 ₺'), findsOneWidget);
      for (final islem in ['Satış', 'Mal Geldi', 'Tahsilat', 'Ödeme', 'Gider', 'Fire']) {
        expect(find.text(islem), findsOneWidget);
      }
      expect(find.text('Raporlar'), findsOneWidget);
      expect(find.text('SKT 3'), findsOneWidget);
    });

    testWidgets('Satış elemanı alacak/borç ve Raporlar görmez', (tester) async {
      await uygulamayiAc(tester, rol: Rol.satis);
      expect(find.text('Alacak'), findsNothing);
      expect(find.text('Raporlar'), findsNothing);
      expect(find.text('Müşteriler'), findsOneWidget);
      expect(find.text('Satış'), findsWidgets);
      expect(find.text('Mal Geldi'), findsNothing);
    });

    testWidgets('Depocu para görmez, depo işlemlerini görür', (tester) async {
      await uygulamayiAc(tester, rol: Rol.depo);
      expect(find.text('Alacak'), findsNothing);
      expect(find.textContaining('₺'), findsNothing);
      for (final islem in ['Mal Geldi', 'İrsaliye Okut', 'Fire', 'Sayım']) {
        expect(find.text(islem), findsOneWidget);
      }
      expect(find.text('Tedarikçiler'), findsOneWidget);
      expect(find.text('Kritik 4'), findsOneWidget);
    });
  });

  group('Ürünler', () {
    testWidgets('Liste, Türkçe karakter duyarsız arama ve kritik filtresi', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron);
      await tester.tap(find.text('Ürünler'));
      await tester.pumpAndSettle();

      expect(find.text('Günlük Süt 1 L'), findsOneWidget);
      expect(find.text('Pirinç 1 kg'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'gunluk sut');
      await tester.pump();
      expect(find.text('Günlük Süt 1 L'), findsOneWidget);
      expect(find.text('Pirinç 1 kg'), findsNothing);

      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.text('Kritik 1'));
      await tester.pump();
      expect(find.text('Pirinç 1 kg'), findsOneWidget);
      expect(find.text('Günlük Süt 1 L'), findsNothing);
    });

    testWidgets('Yeni ürün formunda ad zorunlu; depocu fiyat alanı görmez', (tester) async {
      await uygulamayiAc(tester, rol: Rol.depo);
      await tester.tap(find.text('Stok'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ürün Ekle'));
      await tester.pumpAndSettle();

      expect(find.text('Yeni Ürün'), findsOneWidget);
      expect(find.text('Alış fiyatı (₺)'), findsNothing);
      expect(find.text('Satış fiyatı (₺)'), findsNothing);

      await tester.dragUntilVisible(find.text('Kaydet'), _form, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(find.text('Ürün adı gerekli', skipOffstage: false), findsOneWidget);
    });

    testWidgets('Barkod eklenir; çarpan sıfır olamaz', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron);
      await tester.tap(find.text('Ürünler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ürün Ekle'));
      await tester.pumpAndSettle();

      await tester.dragUntilVisible(find.text('Barkod ekle'), _form, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Barkod ekle'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Barkod numarası'), '8690000000028');
      await tester.enterText(find.widgetWithText(TextFormField, 'Bir okutmada kaç birim'), '0');
      await tester.tap(find.text('Ekle'));
      await tester.pump();
      expect(find.text('Sıfırdan büyük olmalı'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Bir okutmada kaç birim'), '12');
      await tester.enterText(find.widgetWithText(TextFormField, 'Açıklama (ör. Koli)'), 'Koli');
      await tester.tap(find.text('Ekle'));
      await tester.pumpAndSettle();
      expect(find.text('8690000000028'), findsOneWidget);
      expect(find.text('1 okutma = 12 ad · Koli'), findsOneWidget);
    });
  });

  group('Cariler', () {
    testWidgets('Yönetici iki türü de görür; geciken borç işaretlenir', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron);
      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();

      expect(find.text('Ahmet Yılmaz'), findsOneWidget);
      expect(find.text('965 ₺'), findsOneWidget);
      expect(find.textContaining('vade geçti'), findsOneWidget);
      expect(find.text('Hesap temiz'), findsOneWidget);

      await tester.tap(find.text('Tedarikçiler'));
      await tester.pumpAndSettle();
      expect(find.text('Anadolu Süt Toptan'), findsOneWidget);
      expect(find.text('1.300 ₺'), findsOneWidget);
    });

    testWidgets('Depocu sadece tedarikçileri, bakiyesiz görür', (tester) async {
      await uygulamayiAc(tester, rol: Rol.depo);
      await tester.tap(find.text('Tedarikçiler'));
      await tester.pumpAndSettle();
      expect(find.text('Anadolu Süt Toptan'), findsOneWidget);
      expect(find.text('Ahmet Yılmaz'), findsNothing);
      expect(find.textContaining('₺'), findsNothing);
    });
  });

  group('Biçimlendirme', () {
    test('Para ve sayı', () {
      expect(para(1234.5), '1.234,50 ₺');
      expect(paraKisa(12450), '12.450 ₺');
      expect(sayiYaz(12.5), '12,5');
      expect(sayiYaz(40), '40');
    });

    test('Sıfırın önünde eksi veya artı yazılmaz', () {
      expect(para(-0.0), '0,00 ₺');
      expect(para(-0.004), '0,00 ₺');
      expect(para(-5), '-5,00 ₺');
      expect(paraKisa(-0.4), '0 ₺');
      expect(miktar(-0.0001), '0');
      expect(dusulenPara(0), '0,00 ₺');
      expect(dusulenPara(0.001), '0,00 ₺');
      expect(dusulenPara(189.11), '− 189,11 ₺');
      expect(dusulenPara(-189.11), '+ 189,11 ₺');
      expect(isaretliPara(0), '0,00 ₺');
      expect(isaretliPara(12.5), '+12,50 ₺');
      expect(isaretliPara(-12.5), '−12,50 ₺');
      expect(degisimYaz(20), '+%20');
      expect(degisimYaz(-100), '-%100');
      expect(degisimYaz(0), '%0');
    });

    test('Kullanıcının yazdığı sayılar okunur', () {
      expect(sayiOku('1.234,50'), 1234.5);
      expect(sayiOku('1234,5'), 1234.5);
      expect(sayiOku('1234.5'), 1234.5);
      expect(sayiOku('1.500'), 1500); // Türkiye'de nokta binlik ayırıcıdır
      expect(sayiOku('12.345.678'), 12345678);
      expect(sayiOku('1.5'), 1.5);
      expect(sayiOku('12.50'), 12.5);
      expect(sayiOku(' 40 ₺'), 40);
      expect(sayiOku(''), isNull);
      expect(sayiOku('abc'), isNull);
      expect(sayiOku('0.250'), 0.25); // sıfırla başlayan binlik olamaz
      expect(sayiOku('0,250'), 0.25);
    });

    test('Türkçe karakter duyarsız arama metni', () {
      expect(metinSade('GÜNLÜK  Süt'), 'gunluk sut');
      expect(metinSade('İZMİR Işık'), 'izmir isik');
    });
  });
}
