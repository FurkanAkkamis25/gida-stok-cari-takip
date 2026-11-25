/// Çalışana verilebilen yetkiler. Asıl denetim veritabanındadır (yetki fonksiyonu);
/// buradaki yalnızca neyin gösterileceğini belirler.
enum Yetki {
  satis('satis', 'Satış', 'Satış ve satış iadesi yapar, satış fiyatlarını görür'),
  kasa('kasa', 'Kasa', 'Tahsilat, ödeme ve gider girer; kasayı ve veresiye bakiyelerini görür'),
  depo('depo', 'Depo', 'Mal kabul, fire, sayım ve malzeme çıkışı yapar'),
  alisFiyati('alis_fiyati', 'Alış fiyatları', 'Ürünlerin alış fiyatını görür'),
  urun('urun', 'Ürün düzenleme', 'Ürün kartını ve fiyatları değiştirir, ürün arşivler'),
  iptal('iptal', 'İptal', 'Görebildiği kayıtları iptal eder, yanlış işlemi geri alır'),
  rapor('rapor', 'Raporlar', 'Kârı, giderleri ve dönem raporlarını görür'),
  personel('personel', 'Personel', 'Personel kartlarını, maaş ve avansları yönetir');

  const Yetki(this.kod, this.etiket, this.aciklama);
  final String kod;
  final String etiket;
  final String aciklama;
}

/// Hazır roller ve işletmenin kendi tanımladığı roller
class Rol {
  const Rol._(this.ad, this.etiket, this.yetkiler, {this.id});

  /// Veritabanındaki tür: patron, satis, depo, ozel
  final String ad;
  final String etiket;
  final Set<Yetki> yetkiler;

  /// Özel rolün kimliği
  final String? id;

  static const patron = Rol._('patron', 'Yönetici', {});
  static const satis = Rol._('satis', 'Satış Elemanı', {Yetki.satis, Yetki.kasa});
  static const depo = Rol._('depo', 'Depocu', {Yetki.depo});
  static const hazir = [patron, satis, depo];

  factory Rol.ozel({required String id, required String etiket, required Set<Yetki> yetkiler}) =>
      Rol._('ozel', etiket, yetkiler, id: id);

  factory Rol.ozelJson(Map<String, dynamic> j) => Rol.ozel(
        id: j['id'] as String,
        etiket: j['ad'] as String,
        yetkiler: {
          for (final kod in (j['yetkiler'] as List).cast<String>()) ...Yetki.values.where((y) => y.kod == kod),
        },
      );

  /// Hazır rol değilse [ozeller] içinden kimliğiyle bulunur; bulunamayan rolün yetkisi yoktur
  static Rol oku(String ad, {String? rolId, List<Rol> ozeller = const []}) =>
      hazir.where((r) => r.ad == ad).firstOrNull ??
      ozeller.where((r) => r.id == rolId).firstOrNull ??
      Rol._('ozel', 'Çalışan', const {}, id: rolId);

  bool get yonetici => ad == 'patron';
  bool get ozelMi => ad == 'ozel';
  bool yapar(Yetki y) => yonetici || yetkiler.contains(y);

  /// Fiyat görme yetkileri (veritabanındaki urun_gorunum ile aynı kural)
  bool get alisFiyatiGorur => yapar(Yetki.alisFiyati);
  bool get satisFiyatiGorur => yapar(Yetki.satis) || yapar(Yetki.urun);
  bool get paraGorur => yapar(Yetki.kasa);

  /// Rolü kısaca anlatır
  String get ozet => yonetici
      ? 'Her şeyi görür: raporlar, fiyatlar, çalışanlar'
      : yetkiler.isEmpty
          ? 'Hiçbir yetkisi yok'
          : Yetki.values.where(yetkiler.contains).map((y) => y.etiket).join(', ');

  @override
  bool operator ==(Object other) => other is Rol && other.ad == ad && other.id == id;

  @override
  int get hashCode => Object.hash(ad, id);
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

  factory Profil.json(Map<String, dynamic> j, {Rol? ozelRol}) => Profil(
        id: j['id'] as String,
        adSoyad: j['ad_soyad'] as String,
        rol: ozelRol ?? Rol.oku(j['rol'] as String),
        firmaId: j['firma']['id'] as String,
        firmaAd: j['firma']['ad'] as String,
      );
}
