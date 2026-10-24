import '../cari/cari.dart';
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
}) =>
    {
      'tip': tip.name,
      'cari_id': ?cariId,
      'kalemler': [for (final k in sepet) k.json(tip)],
      if (sepet.isEmpty) 'tutar': urunsuzTutar,
      'iskonto_tutar': iskontoTutar,
      'odenen_tutar': odenen,
      if (odenen > 0) 'odeme_yontemi': (yontem == OdemeYontemi.veresiye ? OdemeYontemi.nakit : yontem).name,
      if (vade != null) 'vade_tarihi': tarihYaz(vade),
      if (aciklama != null && aciklama.trim().isNotEmpty) 'aciklama': aciklama.trim(),
    };
