import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase.dart';
import '../islem/islem.dart' show tarihYaz;
import '../oturum/oturum.dart';

class SatanUrun {
  const SatanUrun({required this.ad, required this.miktar, required this.tutar, required this.kar});
  final String ad;
  final double miktar;
  final double tutar;
  final double kar;
}

/// rapor_ozet fonksiyonunun sonucu (tutarlar ₺)
class RaporOzeti {
  const RaporOzeti({
    this.satisToplam = 0,
    this.urunsuzSatis = 0,
    this.alisToplam = 0,
    this.satisNet = 0,
    this.maliyet = 0,
    this.brutKar = 0,
    this.gider = 0,
    this.tahminiKar = 0,
    this.nakitGiris = 0,
    this.nakitCikis = 0,
    this.fireMiktar = 0,
    this.fireTutar = 0,
    this.stokDegeri = 0,
    this.satisSayisi = 0,
    this.giderTurleri = const [],
    this.enCokSatanlar = const [],
  });

  final double satisToplam;
  final double urunsuzSatis;
  final double alisToplam;

  /// KDV hariç, iskonto dağıtılmış ürünlü satış
  final double satisNet;
  final double maliyet;
  final double brutKar;
  final double gider;
  final double tahminiKar;
  final double nakitGiris;
  final double nakitCikis;
  final double fireMiktar;
  final double fireTutar;
  final double stokDegeri;
  final int satisSayisi;
  final List<(String, double)> giderTurleri;
  final List<SatanUrun> enCokSatanlar;

  factory RaporOzeti.json(Map<String, dynamic> j) {
    double d(String k) => ((j[k] ?? 0) as num).toDouble();
    return RaporOzeti(
      satisToplam: d('satis_toplam'),
      urunsuzSatis: d('urunsuz_satis'),
      alisToplam: d('alis_toplam'),
      satisNet: d('satis_net'),
      maliyet: d('maliyet'),
      brutKar: d('brut_kar'),
      gider: d('gider'),
      tahminiKar: d('tahmini_kar'),
      nakitGiris: d('nakit_giris'),
      nakitCikis: d('nakit_cikis'),
      fireMiktar: d('fire_miktar'),
      fireTutar: d('fire_tutar'),
      stokDegeri: d('stok_degeri'),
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
            kar: (u['kar'] as num).toDouble(),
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

/// Önceki döneme göre değişim yüzdesi; önceki dönem 0 ise null
double? degisim(double simdi, double onceki) => onceki == 0 ? null : (simdi - onceki) / onceki.abs() * 100;
