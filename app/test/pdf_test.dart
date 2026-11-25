import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:stok_cari/features/cari/cari.dart';
import 'package:stok_cari/features/cari/cari_ekstre_pdf.dart';
import 'package:stok_cari/features/kasa/kasa.dart';
import 'package:stok_cari/features/rapor/rapor.dart';
import 'package:stok_cari/features/rapor/rapor_ekrani.dart';
import 'package:stok_cari/features/rapor/rapor_pdf.dart';
import 'package:stok_cari/features/oturum/oturum.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/shared/pdf_belge.dart';

import 'yardimci.dart';

/// PDF_KLASORU verilirse üretilen dosyalar gözle kontrol için oraya yazılır
void _yaz(String ad, Uint8List veri) {
  final klasor = Platform.environment['PDF_KLASORU'];
  if (klasor != null) File('$klasor/$ad').writeAsBytesSync(veri);
}

final _rapor = RaporOzeti.json({
  'satis_toplam': 402, 'urunsuz_satis': 100, 'satis_net': 267.97, 'maliyet': 189.11,
  'brut_kar': 78.86, 'gider': 50, 'tahmini_kar': 28.86, 'nakit_giris': 442, 'nakit_cikis': 690,
  'fire_miktar': 1, 'fire_tutar': 30, 'stok_degeri': 360, 'satis_sayisi': 2,
  'gider_turleri': [{'ad': 'Kira', 'tutar': 50}],
  'en_cok_satanlar': [{'ad': 'Çiğ Süt Şişe Ğ İ ı', 'miktar': 2, 'tutar': 198, 'kar': 65}],
});

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  group('Ekstre hesabı', () {
    final hareketler = [
      CariHareketi(tarih: DateTime(2026, 10, 20), baslik: 'Tahsilat · nakit', etki: -200),
      CariHareketi(tarih: DateTime(2026, 10, 19), baslik: 'Satış (iptal)', etki: 999, iptal: true),
      CariHareketi(tarih: DateTime(2026, 10, 18), baslik: 'Satış · ürünsüz', etki: 500),
    ];

    test('Eskiden yeniye yürür, iptal edilen hareket girmez, son bakiye günceldir', () {
      final (:devir, :satirlar) = ekstreHesapla(300, hareketler);
      expect(devir, 0);
      expect(satirlar.map((s) => s.bakiye), [500, 300]);
      expect(satirlar.map((s) => s.hareket.baslik), ['Satış · ürünsüz', 'Tahsilat · nakit']);
    });

    test('Hareketler bakiyeyi açıklamıyorsa fark devir olarak görünür', () {
      final (:devir, :satirlar) = ekstreHesapla(450, hareketler);
      expect(devir, 150);
      expect(satirlar.last.bakiye, 450);
    });
  });

  test('Dosya adı Türkçe karakter ve boşluk içermez', () {
    expect(dosyaAdiParcasi('Ahmet Yılmaz / Şube-2'), 'ahmet-yilmaz-sube-2');
    expect(dosyaAdiParcasi('///'), 'kayit');
  });

  group('PDF üretimi', () {
    testWidgets('Dönem raporu üretilir', (tester) async {
      final veri = (await tester.runAsync(() => raporPdf(
            firmaAd: 'Demo Gıda Market',
            aralik: (DateTime(2026, 11, 1), DateTime(2026, 11, 4)),
            oncekiAralik: (DateTime(2026, 10, 1), DateTime(2026, 10, 4)),
            r: _rapor,
            onceki: RaporOzeti.json({'satis_toplam': 335, 'gider': 100, 'tahmini_kar': -10}),
            olusturma: DateTime(2026, 11, 4, 15, 30),
          )))!;
      expect(String.fromCharCodes(veri.take(5)), '%PDF-');
      _yaz('rapor.pdf', veri);
    });

    testWidgets('Uzun ekstre sayfalara bölünür, sıfır bakiye de üretilir', (tester) async {
      final uzun = [
        for (var i = 0; i < 120; i++)
          CariHareketi(tarih: DateTime(2026, 1, 1 + i), baslik: i.isEven ? 'Satış · ${i % 5 + 1} kalem' : 'Tahsilat · nakit', etki: i.isEven ? 1250.5 : -1000),
      ];
      final cari = Cari(id: 'c', tip: CariTip.musteri, ad: 'Ahmet Yılmaz Şğİı', telefon: '0532 000 00 00', bakiye: 15030, gecikenTutar: 500);
      final veri = (await tester.runAsync(() => ekstrePdf(firmaAd: 'Demo Gıda Market', cari: cari, hareketler: uzun, olusturma: DateTime(2026, 11, 4, 15, 30))))!;
      expect(String.fromCharCodes(veri.take(5)), '%PDF-');
      _yaz('ekstre.pdf', veri);

      final bos = (await tester.runAsync(() => ekstrePdf(
            firmaAd: 'Demo',
            cari: const Cari(id: 'c', tip: CariTip.tedarikci, ad: 'Boş Cari'),
            hareketler: const [],
            olusturma: DateTime(2026, 11, 4),
          )))!;
      expect(String.fromCharCodes(bos.take(5)), '%PDF-');
      _yaz('ekstre-bos.pdf', bos);
    });
  });

  group('PDF düğmeleri', () {
    testWidgets('Rapor ekranından PDF paylaşılır', (tester) async {
      final paylasilan = <String>[];
      await tester.pumpWidget(ProviderScope(
        retry: (_, _) => null,
        overrides: [
          raporProvider.overrideWith((ref, aralik) async => _rapor),
          profilProvider.overrideWith((ref) async => profil(Rol.patron)),
          pdfPaylasProvider.overrideWithValue((veri, ad) async {
            expect(veri, isNotEmpty);
            paylasilan.add(ad);
          }),
        ],
        child: MaterialApp(home: RaporEkrani(bugun: DateTime(2026, 11, 15))),
      ));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Raporu PDF olarak paylaş'));
        await tester.pump();
        for (var i = 0; i < 50 && paylasilan.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });
      expect(paylasilan, ['rapor-01.11.2026-15.11.2026.pdf']);
    });

    testWidgets('Müşteri detayından ekstre paylaşılır', (tester) async {
      final paylasilan = <String>[];
      await uygulamayiAc(tester, rol: Rol.patron, pdfPaylas: (veri, ad) async => paylasilan.add(ad));
      await tester.tap(find.text('Cariler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahmet Yılmaz'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Ekstreyi PDF olarak paylaş'));
        await tester.pump();
        for (var i = 0; i < 50 && paylasilan.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });
      expect(paylasilan.single, startsWith('ekstre-ahmet-yilmaz-'));
    });

    testWidgets('Depocu ekstre düğmesini görmez', (tester) async {
      await uygulamayiAc(tester, rol: Rol.depo);
      await tester.tap(find.text('Tedarikçiler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anadolu Süt Toptan'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Ekstreyi PDF olarak paylaş'), findsNothing);
    });
  });
}
