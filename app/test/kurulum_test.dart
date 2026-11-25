import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/cari/cari.dart';
import 'package:stok_cari/features/kurulum/aktarim.dart';
import 'package:stok_cari/features/kurulum/kurulum_deposu.dart';
import 'package:stok_cari/features/kurulum/tablo_oku.dart';
import 'package:stok_cari/features/oturum/profil.dart';

import 'yardimci.dart';

Uint8List _bayt(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  AktarimSonucu urun(List<List<String>> t) => urunleriHazirla(t, basliklariTani(t, AktarimTuru.urun));
  AktarimSonucu cari(List<List<String>> t, {CariTip? tip}) =>
      carileriHazirla(t, basliklariTani(t, AktarimTuru.cari), varsayilanTip: tip);

  group('Dosya okuma', () {
    test('Şablon yazılıp geri okunur', () {
      for (final tur in AktarimTuru.values) {
        expect(dosyaOku('a.xlsx', xlsxYaz(tur.sablon)).map((s) => s.join('|').replaceAll(RegExp(r'\|+$'), '')),
            tur.sablon.map((s) => s.join('|').replaceAll(RegExp(r'\|+$'), '')));
      }
    });

    test('CSV: noktalı virgül, tırnak içi ayraç ve satır sonu, BOM', () {
      expect(metinOku('Ad;Fiyat\r\n"Süt; 1 L";"12,50"\r\n;\r\n"iki ""tırnak""";3'), [
        ['Ad', 'Fiyat'],
        ['Süt; 1 L', '12,50'],
        ['iki "tırnak"', '3'],
      ]);
      expect(dosyaOku('a.csv', _bayt('﻿Ad,Stok\nSüt,3')).first.first, 'Ad');
    });

    test('Windows-1254 Türkçe harfler', () {
      final b = Uint8List.fromList([0x41, 0x64, 0x0A, 0xDE, 0x65, 0x6B, 0x65, 0x72, 0x20, 0xFD, 0xF0, 0xDD]);
      expect(dosyaOku('a.csv', b)[1].first, 'Şeker ığİ');
    });

    test('Eski .xls ve bozuk dosya anlaşılır hata verir', () {
      expect(() => dosyaOku('a.xls', Uint8List.fromList([0xD0, 0xCF, 0x11])), throwsA(isA<TabloHatasi>()));
      expect(() => dosyaOku('a.xlsx', Uint8List.fromList([0x50, 0x4B, 1, 2])), throwsA(isA<TabloHatasi>()));
    });
  });

  group('Ürün hazırlama', () {
    test('Başlık üstteki satırları atlar ve başka programların adlarını tanır', () {
      final s = urun([
        ['STOK RAPORU'],
        ['Stok Adı', 'Barkodu', 'Satış Fiyatı 1', 'Miktar'],
        ['Süt', '8690000000028', '1.250,50 TL', '24'],
      ]);
      expect(s.hatalar, isEmpty);
      expect(s.kayitlar.single, containsPair('satis_fiyati', 1250.5));
      expect(s.kayitlar.single['partiler'], [
        {'miktar': 24.0},
      ]);
    });

    test('Aynı ürünün farklı SKT satırları tek üründe iki parti olur', () {
      final s = urun([
        ['Ürün Adı', 'Barkod', 'Stok', 'SKT'],
        ['Süt', '1', '10', '31.12.2027'],
        ['Süt', '1', '5', '46387'],
        ['SÜT', '', '2', '2028-01-15'],
      ]);
      final p = s.kayitlar.single['partiler']! as List;
      expect(p.map((e) => (e as Map)['skt']), ['2027-12-31', '2026-12-31', '2028-01-15']);
    });

    test('Hatalı satırlar nedeniyle birlikte ayrılır, diğerleri aktarılır', () {
      final s = urun([
        ['Ürün Adı', 'Barkod', 'Birim', 'Satış Fiyatı', 'Stok', 'SKT'],
        ['Süt', '8,69E+12', '', '', '', ''],
        ['Yağ', '', 'koli', '', '', ''],
        ['Un', '', '', 'abc', '', ''],
        ['Tuz', '', '', '', '-5', ''],
        ['Pirinç', '', '', '', '1', '31.02.2027'],
        ['', '123', '', '', '', ''],
        ['Peynir', '', 'KG', '260', '1.250', ''],
      ]);
      expect(s.hatalar, hasLength(6));
      expect(s.hatalar.first, startsWith('2. satır (Süt): barkod'));
      expect((s.kayitlar.single['partiler']! as List).single, {'miktar': 1.25}); // kg'da nokta ondalık
    });

    test('Excel yüzde biçimli KDV', () {
      final s = urun([
        ['Ürün Adı', 'KDV'],
        ['Süt', '0,1'],
        ['Un', '%20'],
      ]);
      expect(s.kayitlar.map((k) => k['kdv_orani']), [10, 20]);
    });
  });

  group('Cari hazırlama', () {
    test('Tedarikçinin borcu eksi gönderilir; tür yoksa seçilen kullanılır', () {
      final s = cari([
        ['Ad', 'Tür', 'Bakiye', 'Vade Günü'],
        ['Ahmet', 'Müşteri', '1.500', '15 gün'],
        ['Toptancı', 'Tedarikçi', '8000', ''],
        ['Belirsiz', '', '5', ''],
      ]);
      expect(s.kayitlar.map((k) => k['bakiye']), [1500, -8000]);
      expect(s.kayitlar.first['vade_gun'], 15);
      expect(s.hatalar.single, contains('müşteri veya tedarikçi'));
      final m = cari([
        ['Cari Adı', 'Borç'],
        ['Ayşe', '20'],
      ], tip: CariTip.musteri);
      expect(m.kayitlar.single['tip'], 'musteri');
    });

    test('Ayırt edilemeyen aynı adlar reddedilir, telefonu farklı olanlar kabul edilir', () {
      final s = cari([
        ['Ad', 'Telefon', 'Bakiye'],
        ['Ahmet', '0555 111 11 11', '1'],
        ['Ahmet', '05552222222', '2'],
        ['Ahmet', '', '3'],
        ['Veli', '', '4'],
        ['VELİ', '', '5'],
      ], tip: CariTip.musteri);
      expect(s.kayitlar.map((k) => k['bakiye']), [1, 2, 4]);
      expect(s.hatalar, hasLength(2));
    });
  });

  group('Ekranlar', () {
    const yeni = KurulumDurumu(urun: 2);

    Future<void> ac(WidgetTester t, SahteKurulumDeposu d, {Future<(String, Uint8List)?> Function()? dosya, Size ekran = const Size(412, 915)}) async {
      await uygulamayiAc(t, rol: Rol.patron, kurulumDeposu: d, dosyaSec: dosya, ekran: ekran);
      await t.tap(find.text('İlk kurulumu tamamlayın'));
      await t.pumpAndSettle();
    }

    Future<void> dokun(WidgetTester t, Finder f) async {
      await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    testWidgets('Kart yalnızca kurulumu bitmemiş yöneticiye görünür', (t) async {
      await uygulamayiAc(t, rol: Rol.patron);
      expect(find.text('İlk kurulumu tamamlayın'), findsNothing);
      await t.pumpWidget(const SizedBox());
      await uygulamayiAc(t, rol: Rol.satis, kurulumDeposu: SahteKurulumDeposu(durumu: yeni));
      expect(find.text('İlk kurulumu tamamlayın'), findsNothing);
    });

    testWidgets('Excel: önizleme, hata listesi ve 200\'lük parçalarla aktarım', (t) async {
      final d = SahteKurulumDeposu(durumu: yeni);
      final satirlar = ['Ürün Adı;Stok', 'Bozuk;abc', 'ÖRNEK Süt (silin);1', for (var i = 0; i < 450; i++) 'Ürün $i;$i'];
      await ac(t, d, dosya: () async => ('liste.csv', _bayt(satirlar.join('\n'))));
      await t.tap(find.text('Excel\'den aktar (önerilen)'));
      await t.pumpAndSettle();
      await t.tap(find.text('Excel veya CSV dosyası seç'));
      await t.pumpAndSettle();
      expect(find.text('450 ürün aktarılacak'), findsOneWidget);
      expect(find.text('1 satır aktarılmayacak'), findsOneWidget);
      expect(d.urunler, isEmpty);
      await t.tap(find.text('Aktar'));
      await t.pumpAndSettle();
      expect(d.parcalar, [200, 200, 50]);
      expect(find.text('Aktarım tamamlandı'), findsOneWidget);
    });

    testWidgets('Ürün tek tek girilir ve form sıradakine boşalır; kayıtlı ürün reddedilir', (t) async {
      final d = SahteKurulumDeposu(durumu: yeni);
      await ac(t, d);
      await t.tap(find.text('Raf raf okutarak gir'));
      await t.pumpAndSettle();
      Finder alan(String e) => find.widgetWithText(TextField, e);
      await t.enterText(alan('Ürün adı'), 'Bal');
      await t.enterText(alan('Satış fiyatı (₺)'), '250');
      await t.enterText(alan('Eldeki stok (ad)'), '6');
      await t.enterText(alan('SKT'), '31.12.2027');
      await t.tap(find.text('Kaydet ve Sıradakine Geç'));
      await t.pumpAndSettle();
      expect(d.urunler.single['partiler'], [
        {'miktar': 6.0, 'skt': '2027-12-31'},
      ]);
      expect(find.text('Ürün Gir · 1 eklendi'), findsOneWidget);
      await t.enterText(alan('Ürün adı'), 'beyaz peynir');
      await t.tap(find.text('Kaydet ve Sıradakine Geç'));
      await t.pumpAndSettle();
      expect(d.urunler, hasLength(1));
    });

    testWidgets('Kayıtlı ürüne iki SKT ile açılış stoğu', (t) async {
      final d = SahteKurulumDeposu(durumu: yeni);
      await ac(t, d);
      await dokun(t, find.text('Kayıtlı ürünlerin stoğunu gir'));
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ListTile, 'Beyaz Peynir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Farklı SKT ekle'));
      await t.pumpAndSettle();
      final alanlar = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
      for (final (i, m) in ['2,5', '31.12.2027', '1.250', '15.01.2028'].indexed) {
        await t.enterText(alanlar.at(i), m);
      }
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();
      expect(d.stoklar.single.$2, [
        {'miktar': 2.5, 'skt': '2027-12-31'},
        {'miktar': 1.25, 'skt': '2028-01-15'},
      ]);
    });

    testWidgets('Tedarikçi borcu eksi bakiye olarak yazılır', (t) async {
      final d = SahteKurulumDeposu(durumu: yeni);
      await ac(t, d);
      await dokun(t, find.text('Veresiye defterinden gir'));
      await t.tap(find.text('Tedarikçiler'));
      await t.pumpAndSettle();
      await t.tap(find.text('Tedarikçi ekle'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Ad'), 'Yeni Toptancı');
      await t.enterText(find.widgetWithText(TextField, 'Sizin borcunuz (₺)'), '1.200');
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();
      expect(d.bakiyeler.single, ('yeni', -1200.0));
    });

    testWidgets('Stok girmeden başlama onay ister; kasa ve bitirme kaydedilir', (t) async {
      final d = SahteKurulumDeposu(durumu: yeni);
      await ac(t, d);
      await dokun(t, find.text('Stok girmeden başla'));
      expect(d.eksiStok, isNull);
      await t.tap(find.text('Başla'));
      await t.pumpAndSettle();
      expect(d.eksiStok, isTrue);
      await dokun(t, find.text('Kasa ve bankadaki parayı gir'));
      await t.enterText(find.widgetWithText(TextField, 'Kasadaki nakit (₺)'), '1.500');
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();
      expect(d.kasa, (1500.0, 0.0));
      await t.pump(const Duration(seconds: 10)); // bildirim düğmenin üstünden kalksın
      await t.pumpAndSettle();
      await dokun(t, find.text('Kurulumu Bitir'));
      expect(d.durumu.tamam, isTrue);
      expect(find.text('İlk kurulumu tamamlayın'), findsNothing);
    });

    testWidgets('Masaüstünde ve dar telefonda taşma olmaz', (t) async {
      for (final boyut in const [Size(1280, 800), Size(340, 640)]) {
        final d = SahteKurulumDeposu(durumu: yeni);
        await ac(t, d, ekran: boyut, dosya: () async => ('a.xlsx', xlsxYaz(AktarimTuru.cari.sablon)));
        await dokun(t, find.text('Excel\'den aktar'));
        await t.tap(find.text('Excel veya CSV dosyası seç'));
        await t.pumpAndSettle();
        expect(find.text('0 kişi / firma aktarılacak'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      }
    });
  });
}
