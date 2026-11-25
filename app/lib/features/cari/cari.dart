enum CariTip {
  musteri('Müşteri', 'Müşteriler'),
  tedarikci('Tedarikçi', 'Tedarikçiler');

  const CariTip(this.etiket, this.cogul);
  final String etiket;
  final String cogul;
}

class Cari {
  const Cari({
    this.id,
    required this.tip,
    required this.ad,
    this.telefon,
    this.vergiNo,
    this.adres,
    this.varsayilanVadeGun = 0,
    this.notlar,
    this.bakiye = 0,
    this.enYakinVade,
    this.gecikenTutar = 0,
    this.sonIslem,
    this.aktif = true,
  });

  final String? id;
  final CariTip tip;
  final String ad;
  final String? telefon;
  final String? vergiNo;
  final String? adres;
  final int varsayilanVadeGun;
  final String? notlar;

  /// Pozitif: cari bize borçlu (alacağımız). Negatif: biz borçluyuz.
  final double bakiye;

  /// Açık (ödenmemiş) faturaların en yakın vadesi
  final DateTime? enYakinVade;

  /// Vadesi geçmiş açık tutar (ödemeler en eski borçtan düşülerek hesaplanır)
  final double gecikenTutar;

  /// Son satış, alış, tahsilat veya ödemenin zamanı
  final DateTime? sonIslem;

  /// Arşivlenen cari listelerde ve işlem ekranlarında görünmez
  final bool aktif;

  bool get vadesiGecti => gecikenTutar > 0;

  /// cari_bakiye görünümünden (liste için)
  factory Cari.bakiyeJson(Map<String, dynamic> j) => Cari(
        id: j['cari_id'] as String,
        tip: CariTip.values.byName(j['tip'] as String),
        ad: j['ad'] as String,
        telefon: j['telefon'] as String?,
        bakiye: (j['bakiye'] as num).toDouble(),
        enYakinVade: j['en_yakin_vade'] == null ? null : DateTime.parse(j['en_yakin_vade'] as String),
        sonIslem: j['son_islem'] == null ? null : DateTime.parse(j['son_islem'] as String),
        gecikenTutar: ((j['geciken_tutar'] ?? 0) as num).toDouble(),
        aktif: j['aktif'] as bool? ?? true,
      );

  /// cari tablosundan (form için)
  factory Cari.json(Map<String, dynamic> j) => Cari(
        id: j['id'] as String,
        tip: CariTip.values.byName(j['tip'] as String),
        ad: j['ad'] as String,
        telefon: j['telefon'] as String?,
        vergiNo: j['vergi_no'] as String?,
        adres: j['adres'] as String?,
        varsayilanVadeGun: j['varsayilan_vade_gun'] as int,
        notlar: j['notlar'] as String?,
        aktif: j['aktif'] as bool? ?? true,
      );

  Map<String, dynamic> yazilacak(String firmaId) {
    String? bosIseNull(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
    return {
      'firma_id': firmaId,
      'tip': tip.name,
      'ad': ad.trim(),
      'telefon': bosIseNull(telefon),
      'vergi_no': bosIseNull(vergiNo),
      'adres': bosIseNull(adres),
      'varsayilan_vade_gun': varsayilanVadeGun,
      'notlar': bosIseNull(notlar),
    };
  }
}
