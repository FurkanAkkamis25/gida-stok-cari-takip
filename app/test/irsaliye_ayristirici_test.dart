import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/features/irsaliye/irsaliye_ayristirici.dart';

void main() {
  group('Satır çözme', () {
    test('Tipik satır: sıra no, ad, miktar, birim fiyat, tutar', () {
      final r = irsaliyeSatiriCoz('1  GÜNLÜK SÜT 1 LT   24 AD   30,00   720,00')!;
      expect(r.urunAdi, 'GUNLUK SUT 1 LT'); // ürün adındaki ölçü korunur, miktar sanılmaz
      expect((r.miktar, r.birim), (24, IrsaliyeBirimi.adet));
      expect((r.birimFiyat, r.tutar), (30.0, 720.0));
    });

    test('Kilogramla satılan ürün ve binlik ayırıcılı tutar', () {
      final r = irsaliyeSatiriCoz('BEYAZ PEYNİR TAM YAĞLI 12,5 KG 180,00 2.250,00')!;
      expect((r.urunAdi, r.miktar, r.birim), ('BEYAZ PEYNIR TAM YAGLI', 12.5, IrsaliyeBirimi.kg));
      expect((r.birimFiyat, r.tutar), (180.0, 2250.0));
    });

    test('SKT ve barkod ayrıştırılır, ürün adına karışmaz', () {
      final r = irsaliyeSatiriCoz('8690000000011 YOĞURT 1KG SKT:15.11.2026 12 ADET 55,00 660,00')!;
      expect(r.barkod, '8690000000011');
      expect(r.skt, DateTime(2026, 11, 15));
      expect((r.urunAdi, r.miktar), ('YOGURT 1KG', 12));
    });

    test('e-İrsaliye birim kodları (C62 = adet, KGM = kg)', () {
      expect(irsaliyeSatiriCoz('AYRAN 200ML 48 C62 8,00 384,00')!.birim, IrsaliyeBirimi.adet);
      expect(irsaliyeSatiriCoz('SİYAH ZEYTİN 10 KGM 120,00 1.200,00')!.birim, IrsaliyeBirimi.kg);
    });

    test('Koli ayrı birim olarak tanınır', () {
      final r = irsaliyeSatiriCoz('AYÇİÇEK YAĞI 1 LT 3 KOLİ 840,00 2.520,00')!;
      expect((r.miktar, r.birim), (3, IrsaliyeBirimi.koli));
    });

    test('KDV yüzdesi fiyat veya miktar sanılmaz', () {
      final r = irsaliyeSatiriCoz('PİRİNÇ BALDO 1 KG  %1  10 AD  45,00  450,00')!;
      expect((r.urunAdi, r.miktar, r.birimFiyat), ('PIRINC BALDO 1 KG', 10, 45.0));
    });

    test('Tek fiyat okunursa birim fiyat kabul edilir', () {
      final r = irsaliyeSatiriCoz('KAŞAR TAZE 500G 6 AD 140,00')!;
      expect((r.birimFiyat, r.tutar), (140.0, null));
    });

    test('İki haneli yıl ve geçersiz tarih', () {
      expect(irsaliyeSatiriCoz('SÜT 10 AD 01/12/26')!.skt, DateTime(2026, 12, 1));
      expect(irsaliyeSatiriCoz('SÜT 10 AD 31.02.2026')!.skt, isNull);
    });
  });

  group('Ürün satırı olmayanlar atlanır', () {
    for (final satir in [
      'SEVK İRSALİYESİ',
      'İrsaliye No: A-2026-000123   Tarih: 03.11.2026',
      'SAYIN: DEMO GIDA MARKET',
      'Ara Toplam  4.770,00',
      'KDV %1  47,70',
      'GENEL TOPLAM 4.817,70',
      'Teslim Eden  İmza',
      'ÜRÜN ADI   MİKTAR   BİRİM FİYAT   TUTAR',
      '',
      '30,00 720,00', // ürün adı yok
    ]) {
      test('"$satir"', () => expect(irsaliyeSatiriCoz(satir), isNull));
    }
  });

  group('Satır birleştirme (OCR konumlarından)', () {
    test('Ayrı sütun blokları aynı satırda birleşir, satırlar yukarıdan aşağı sıralanır', () {
      final parcalar = [
        // 2. satırın sütunları (karışık sırada)
        const OcrParcasi('720,00', sol: 400, ust: 52, alt: 70),
        const OcrParcasi('YOĞURT 1KG', sol: 10, ust: 50, alt: 68),
        const OcrParcasi('12 AD', sol: 200, ust: 51, alt: 69),
        // 1. satır
        const OcrParcasi('GÜNLÜK SÜT 1 LT', sol: 10, ust: 10, alt: 28),
        const OcrParcasi('24 AD', sol: 200, ust: 12, alt: 30),
      ];
      expect(satirlariBirlestir(parcalar), ['GÜNLÜK SÜT 1 LT  24 AD', 'YOĞURT 1KG  12 AD  720,00']);
    });

    test('Uçtan uca: OCR parçalarından ürün satırlarına', () {
      final satirlar = satirlariBirlestir(const [
        OcrParcasi('SEVK İRSALİYESİ', sol: 100, ust: 0, alt: 20),
        OcrParcasi('AYRAN 200ML', sol: 10, ust: 40, alt: 58),
        OcrParcasi('48 AD', sol: 200, ust: 41, alt: 59),
        OcrParcasi('8,00', sol: 300, ust: 40, alt: 58),
        OcrParcasi('384,00', sol: 400, ust: 40, alt: 58),
        OcrParcasi('GENEL TOPLAM 384,00', sol: 250, ust: 90, alt: 108),
      ]);
      final urunler = irsaliyeCoz(satirlar);
      expect(urunler.length, 1);
      expect((urunler.single.urunAdi, urunler.single.miktar, urunler.single.tutar), ('AYRAN 200ML', 48, 384.0));
    });
  });
}
