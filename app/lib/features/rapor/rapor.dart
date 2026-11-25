import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase.dart';
import '../islem/islem.dart' show tarihYaz;
import '../oturum/oturum.dart';

class SatanUrun {
  const SatanUrun({required this.ad, required this.miktar, required this.tutar, this.kar});
  final String ad;
  final double miktar;
  final double tutar;

  /// Kendi üretilen üründe bilinmez (malzeme ürün bazında izlenmez)
  final double? kar;
}

/// rapor_ozet fonksiyonunun sonucu (tutarlar ₺)
class RaporOzeti {
  const RaporOzeti({
    this.satisToplam = 0,
    this.urunsuzSatis = 0,
    this.alisToplam = 0,
    this.satisNet = 0,
    this.maliyet = 0,
    this.kullanim = 0,
    this.kullanilanlar = const [],
    this.brutKar = 0,
    this.gider = 0,
    this.tahminiKar = 0,
    this.nakitGiris = 0,
    this.nakitCikis = 0,
    this.fireMiktar = 0,
    this.fireTutar = 0,
    this.stokDegeri = 0,
    this.satisSayisi = 0,
    this.ilkTarih,
    this.giderTurleri = const [],
    this.enCokSatanlar = const [],
  });

  final double satisToplam;
  final double urunsuzSatis;
  final double alisToplam;

  /// KDV hariç, iskonto dağıtılmış ürünlü satış
  final double satisNet;
  final double maliyet;

  /// Üretimde kullanılan malzeme (KDV hariç)
  final double kullanim;

  /// (malzeme, miktar, birim, tutar)
  final List<(String, double, String, double)> kullanilanlar;
  final double brutKar;
  final double gider;
  final double tahminiKar;
  final double nakitGiris;
  final double nakitCikis;
  final double fireMiktar;
  final double fireTutar;
  final double stokDegeri;
  final int satisSayisi;

  /// İşletmenin uygulamadaki ilk kaydı
  final DateTime? ilkTarih;
  final List<(String, double)> giderTurleri;
  final List<SatanUrun> enCokSatanlar;

  /// Malzemenin ürünlü satışa oranı; artması israf, kayıp veya zam belirtisidir
  String? get malzemeOrani => kullanim <= 0 || satisNet <= 0 ? null : '%${(kullanim / satisNet * 100).round()}';

  factory RaporOzeti.json(Map<String, dynamic> j) {
    double d(String k) => ((j[k] ?? 0) as num).toDouble();
    return RaporOzeti(
      satisToplam: d('satis_toplam'),
      urunsuzSatis: d('urunsuz_satis'),
      alisToplam: d('alis_toplam'),
      satisNet: d('satis_net'),
      maliyet: d('maliyet'),
      kullanim: d('kullanim'),
      kullanilanlar: [
        for (final k in (j['kullanilanlar'] as List? ?? const []).cast<Map<String, dynamic>>())
          (k['ad'] as String, (k['miktar'] as num).toDouble(), k['birim'] as String, (k['tutar'] as num).toDouble()),
      ],
      brutKar: d('brut_kar'),
      gider: d('gider'),
      tahminiKar: d('tahmini_kar'),
      nakitGiris: d('nakit_giris'),
      nakitCikis: d('nakit_cikis'),
      fireMiktar: d('fire_miktar'),
      fireTutar: d('fire_tutar'),
      stokDegeri: d('stok_degeri'),
      ilkTarih: j['ilk_tarih'] == null ? null : DateTime.parse(j['ilk_tarih'] as String),
      satisSayisi: (j['satis_sayisi'] ?? 0) as int,
      giderTurleri: [
        for (final g in (j['gider_turleri'] as List? ?? const []).cast<Map<String, dynamic>>())
          (g['ad'] as String, (g['tutar'] as num).toDouble()),
      ],
      enCokSatanlar: [
        for (final u in (j['en_cok_satanlar'] as List? ?? const []).cast<Map<String, dynamic>>())
          SatanUrun(
            ad: u['ad'] as String,
            miktar: (u['miktar'] as num).toDouble(),
            tutar: (u['tutar'] as num).toDouble(),
            kar: (u['kar'] as num?)?.toDouble(),
          ),
      ],
    );
  }
}

/// Rapor dönemi ve karşılaştırılacak önceki dönem
enum RaporDonemi {
  buAy('Bu ay'),
  son7('Son 7 gün'),
  son30('Son 30 gün'),
  gecenAy('Geçen ay'),
  buYil('Bu yıl');

  const RaporDonemi(this.etiket);
  final String etiket;

  /// (başlangıç, bitiş) — ikisi de dahil
  (DateTime, DateTime) aralik(DateTime bugun) {
    final b = DateTime(bugun.year, bugun.month, bugun.day);
    return switch (this) {
      buAy => (DateTime(b.year, b.month, 1), b),
      son7 => (b.subtract(const Duration(days: 6)), b),
      son30 => (b.subtract(const Duration(days: 29)), b),
      gecenAy => (DateTime(b.year, b.month - 1, 1), DateTime(b.year, b.month, 0)),
      buYil => (DateTime(b.year, 1, 1), b),
    };
  }

  /// Karşılaştırma için bir önceki dönem: ay/yıl dönemlerinde önceki ayın/yılın aynı günleri,
  /// gün dönemlerinde hemen önceki aynı uzunluktaki dönem
  (DateTime, DateTime) oncekiAralik(DateTime bugun) {
    final (bas, bit) = aralik(bugun);
    return switch (this) {
      buAy => (DateTime(bas.year, bas.month - 1, 1), _ayIcindeSinirla(bas.year, bas.month - 1, bit.day)),
      gecenAy => (DateTime(bas.year, bas.month - 1, 1), DateTime(bas.year, bas.month, 0)),
      buYil => (DateTime(bas.year - 1, 1, 1), DateTime(bit.year - 1, bit.month, bit.day)),
      _ => (bas.subtract(Duration(days: bit.difference(bas).inDays + 1)), bas.subtract(const Duration(days: 1))),
    };
  }
}

/// Takvimden seçilen aralığın karşılaştırması: hemen önceki aynı uzunluktaki dönem
(DateTime, DateTime) oncekiEsitAralik((DateTime, DateTime) a) {
  final gun = DateTime.utc(a.$2.year, a.$2.month, a.$2.day).difference(DateTime.utc(a.$1.year, a.$1.month, a.$1.day)).inDays + 1;
  return (DateTime(a.$1.year, a.$1.month, a.$1.day - gun), DateTime(a.$1.year, a.$1.month, a.$1.day - 1));
}

/// 31 Mart'ın önceki ayı 28/29 Şubat olur
DateTime _ayIcindeSinirla(int yil, int ay, int gun) {
  final sonGun = DateTime(yil, ay + 1, 0).day;
  return DateTime(yil, ay, gun > sonGun ? sonGun : gun);
}

final raporProvider = FutureProvider.family<RaporOzeti, (DateTime, DateTime)>((ref, aralik) async {
  ref.watch(oturumAcikProvider);
  final sonuc = await ref.watch(supabaseProvider).rpc(
    'rapor_ozet',
    params: {'p_baslangic': tarihYaz(aralik.$1), 'p_bitis': tarihYaz(aralik.$2)},
  );
  return RaporOzeti.json(sonuc as Map<String, dynamic>);
});

/// Önceki döneme göre değişim yüzdesi. Anlamlı bir oran çıkmıyorsa null: önceki dönem
/// sıfır veya zararsa ya da fark 10 katı aşıyorsa (%6973 gibi) tutarların kendisi yeterlidir.
double? degisim(double simdi, double onceki) {
  if (onceki <= 0) return null;
  final yuzde = (simdi - onceki) / onceki * 100;
  return yuzde.abs() > 999 ? null : yuzde;
}

/// Önceki dönemin başında uygulama kullanılmıyorsa o dönem eksiktir, karşılaştırılmaz.
/// Dönemin ilk günleri kapalı geçmiş olabileceği için 3 güne kadar fark sayılmaz.
bool karsilastirilabilir(DateTime? ilkTarih, DateTime oncekiBaslangic) =>
    ilkTarih == null || !ilkTarih.isAfter(oncekiBaslangic.add(const Duration(days: 3)));

const karsilastirmaYok = 'Önceki dönemde uygulama henüz kullanılmadığı için karşılaştırma yapılmadı.';
