import '../urun/urun.dart';

/// Stokta kalanı olan bir parti (lot)
class Lot {
  const Lot({required this.id, required this.urunId, required this.lotNo, required this.kalan, this.skt});

  final String id;
  final String urunId;
  final String lotNo;
  final DateTime? skt;
  final double kalan;

  bool get sktGecti {
    if (skt == null) return false;
    final b = DateTime.now();
    return skt!.isBefore(DateTime(b.year, b.month, b.day));
  }

  factory Lot.json(Map<String, dynamic> j) => Lot(
        id: j['lot_id'] as String,
        urunId: j['urun_id'] as String,
        lotNo: j['lot_no'] as String,
        skt: j['skt'] == null ? null : DateTime.parse(j['skt'] as String),
        kalan: (j['kalan'] as num).toDouble(),
      );
}

/// FEFO sırası: SKT'si en yakın önce, SKT'siz en sona
int fefoSirasi(Lot a, Lot b) {
  if (a.skt == null && b.skt == null) return 0;
  if (a.skt == null) return 1;
  if (b.skt == null) return -1;
  return a.skt!.compareTo(b.skt!);
}

enum FireNeden {
  sktGecti('SKT geçti', 'skt_gecti'),
  bozuldu('Bozuldu', 'bozuldu'),
  hasarli('Kırık / hasarlı', 'hasarli'),
  kayip('Kayıp', 'kayip'),
  diger('Diğer', 'diger');

  const FireNeden(this.etiket, this.veritabaniAdi);
  final String etiket;

  /// Veritabanındaki fire_neden enum değeri
  final String veritabaniAdi;
}

/// Açık sayımdaki bir satır
class SayimKalemi {
  const SayimKalemi({required this.urunId, required this.sayilan});
  final String urunId;
  final double sayilan;
}

/// Bir fire girişi; birden çok partiden düşmüş olabilir
class FireKaydi {
  const FireKaydi({required this.id, required this.urunId, required this.urunAd, required this.birim, required this.miktar, required this.neden, required this.tarih, this.geriAlindi = false});

  /// Girişin satırlarından biri; geri alırken hepsi birlikte geri alınır
  final String id;
  final String urunId;
  final String urunAd;
  final Birim birim;
  final double miktar;
  final FireNeden neden;
  final DateTime tarih;
  final bool geriAlindi;

  static List<FireKaydi> grupla(List<Map<String, dynamic>> satirlar) {
    final gruplar = <(String, String), FireKaydi>{};
    for (final s in satirlar) {
      final anahtar = (s['urun_id'] as String, s['tarih'] as String);
      final onceki = gruplar[anahtar];
      gruplar[anahtar] = FireKaydi(
        id: s['id'] as String,
        urunId: s['urun_id'] as String,
        urunAd: s['urun']['ad'] as String,
        birim: Birim.values.byName(s['urun']['birim'] as String),
        miktar: (onceki?.miktar ?? 0) - (s['miktar'] as num),
        neden: FireNeden.values.firstWhere((n) => n.veritabaniAdi == s['fire_nedeni']),
        tarih: DateTime.parse(s['tarih'] as String).toLocal(),
        geriAlindi: s['geri_alindi'] != null,
      );
    }
    return gruplar.values.toList();
  }
}

class GecmisSayim {
  const GecmisSayim({required this.id, required this.tarih, required this.urunSayisi, this.geriAlindi = false});
  final String id;
  final DateTime tarih;
  final int urunSayisi;
  final bool geriAlindi;

  factory GecmisSayim.json(Map<String, dynamic> j) => GecmisSayim(
        id: j['id'] as String,
        tarih: DateTime.parse(j['tarih'] as String).toLocal(),
        urunSayisi: (j['sayim_kalemi'] as List).length,
        geriAlindi: j['durum'] == 'geri_alindi',
      );
}
