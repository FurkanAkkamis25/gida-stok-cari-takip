enum Rol {
  patron('Yönetici'),
  satis('Satış Elemanı'),
  depo('Depocu');

  const Rol(this.etiket);
  final String etiket;

  static Rol oku(String deger) => Rol.values.byName(deger);

  /// Fiyat görme yetkileri (veritabanındaki urun_gorunum ile aynı kural)
  bool get alisFiyatiGorur => this == patron;
  bool get satisFiyatiGorur => this == patron || this == satis;
  bool get paraGorur => this == patron || this == satis;
}

/// Giriş yapan kullanıcının firma ve rol bilgisi.
class Profil {
  const Profil({
    required this.id,
    required this.adSoyad,
    required this.rol,
    required this.firmaId,
    required this.firmaAd,
  });

  final String id;
  final String adSoyad;
  final Rol rol;
  final String firmaId;
  final String firmaAd;

  factory Profil.json(Map<String, dynamic> j) => Profil(
        id: j['id'] as String,
        adSoyad: j['ad_soyad'] as String,
        rol: Rol.oku(j['rol'] as String),
        firmaId: j['firma']['id'] as String,
        firmaAd: j['firma']['ad'] as String,
      );
}
