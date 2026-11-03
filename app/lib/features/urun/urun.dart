enum Birim {
  adet('Adet', 'ad'),
  kg('Kilogram', 'kg'),
  lt('Litre', 'lt');

  const Birim(this.etiket, this.kisa);
  final String etiket;
  final String kisa;
}

class Urun {
  const Urun({
    this.id,
    required this.ad,
    this.kategoriId,
    this.birim = Birim.adet,
    this.kdvOrani = 1,
    this.alisFiyati,
    this.satisFiyati,
    this.kritikStok = 0,
    this.sktTakibi = true,
    this.sikKullanilan = false,
    this.stok = 0,
    this.aktif = true,
  });

  final String? id;
  final String ad;
  final String? kategoriId;
  final Birim birim;
  final double kdvOrani;

  /// Rolü görmeye yetkili değilse null gelir (urun_gorunum)
  final double? alisFiyati;
  final double? satisFiyati;
  final double kritikStok;
  final bool sktTakibi;
  final bool sikKullanilan;
  final double stok;

  /// false: arşivlenmiş; listelerde ve satışta görünmez, geçmişi korunur
  final bool aktif;

  bool get kritikte => stok <= kritikStok;

  factory Urun.json(Map<String, dynamic> j) => Urun(
        id: j['id'] as String,
        ad: j['ad'] as String,
        kategoriId: j['kategori_id'] as String?,
        birim: Birim.values.byName(j['birim'] as String),
        kdvOrani: (j['kdv_orani'] as num).toDouble(),
        alisFiyati: (j['alis_fiyati'] as num?)?.toDouble(),
        satisFiyati: (j['satis_fiyati'] as num?)?.toDouble(),
        kritikStok: (j['kritik_stok'] as num).toDouble(),
        sktTakibi: j['skt_takibi'] as bool,
        sikKullanilan: j['sik_kullanilan'] as bool,
        stok: ((j['stok'] ?? 0) as num).toDouble(),
        aktif: (j['aktif'] ?? true) as bool,
      );

  /// Veritabanına yazılacak alanlar. Null fiyatlar gönderilmez (yetkisiz rol değiştiremez).
  Map<String, dynamic> yazilacak(String firmaId) => {
        'firma_id': firmaId,
        'ad': ad.trim(),
        'kategori_id': kategoriId,
        'birim': birim.name,
        'kdv_orani': kdvOrani,
        'alis_fiyati': ?alisFiyati,
        'satis_fiyati': ?satisFiyati,
        'kritik_stok': kritikStok,
        'skt_takibi': sktTakibi,
        'sik_kullanilan': sikKullanilan,
      };
}

class UrunBarkod {
  const UrunBarkod({this.id, required this.barkod, this.carpan = 1, this.aciklama});

  final String? id;
  final String barkod;

  /// Bu barkod okutulunca eklenecek temel birim miktarı (koli = 12 adet gibi)
  final double carpan;
  final String? aciklama;

  factory UrunBarkod.json(Map<String, dynamic> j) => UrunBarkod(
        id: j['id'] as String,
        barkod: j['barkod'] as String,
        carpan: (j['carpan'] as num).toDouble(),
        aciklama: j['aciklama'] as String?,
      );
}

class Kategori {
  const Kategori({required this.id, required this.ad});
  final String id;
  final String ad;

  factory Kategori.json(Map<String, dynamic> j) =>
      Kategori(id: j['id'] as String, ad: j['ad'] as String);
}
