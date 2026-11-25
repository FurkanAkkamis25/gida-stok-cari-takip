import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/core/format.dart';
import 'package:stok_cari/core/hata.dart';
import 'package:stok_cari/core/kimlik.dart';
import 'package:stok_cari/features/islem/islem.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException, AuthRetryableFetchException;

import 'yardimci.dart';

void main() {
  group('İnternetsiz açılış', () {
    test('Bağlantı hatası Türkçe ve anlaşılır yazılır', () {
      expect(hataMesaji(AuthRetryableFetchException(message: 'Failed host lookup')), 'İnternet bağlantınızı kontrol edin.');
      expect(hataMesaji(const AuthException('x', code: 'invalid_credentials')), 'E-posta veya şifre hatalı.');
    });

    testWidgets('Teknik hata gösterilmez, bağlantı gelince kendiliğinden açılır', (tester) async {
      var internet = false;
      await uygulamayiAc(
        tester,
        rol: Rol.patron,
        profilOku: () async => internet ? profil(Rol.patron) : throw AuthRetryableFetchException(message: 'Failed host lookup'),
      );
      expect(find.text('İnternet bağlantısı yok'), findsOneWidget);
      expect(find.textContaining('Exception'), findsNothing);
      expect(find.text('Çıkış yap'), findsNothing);

      // Hâlâ yok: düğmeyle denenir, aynı ekranda kalınır
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      expect(find.text('İnternet bağlantısı yok'), findsOneWidget);

      internet = true;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('İnternet bağlantısı yok'), findsNothing);
      expect(find.text('Cariler'), findsWidgets);
    });
  });

  group('Miktar okuma', () {
    test('Tartılı üründe tek nokta ondalıktır, adetli üründe binliktir', () {
      expect(miktarOku('1.500', tartili: true), 1.5); // 1,5 kg
      expect(miktarOku('1.500', tartili: false), 1500); // 1500 adet
      expect(miktarOku('2,5', tartili: true), 2.5);
      expect(miktarOku('0.250', tartili: true), 0.25);
      expect(miktarOku('1.234,5', tartili: true), 1234.5);
      expect(miktarOku('', tartili: true), isNull);
    });
  });

  group('İstek kimliği', () {
    test('UUID v4 biçimindedir ve her seferinde farklıdır', () {
      final a = yeniKimlik();
      expect(a, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
      expect(yeniKimlik(), isNot(a));
    });

    test('İşlemle birlikte gönderilir', () {
      final j = islemJson(
        tip: IslemTip.satis,
        sepet: const [],
        urunsuzTutar: 10,
        cariId: null,
        yontem: OdemeYontemi.nakit,
        odenen: 10,
        vade: null,
        iskontoTutar: 0,
        aciklama: null,
        istekId: 'abc',
      );
      expect(j['istek_id'], 'abc');
    });

    testWidgets('Kayıt başarısız olup yeniden denenirse aynı kimlik gider', (tester) async {
      final depo = SahteIslemDeposu()..hata = Exception('bağlantı yok');
      await uygulamayiAc(tester, rol: Rol.satis, islemDeposu: depo);
      await tester.tap(find.text('Satış').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Günlük Süt 1 L'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Devam ·'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();
      expect(depo.kaydedilenler, isEmpty);

      depo.hata = null;
      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();
      expect(depo.kaydedilenler.single['istek_id'], isA<String>());
    });
  });

  group('Ödeme adımı', () {
    testWidgets('İskonto girilince alınan tutar yeni toplama iner', (tester) async {
      final depo = SahteIslemDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, islemDeposu: depo);
      await tester.tap(find.text('Satış').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Günlük Süt 1 L'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Devam · 40,00 ₺'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('İskonto ve açıklama'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Toplamdan iskonto (₺)'), '5');
      await tester.pumpAndSettle();
      expect(find.textContaining('toplamdan büyük olamaz'), findsNothing);

      await tester.tap(find.text('Satışı Kaydet'));
      await tester.pumpAndSettle();
      final islem = depo.kaydedilenler.single;
      expect(islem['iskonto_tutar'], 5);
      expect(islem['odenen_tutar'], 35);
    });

    testWidgets('Ürünsüz alışta tutar yazılınca ödenen de dolar', (tester) async {
      final depo = SahteIslemDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, islemDeposu: depo);
      await tester.tap(find.text('Mal Geldi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ürün seçmeden devam: sadece tutar gir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Tutar (₺)'), '300');
      await tester.pumpAndSettle();
      expect(find.textContaining('tedarikçi seçin'), findsNothing);
      await tester.tap(find.text('Alışı Kaydet'));
      await tester.pumpAndSettle();
      expect(depo.kaydedilenler.single['odenen_tutar'], 300);
    });
  });

  group('Kasa kaydı', () {
    testWidgets('Tahsilat kayıt kimliğiyle gönderilir', (tester) async {
      final kasa = SahteKasaDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, kasaDeposu: kasa);
      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tahsil Et'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tamamı · 965,00 ₺'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tahsilatı Kaydet'));
      await tester.pumpAndSettle();
      expect(kasa.kayitKimlikleri.single, isNotNull);
    });

    testWidgets('Yönetici cari detayından yanlış tahsilatı iptal eder', (tester) async {
      final kasa = SahteKasaDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, kasaDeposu: kasa);
      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Tahsilat · nakit'));
      await tester.tap(find.text('Tahsilat · nakit'));
      await tester.pumpAndSettle();
      expect(find.text('Kayıt iptal edilsin mi?'), findsOneWidget);

      // Neden yazılmadan iptal edilemez
      await tester.tap(find.text('İptal Et'));
      await tester.pumpAndSettle();
      expect(find.text('Neden yazın'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'İptal nedeni'), 'yanlış müşteri');
      await tester.tap(find.text('İptal Et'));
      await tester.pumpAndSettle();
      expect(kasa.iptalEdilenler.single, ('k1', 'yanlış müşteri'));
    });

    testWidgets('Satış elemanı tahsilatı iptal edemez', (tester) async {
      final kasa = SahteKasaDeposu();
      await uygulamayiAc(tester, rol: Rol.satis, kasaDeposu: kasa);
      await tester.tap(find.text('Müşteriler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Tahsilat · nakit'));
      await tester.tap(find.text('Tahsilat · nakit'));
      await tester.pumpAndSettle();
      expect(find.text('Kayıt iptal edilsin mi?'), findsNothing);
    });

    testWidgets('Kasa defteri kayıtları listeler; işlemle gelen ödeme buradan iptal edilmez', (tester) async {
      final kasa = SahteKasaDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, kasaDeposu: kasa);
      await tester.tap(find.byTooltip('İşlem geçmişi'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kasa defteri'));
      await tester.pumpAndSettle();

      expect(find.text('Tahsilat · Ahmet Yılmaz'), findsOneWidget);
      expect(find.text('Gider · Kira'), findsOneWidget);
      expect(find.text('−750,00 ₺'), findsOneWidget);

      await tester.tap(find.text('Tahsilat · Perakende'));
      await tester.pumpAndSettle();
      expect(find.text('Kayıt iptal edilsin mi?'), findsNothing);
      expect(find.textContaining('satış / alışla birlikte'), findsOneWidget);

      await tester.tap(find.text('Gider').first); // filtre
      await tester.pumpAndSettle();
      expect(find.text('Tahsilat · Ahmet Yılmaz'), findsNothing);
      await tester.tap(find.text('Gider · Kira'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'İptal nedeni'), 'iki kez girildi');
      await tester.tap(find.text('İptal Et'));
      await tester.pumpAndSettle();
      expect(kasa.iptalEdilenler.single, ('k2', 'iki kez girildi'));
    });
  });

  group('Cari arşivi', () {
    testWidgets('Yönetici cariyi arşivler; borcu varsa uyarılır', (tester) async {
      final cari = SahteCariDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, cariDeposu: cari);
      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kartı düzenle'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Arşivle'));
      await tester.tap(find.text('Arşivle'));
      await tester.pumpAndSettle();
      expect(find.textContaining('965,00 ₺ borcu var'), findsOneWidget);
      await tester.tap(find.text('Arşivle').last);
      await tester.pumpAndSettle();
      expect(cari.arsivlenenler, ['c1']);
    });

    testWidgets('Arşivlenenler listesinden kart açılır', (tester) async {
      await uygulamayiAc(tester, rol: Rol.patron);
      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Arşivlenenler'));
      await tester.pumpAndSettle();
      expect(find.text('Eski Bakkal'), findsOneWidget);
    });

    testWidgets('Satış elemanı arşivleme ve silme düğmelerini görmez', (tester) async {
      await uygulamayiAc(tester, rol: Rol.satis);
      await tester.tap(find.text('Müşteriler'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Arşivlenenler'), findsNothing);
      await tester.tap(find.text('Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kartı düzenle'));
      await tester.pumpAndSettle();
      expect(find.text('Arşivle'), findsNothing);
      expect(find.text('Sil'), findsNothing);
    });
  });

  group('Sayım', () {
    testWidgets('Yönetici de sayım yapabilir; vazgeçilen sayım silinir', (tester) async {
      final stok = SahteStokDeposu();
      await uygulamayiAc(tester, rol: Rol.patron, stokDeposu: stok);
      await tester.ensureVisible(find.text('Sayım'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sayım'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sayım Başlat'));
      await tester.pumpAndSettle();
      expect(stok.sayimId, 's1');

      await tester.tap(find.byTooltip('Sayımdan vazgeç'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sayımı sil'));
      await tester.pumpAndSettle();
      expect(stok.sayimId, isNull);
      expect(find.text('Açık sayım yok'), findsOneWidget);
    });
  });
}
