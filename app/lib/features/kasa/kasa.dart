import '../cari/cari.dart';

enum KasaTur {
  tahsilat('Tahsilat', 'Tahsilatı Kaydet', CariTip.musteri),
  odeme('Ödeme', 'Ödemeyi Kaydet', CariTip.tedarikci),
  gider('Gider', 'Gideri Kaydet', null);

  const KasaTur(this.baslik, this.kaydetEtiketi, this.cariTipi);
  final String baslik;
  final String kaydetEtiketi;

  /// Gider bir cariye bağlı değildir
  final CariTip? cariTipi;
}

/// Kasaya giren / çıkan paranın yöntemi (veresiye burada yok; o bir ödeme değil)
enum KasaYontemi {
  nakit('Nakit'),
  kart('Kart'),
  havale('Havale');

  const KasaYontemi(this.etiket);
  final String etiket;
}

class GiderKategori {
  const GiderKategori({required this.id, required this.ad});
  final String id;
  final String ad;

  factory GiderKategori.json(Map<String, dynamic> j) => GiderKategori(id: j['id'] as String, ad: j['ad'] as String);
}

/// Cari detayındaki bir hareket satırı (satış, alış, tahsilat, ödeme...)
class CariHareketi {
  const CariHareketi({
    required this.tarih,
    required this.baslik,
    required this.etki,
    this.detay,
    this.iptal = false,
    this.islemId,
    this.kasaId,
  });

  final DateTime tarih;
  final String baslik;
  final String? detay;

  /// Carinin bakiyesine etkisi: + borcu artırır, - azaltır
  final double etki;
  final bool iptal;

  /// Satış / alış / iade satırıysa işlem detayını açmak için
  final String? islemId;

  /// Tek başına girilmiş tahsilat / ödemeyse iptal edebilmek için
  final String? kasaId;
}

/// Kasa defterindeki bir satır: tahsilat, ödeme veya gider
class KasaKaydi {
  const KasaKaydi({
    required this.id,
    required this.tarih,
    required this.tur,
    required this.tutar,
    required this.yontem,
    this.cariAd,
    this.kategoriAd,
    this.aciklama,
    this.iptal = false,
    this.islemli = false,
  });

  final String id;
  final DateTime tarih;
  final KasaTur tur;
  final double tutar;
  final KasaYontemi yontem;
  final String? cariAd;
  final String? kategoriAd;
  final String? aciklama;
  final bool iptal;

  /// Bir satış / alışla birlikte kaydedildi; iptali o işlemden yapılır
  final bool islemli;

  /// Kasaya etkisi: tahsilat +, ödeme ve gider -
  double get etki => tur == KasaTur.tahsilat ? tutar : -tutar;

  /// Kimden / kime / ne için
  String get kimNe => cariAd ?? kategoriAd ?? (tur == KasaTur.gider ? 'Gider' : 'Perakende');

  factory KasaKaydi.json(Map<String, dynamic> j) => KasaKaydi(
        id: j['id'] as String,
        tarih: DateTime.parse(j['tarih'] as String).toLocal(),
        tur: KasaTur.values.byName(j['tur'] as String),
        tutar: (j['tutar'] as num).toDouble(),
        yontem: KasaYontemi.values.byName(j['yontem'] as String),
        cariAd: (j['cari'] as Map?)?['ad'] as String?,
        kategoriAd: (j['gider_kategori'] as Map?)?['ad'] as String?,
        aciklama: j['aciklama'] as String?,
        iptal: j['durum'] == 'iptal',
        islemli: j['islem_id'] != null,
      );
}

const _islemAdi = {
  'satis': 'Satış',
  'alis': 'Alış',
  'satis_iade': 'Satış iadesi',
  'alis_iade': 'Alış iadesi',
};

/// islem satırından cari hareketi (bakiyeye etkisi cari_bakiye ile aynı kural)
CariHareketi islemHareketi(Map<String, dynamic> j) {
  final tip = j['tip'] as String;
  final tutar = (j['genel_toplam'] as num).toDouble();
  final kalemSayisi = (j['islem_kalemi'] as List?)?.length ?? 0;
  return CariHareketi(
    tarih: DateTime.parse(j['tarih'] as String).toLocal(),
    baslik: '${_islemAdi[tip]} · ${kalemSayisi == 0 ? 'ürünsüz' : '$kalemSayisi kalem'}',
    detay: j['aciklama'] as String?,
    etki: (tip == 'satis' || tip == 'alis_iade') ? tutar : -tutar,
    iptal: j['durum'] == 'iptal',
    islemId: j['id'] as String?,
  );
}

CariHareketi kasaHareketi(Map<String, dynamic> j) {
  final tur = j['tur'] as String;
  final tutar = (j['tutar'] as num).toDouble();
  final yontem = KasaYontemi.values.byName(j['yontem'] as String).etiket.toLowerCase();
  return CariHareketi(
    tarih: DateTime.parse(j['tarih'] as String).toLocal(),
    baslik: '${tur == 'tahsilat' ? 'Tahsilat' : 'Ödeme'} · $yontem${j['islem_id'] != null ? ' (işlemle birlikte)' : ''}',
    detay: j['aciklama'] as String?,
    etki: tur == 'tahsilat' ? -tutar : tutar,
    iptal: j['durum'] == 'iptal',
    kasaId: j['islem_id'] == null ? j['id'] as String? : null,
  );
}

/// Arama ekranına verilecek numara: "0555 333 33 33" -> "05553333333". Numara yoksa null.
String? aranacakNumara(String? telefon) {
  if (telefon == null) return null;
  final temiz = telefon.replaceAll(RegExp(r'[^\d+]'), '');
  return temiz.replaceAll('+', '').length < 3 ? null : temiz;
}

/// Türkiye telefon numarasını WhatsApp biçimine çevirir: "0555 333 33 33" -> "905553333333"
String? whatsappNumarasi(String? telefon) {
  if (telefon == null) return null;
  var r = telefon.replaceAll(RegExp(r'\D'), '');
  if (r.startsWith('0')) r = r.substring(1);
  if (r.length == 10 && r.startsWith('5')) r = '90$r';
  return (r.length == 12 && r.startsWith('905')) ? r : null;
}
