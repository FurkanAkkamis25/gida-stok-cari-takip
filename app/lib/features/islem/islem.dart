import '../cari/cari.dart';
import '../../core/format.dart';
import '../urun/urun.dart';

/// Ekrandan girilebilen işlem türleri. (İadeler 8. haftada eklenecek.)
enum IslemTip {
  satis('Satış', CariTip.musteri, 'Satışı Kaydet'),
  alis('Mal Geldi', CariTip.tedarikci, 'Alışı Kaydet');

  const IslemTip(this.baslik, this.cariTipi, this.kaydetEtiketi);
  final String baslik;
  final CariTip cariTipi;
  final String kaydetEtiketi;
}

enum OdemeYontemi {
  nakit('Nakit'),
  kart('Kart'),
  havale('Havale'),
  veresiye('Veresiye');

  const OdemeYontemi(this.etiket);
  final String etiket;
}

/// Satışta stoğu aşan ürünler: "Süt: stokta 5 ad var, sepette 12 ad". Aynı ürünün kalemleri toplanır.
/// Yalnızca uyarıdır; stoksuz satışa izin verilip verilmediğine sunucu karar verir.
List<String> stokUyarilari(List<SepetKalemi> sepet) {
  final toplam = <Urun, double>{};
  for (final k in sepet) {
    final u = toplam.keys.where((u) => u.id == k.urun.id).firstOrNull ?? k.urun;
    toplam[u] = (toplam[u] ?? 0) + k.miktar;
  }
  return [
    for (final MapEntry(key: u, value: m) in toplam.entries)
      if (u.stokTutulur && m > u.stok + .0005)
        '${u.ad}: stokta ${miktar(u.stok)} ${u.birim.kisa} var, sepette ${miktar(m)} ${u.birim.kisa}',
  ];
}

class SepetKalemi {
  const SepetKalemi({
    required this.urun,
    required this.miktar,
    required this.birimFiyat,
    this.iskontoOrani = 0,
    this.lotNo,
    this.skt,
  });

  final Urun urun;

  /// Ürünün temel birimi cinsinden (adet, kg, lt)
  final double miktar;

  /// KDV dahil
  final double birimFiyat;
  final double iskontoOrani;

  /// Yalnızca alışta: parti numarası ve son kullanma tarihi
  final String? lotNo;
  final DateTime? skt;

  /// Veritabanındaki islem_kaydet ile aynı hesap (kuruşa yuvarlanmış)
  double get satirToplam => _yuvarla(miktar * birimFiyat * (1 - iskontoOrani / 100));

  SepetKalemi kopya({double? miktar, double? birimFiyat, double? iskontoOrani, String? lotNo, DateTime? skt}) =>
      SepetKalemi(
        urun: urun,
        miktar: miktar ?? this.miktar,
        birimFiyat: birimFiyat ?? this.birimFiyat,
        iskontoOrani: iskontoOrani ?? this.iskontoOrani,
        lotNo: lotNo ?? this.lotNo,
        skt: skt ?? this.skt,
      );

  Map<String, dynamic> json(IslemTip tip) => {
        'urun_id': urun.id,
        'miktar': miktar,
        'birim_fiyat': birimFiyat,
        'iskonto_orani': iskontoOrani,
        if (tip == IslemTip.alis && lotNo != null && lotNo!.trim().isNotEmpty) 'lot_no': lotNo!.trim(),
        if (tip == IslemTip.alis && skt != null) 'skt': tarihYaz(skt!),
      };
}

double _yuvarla(double tutar) => (tutar * 100).roundToDouble() / 100;

String tarihYaz(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

double sepetToplami(List<SepetKalemi> sepet) => _yuvarla(sepet.fold(0, (t, k) => t + k.satirToplam));

/// Sepete ürün ekler; ürün zaten varsa miktarını artırır.
List<SepetKalemi> sepeteEkle(List<SepetKalemi> sepet, Urun urun, double miktar, double birimFiyat) {
  final i = sepet.indexWhere((k) => k.urun.id == urun.id && k.lotNo == null && k.skt == null);
  if (i < 0) return [...sepet, SepetKalemi(urun: urun, miktar: miktar, birimFiyat: birimFiyat)];
  return [
    for (var j = 0; j < sepet.length; j++)
      j == i ? sepet[j].kopya(miktar: sepet[j].miktar + miktar) : sepet[j],
  ];
}

/// islem_kaydet RPC'sine gönderilecek parametre
Map<String, dynamic> islemJson({
  required IslemTip tip,
  required List<SepetKalemi> sepet,
  required double? urunsuzTutar,
  required String? cariId,
  required OdemeYontemi yontem,
  required double odenen,
  required DateTime? vade,
  required double iskontoTutar,
  required String? aciklama,
  String? istekId,
}) =>
    {
      'tip': tip.name,
      'istek_id': ?istekId,
      'cari_id': ?cariId,
      'kalemler': [for (final k in sepet) k.json(tip)],
      if (sepet.isEmpty) 'tutar': urunsuzTutar,
      'iskonto_tutar': iskontoTutar,
      'odenen_tutar': odenen,
      if (odenen > 0) 'odeme_yontemi': (yontem == OdemeYontemi.veresiye ? OdemeYontemi.nakit : yontem).name,
      if (vade != null) 'vade_tarihi': tarihYaz(vade),
      if (aciklama != null && aciklama.trim().isNotEmpty) 'aciklama': aciklama.trim(),
    };

/// İşlem ekranını dolu açmak için: irsaliyeden okunan kalemler veya tekrarlanan işlem.
/// Kullanıcı her zaman kontrol edip kendisi kaydeder.
class IslemTaslagi {
  const IslemTaslagi({this.sepet = const [], this.urunsuzTutar});

  final List<SepetKalemi> sepet;

  /// Doluysa ürünsüz (sadece tutar) işlem; ekran doğrudan ödeme adımında açılır
  final double? urunsuzTutar;
}

/// İşlem geçmişi ve detayında kullanılan tüm işlem türleri (iadeler dahil)
const islemTurAdlari = {
  'satis': 'Satış',
  'alis': 'Alış',
  'satis_iade': 'Satış iadesi',
  'alis_iade': 'Alış iadesi',
};

class IslemOzeti {
  const IslemOzeti({
    required this.id,
    required this.tip,
    required this.tarih,
    required this.genelToplam,
    required this.iptal,
    this.cariId,
    this.cariAd,
    this.aciklama,
    this.iptalNedeni,
    this.kalemSayisi = 0,
    this.araToplam,
  });

  final String id;

  /// Genel iskontodan önceki toplam (iadede ödenen orana göre hesap için)
  final double? araToplam;

  /// satis, alis, satis_iade, alis_iade
  final String tip;
  final DateTime tarih;
  final double genelToplam;
  final bool iptal;
  final String? cariId;
  final String? cariAd;
  final String? aciklama;
  final String? iptalNedeni;
  final int kalemSayisi;

  /// Fişin genel iskontosundan sonra ödenen oran (iskontosuzsa 1)
  double get odemeOrani => (araToplam == null || araToplam == 0) ? 1 : genelToplam / araToplam!;

  String get tipAdi => islemTurAdlari[tip] ?? tip;
  /// Ürünsüz (sadece tutar) işlemin iade edilecek kalemi yoktur; yanlışsa iptal edilir
  bool get iadeEdilebilir => !iptal && kalemSayisi > 0 && (tip == 'satis' || tip == 'alis');

  factory IslemOzeti.json(Map<String, dynamic> j) => IslemOzeti(
        id: j['id'] as String,
        tip: j['tip'] as String,
        tarih: DateTime.parse(j['tarih'] as String).toLocal(),
        genelToplam: (j['genel_toplam'] as num).toDouble(),
        iptal: j['durum'] == 'iptal',
        cariId: j['cari_id'] as String?,
        cariAd: (j['cari'] as Map?)?['ad'] as String?,
        aciklama: j['aciklama'] as String?,
        iptalNedeni: j['iptal_nedeni'] as String?,
        kalemSayisi: (j['islem_kalemi'] as List?)?.length ?? 0,
        araToplam: (j['ara_toplam'] as num?)?.toDouble(),
      );
}

/// İşlem detayındaki bir kalem (iade için ürün kimliği ve fiyatı korunur)
class IslemKalemi {
  const IslemKalemi({
    this.id = '',
    this.iadeEdilen = 0,
    required this.urunId,
    required this.urunAd,
    required this.birim,
    required this.miktar,
    required this.birimFiyat,
    required this.iskontoOrani,
    required this.satirToplam,
  });

  final String id;

  /// Bu kalemden daha önce iade edilen miktar
  final double iadeEdilen;
  final String urunId;
  final String urunAd;
  final Birim birim;
  final double miktar;
  final double birimFiyat;
  final double iskontoOrani;
  final double satirToplam;

  double get iadeEdilebilir => miktar - iadeEdilen;

  /// İade edilebilir miktarı ekleyerek kopyalar
  IslemKalemi iadeIle(double edilen) => IslemKalemi(
        id: id,
        iadeEdilen: edilen,
        urunId: urunId,
        urunAd: urunAd,
        birim: birim,
        miktar: miktar,
        birimFiyat: birimFiyat,
        iskontoOrani: iskontoOrani,
        satirToplam: satirToplam,
      );

  factory IslemKalemi.json(Map<String, dynamic> j) => IslemKalemi(
        id: (j['id'] ?? '') as String,
        urunId: j['urun_id'] as String,
        urunAd: j['urun']['ad'] as String,
        birim: Birim.values.byName(j['urun']['birim'] as String),
        miktar: (j['miktar'] as num).toDouble(),
        birimFiyat: (j['birim_fiyat'] as num).toDouble(),
        iskontoOrani: (j['iskonto_orani'] as num).toDouble(),
        satirToplam: (j['satir_toplam'] as num).toDouble(),
      );
}
