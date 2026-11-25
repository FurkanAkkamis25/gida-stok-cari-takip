import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase.dart';
import '../oturum/oturum.dart';

enum RiskSeviyesi {
  suresiGecti('SKT geçti', 'suresi_gecti'),
  yuksek('Yüksek', 'yuksek'),
  orta('Orta', 'orta'),
  dusuk('Düşük', 'dusuk');

  const RiskSeviyesi(this.etiket, this.veritabaniAdi);
  final String etiket;
  final String veritabaniAdi;

  static RiskSeviyesi oku(String s) => values.firstWhere((r) => r.veritabaniAdi == s);
}

/// skt_risk görünümünden: bir partinin SKT'si dolmadan satılıp satılamayacağı tahmini
class SktRiski {
  const SktRiski({
    required this.urunId,
    required this.urunAd,
    required this.lotNo,
    required this.skt,
    required this.kalan,
    required this.kalanGun,
    required this.gunlukHiz,
    required this.tahminiFire,
    required this.seviye,
    this.lotId,
    this.tahminiTukenmeGun,
  });

  final String? lotId;
  final String urunId;
  final String urunAd;
  final String lotNo;
  final DateTime skt;
  final double kalan;
  final int kalanGun;

  /// Son 30 günün üstel ağırlıklı ortalaması (adet/gün)
  final double gunlukHiz;
  final double? tahminiTukenmeGun;
  final double tahminiFire;
  final RiskSeviyesi seviye;

  factory SktRiski.json(Map<String, dynamic> j) => SktRiski(
        lotId: j['lot_id'] as String?,
        urunId: j['urun_id'] as String,
        urunAd: j['urun_ad'] as String,
        lotNo: j['lot_no'] as String,
        skt: DateTime.parse(j['skt'] as String),
        kalan: (j['kalan'] as num).toDouble(),
        kalanGun: j['kalan_gun'] as int,
        gunlukHiz: (j['gunluk_hiz'] as num).toDouble(),
        tahminiTukenmeGun: (j['tahmini_tukenme_gun'] as num?)?.toDouble(),
        tahminiFire: (j['tahmini_fire'] as num).toDouble(),
        seviye: RiskSeviyesi.oku(j['risk_seviye'] as String),
      );
}

class SiparisOnerisi {
  const SiparisOnerisi({
    required this.urunId,
    required this.ad,
    required this.stok,
    required this.kritikStok,
    required this.gunlukHiz,
    required this.onerilenMiktar,
    this.kacGunYeter,
  });

  final String urunId;
  final String ad;
  final double stok;
  final double kritikStok;
  final double gunlukHiz;
  final double? kacGunYeter;

  /// 14 günlük ihtiyaç kadar
  final double onerilenMiktar;

  factory SiparisOnerisi.json(Map<String, dynamic> j) => SiparisOnerisi(
        urunId: j['urun_id'] as String,
        ad: j['ad'] as String,
        stok: (j['stok'] as num).toDouble(),
        kritikStok: (j['kritik_stok'] as num).toDouble(),
        gunlukHiz: ((j['gunluk_hiz'] ?? 0) as num).toDouble(),
        kacGunYeter: (j['kac_gun_yeter'] as num?)?.toDouble(),
        onerilenMiktar: (j['onerilen_miktar'] as num).toDouble(),
      );
}

final sktRiskleriProvider = FutureProvider<List<SktRiski>>((ref) async {
  ref.watch(oturumAcikProvider);
  final satirlar = await ref.watch(supabaseProvider).from('skt_risk').select();
  return satirlar.map(SktRiski.json).toList()
    ..sort((a, b) {
      final s = a.seviye.index.compareTo(b.seviye.index);
      return s != 0 ? s : a.kalanGun.compareTo(b.kalanGun);
    });
});

final siparisOnerileriProvider = FutureProvider<List<SiparisOnerisi>>((ref) async {
  ref.watch(oturumAcikProvider);
  final satirlar = await ref.watch(supabaseProvider).from('siparis_onerisi').select();
  return satirlar.map(SiparisOnerisi.json).toList()..sort((a, b) => (a.kacGunYeter ?? 0).compareTo(b.kacGunYeter ?? 0));
});
