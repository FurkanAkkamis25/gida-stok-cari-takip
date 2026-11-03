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
