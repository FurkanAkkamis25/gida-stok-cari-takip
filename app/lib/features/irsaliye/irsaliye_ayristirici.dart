// İrsaliye okuma (9. hafta) — OCR çıktısını ürün satırlarına ayrıştırır.
//
// Akış:  fotoğraf -> OCR (ML Kit, telefonda) -> metin parçaları + konumları
//        -> satirlariBirlestir: aynı hizadaki parçalar tek satır olur
//        -> irsaliyeSatiriCoz: her satırdan ürün adı, miktar, birim, fiyat, SKT, barkod
//        -> (ekranda) ürün eşleştirme ve kullanıcı onayı
//
// Bu dosya kameradan ve veritabanından bağımsızdır; tamamı birim testlerle doğrulanır.

/// OCR'ın bulduğu bir metin parçası ve görüntüdeki konumu
class OcrParcasi {
  const OcrParcasi(this.metin, {required this.sol, required this.ust, required this.alt});

  final String metin;
  final double sol;
  final double ust;
  final double alt;

  double get orta => (ust + alt) / 2;
  double get yukseklik => alt - ust;
}

/// Aynı yatay hizadaki parçaları soldan sağa birleştirerek satırları oluşturur.
/// İrsaliyelerde sütunlar (ürün, miktar, fiyat) OCR'da ayrı blok olarak gelir;
/// dikey ortaları yakın olan parçalar aynı tablo satırına aittir.
List<String> satirlariBirlestir(List<OcrParcasi> parcalar) {
  if (parcalar.isEmpty) return const [];
  final yukseklikler = parcalar.map((p) => p.yukseklik).toList()..sort();
  final tolerans = yukseklikler[yukseklikler.length ~/ 2] * 0.6;

  final sirali = [...parcalar]..sort((a, b) => a.orta.compareTo(b.orta));
  final gruplar = <List<OcrParcasi>>[];
  for (final p in sirali) {
    final son = gruplar.isEmpty ? null : gruplar.last;
    final sonOrta = son == null ? null : son.map((x) => x.orta).reduce((a, b) => a + b) / son.length;
    if (sonOrta != null && (p.orta - sonOrta).abs() <= tolerans) {
      son!.add(p);
    } else {
      gruplar.add([p]);
    }
  }
  return [
    for (final g in gruplar) (g..sort((a, b) => a.sol.compareTo(b.sol))).map((p) => p.metin.trim()).join('  '),
  ];
}

/// İrsaliyedeki birim. Koli, ürün kartındaki koli barkodu çarpanı bilinmediği için ayrı tutulur.
enum IrsaliyeBirimi { adet, kg, lt, koli }

class IrsaliyeSatiri {
  const IrsaliyeSatiri({
    required this.hamMetin,
    required this.urunAdi,
    required this.miktar,
    required this.birim,
    this.birimFiyat,
    this.tutar,
    this.skt,
    this.barkod,
  });

  final String hamMetin;

  /// Eşleştirmede kullanılan, sayı ve fiyatlardan arındırılmış ürün metni
  final String urunAdi;
  final double miktar;
  final IrsaliyeBirimi birim;
  final double? birimFiyat;
  final double? tutar;
  final DateTime? skt;
  final String? barkod;

  @override
  String toString() => 'IrsaliyeSatiri($urunAdi, $miktar ${birim.name}, $birimFiyat, $tutar, $skt, $barkod)';
}

// Ürün satırı olmayan başlık / dip satırları
final _atlanacak = RegExp(
  r'\b(TOPLAM|ARA TOPLAM|GENEL|KDV|MATRAH|IRSALIYE|FATURA|VERGI|V\.D|VKN|TCKN|ADRES|TEL|FAKS|SAYIN|SEVK|TESLIM|IMZA|KASE|SIRA|ACIKLAMA|BELGE|DUZENLEME|SAYFA)\b',
);

// Miktar + birim: "24 AD", "5 KG", "1,5 KG", "3 KOLİ", e-irsaliye kodları C62/NIU/KGM/LTR
final _miktarBirim = RegExp(
  r'(?<![\d,.])(\d+(?:[.,]\d+)?)\s*(ADET|AD\.?|C62|NIU|PK|PAKET|SISE|KGM|KG|LTR|LITRE|LT|L|KOLI|KL)(?![A-Z])',
);

// Türk para biçimi: 1.234,56 veya 30,00
final _tutar = RegExp(r'(?<![\d.,])(\d{1,3}(?:\.\d{3})+|\d+),(\d{2})(?![\d])');

final _tarih = RegExp(r'(?<!\d)(\d{1,2})[./-](\d{1,2})[./-](\d{4}|\d{2})(?!\d)');
final _barkod = RegExp(r'(?<!\d)(\d{13}|\d{8})(?!\d)');
final _kdvYuzde = RegExp(r'%\s*\d{1,2}|\d{1,2}\s*%');
final _siraNo = RegExp(r'^\s*\d{1,3}\s*[.)-]?\s+');

/// Karşılaştırma için: büyük harf, Türkçe karakterler sade
String _sade(String s) => s
    .toUpperCase()
    .replaceAll('İ', 'I')
    .replaceAll('Ğ', 'G')
    .replaceAll('Ü', 'U')
    .replaceAll('Ş', 'S')
    .replaceAll('Ö', 'O')
    .replaceAll('Ç', 'C')
    .replaceAll('ı', 'I');

IrsaliyeBirimi _birim(String kod) => switch (kod.replaceAll('.', '')) {
      'KG' || 'KGM' => IrsaliyeBirimi.kg,
      'LT' || 'LTR' || 'LITRE' || 'L' => IrsaliyeBirimi.lt,
      'KOLI' || 'KL' => IrsaliyeBirimi.koli,
      _ => IrsaliyeBirimi.adet,
    };

double _sayi(String s) => double.parse(s.replaceAll('.', '').replaceAll(',', '.'));

DateTime? _tarihCoz(RegExpMatch m) {
  final gun = int.parse(m.group(1)!);
  final ay = int.parse(m.group(2)!);
  var yil = int.parse(m.group(3)!);
  if (yil < 100) yil += 2000;
  if (ay < 1 || ay > 12 || gun < 1 || gun > 31) return null;
  final t = DateTime(yil, ay, gun);
  return t.month == ay ? t : null; // 31.02 gibi geçersiz tarihler
}

/// Bir satırı ürün satırı olarak çözer. Miktar bulunamayan veya başlık/dip olan satırlar null döner.
IrsaliyeSatiri? irsaliyeSatiriCoz(String satir) {
  var s = _sade(satir).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.isEmpty || _atlanacak.hasMatch(s)) return null;

  // Barkod ve tarih önce çıkarılır; içlerindeki rakamlar miktar/fiyat sanılmasın
  final barkod = _barkod.firstMatch(s)?.group(1);
  if (barkod != null) s = s.replaceFirst(barkod, ' ');
  DateTime? skt;
  final tarih = _tarih.firstMatch(s);
  if (tarih != null) {
    skt = _tarihCoz(tarih);
    s = s.replaceRange(tarih.start, tarih.end, ' ');
  }
  s = s.replaceAll(RegExp(r'\bSKT\b|\bS\.K\.T\.?|\bTETT\b'), ' ').replaceAll(_kdvYuzde, ' ');

  // Fiyatlar: ilki birim fiyat, sonuncusu satır tutarı
  final fiyatlar = _tutar.allMatches(s).toList();
  final degerler = [for (final f in fiyatlar) _sayi('${f.group(1)},${f.group(2)}')];
  for (final f in fiyatlar.reversed) {
    s = s.replaceRange(f.start, f.end, ' ');
  }

  // Ürün adında da ölçü geçebilir ("SÜT 1 LT ... 24 AD"): son miktar asıl miktardır
  final miktarlar = _miktarBirim.allMatches(s).toList();
  if (miktarlar.isEmpty) return null;
  final mb = miktarlar.last;
  final miktar = _sayi(mb.group(1)!);
  if (miktar <= 0) return null;
  final birim = _birim(mb.group(2)!);
  s = s.replaceRange(mb.start, mb.end, ' ');

  final ad = s
      .replaceFirst(_siraNo, '')
      .replaceAll(RegExp(r'[|*_:;]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (ad.length < 2 || !RegExp('[A-Z]').hasMatch(ad)) return null;

  // Tek fiyat okunduysa birim fiyat kabul edilir (irsaliyelerde birim fiyat sütunu tutardan önce gelir)
  final birimFiyat = degerler.isEmpty ? null : degerler.first;
  final tutar = degerler.length >= 2 ? degerler.last : null;

  return IrsaliyeSatiri(
    hamMetin: satir.trim(),
    urunAdi: ad,
    miktar: miktar,
    birim: birim,
    birimFiyat: birimFiyat,
    tutar: tutar,
    skt: skt,
    barkod: barkod,
  );
}

/// Tüm metni (satır satır) çözer; ürün satırı olmayanları atlar
List<IrsaliyeSatiri> irsaliyeCoz(Iterable<String> satirlar) => [
      for (final s in satirlar) ?irsaliyeSatiriCoz(s),
    ];

const _olculer = {'kg', 'g', 'gr', 'ml', 'lt', 'l', 'cl'};

/// Yeni ürün kartı için okunur ad: "GÜNLÜK SÜT 1 LT" -> "Günlük Süt 1 lt". Eşleştirme metni
/// Türkçe harfleri sadeleştirdiği için asıl yazım satırın kendisinden alınır.
String urunAdiOner(IrsaliyeSatiri r) {
  final ham = r.hamMetin.split(RegExp(r'[\s|*_:;]+')).where((k) => k.isNotEmpty).toList();
  final kelimeler = <String>[];
  var i = 0;
  for (final k in r.urunAdi.split(' ')) {
    final j = ham.indexWhere((h) => _sade(h) == k, i);
    kelimeler.add(j < 0 ? k : ham[j]);
    if (j >= 0) i = j + 1;
  }
  String duzelt(String k) {
    final kucuk = k.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();
    if (_olculer.contains(kucuk) || RegExp(r'^\d').hasMatch(kucuk) || kucuk.isEmpty) return kucuk;
    final ilk = switch (kucuk[0]) { 'i' => 'İ', 'ı' => 'I', final h => h.toUpperCase() };
    return ilk + kucuk.substring(1);
  }

  return kelimeler.map(duzelt).join(' ');
}
