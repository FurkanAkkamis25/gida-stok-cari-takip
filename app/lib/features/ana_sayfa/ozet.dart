import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/sayfala.dart';
import '../../core/supabase.dart';
import '../oturum/oturum.dart';

/// Ana sayfadaki rakamlar ve uyarılar.
class AnaSayfaOzeti {
  const AnaSayfaOzeti({
    this.alacak = 0,
    this.borc = 0,
    this.kasa = 0,
    this.bugunSatis = 0,
    this.bugunTahsilat = 0,
    this.nakit = 0,
    this.kart = 0,
    this.havale = 0,
    this.bugunCikan = 0,
    this.gecikenAlacak = 0,
    this.sktRiskliLot = 0,
    this.vadesiGecenCari = 0,
    this.kritikUrun = 0,
  });

  final double alacak;
  final double borc;
  final double kasa;
  final double bugunSatis;
  final double bugunTahsilat;

  /// Kasanın ödeme yöntemine göre dağılımı
  final double nakit;
  final double kart;
  final double havale;

  /// Bugün yapılan ödeme ve giderler
  final double bugunCikan;

  /// Vadesi geçmiş alacak
  final double gecikenAlacak;
  final int sktRiskliLot;
  final int vadesiGecenCari;
  final int kritikUrun;
}

final anaSayfaOzetiProvider = FutureProvider<AnaSayfaOzeti>((ref) async {
  ref.watch(oturumAcikProvider);
  final db = ref.watch(supabaseProvider);
  final simdi = DateTime.now();
  final bugun = DateTime(simdi.year, simdi.month, simdi.day).toUtc().toIso8601String();

  // Sorgular paralel çalışır. Rolün göremediği tablolar (ör. depocu için kasa)
  // RLS nedeniyle boş döner, hata vermez.
  final (cariler, kasa, satislar, tahsilatlar, riskler, stoklar) = await (
    tumSatirlar((b, s) => db.from('cari_bakiye').select('tip, bakiye, geciken_tutar').order('cari_id').range(b, s)),
    db.from('kasa_durum').select('yontem, bakiye'),
    db.from('islem').select('genel_toplam').eq('tip', 'satis').eq('durum', 'aktif').gte('tarih', bugun),
    db.from('kasa_hareket').select('tur, tutar').eq('durum', 'aktif').gte('tarih', bugun),
    tumSatirlar(
      (b, s) => db.from('skt_risk').select('lot_id').inFilter('risk_seviye', ['yuksek', 'suresi_gecti']).order('lot_id').range(b, s),
    ),
    tumSatirlar((b, s) => db.from('urun_gorunum').select().eq('aktif', true).order('id').range(b, s)),
  ).wait;

  double topla(List<Map<String, dynamic>> satirlar, String alan) =>
      satirlar.fold(0, (t, s) => t + (s[alan] as num).toDouble());
  final bakiyeler = cariler.map((c) => (c['bakiye'] as num).toDouble());

  double yontem(String y) => topla(kasa.where((k) => k['yontem'] == y).toList(), 'bakiye');

  return AnaSayfaOzeti(
    alacak: bakiyeler.where((b) => b > 0).fold(0, (t, b) => t + b),
    borc: bakiyeler.where((b) => b < 0).fold(0, (t, b) => t - b),
    kasa: topla(kasa, 'bakiye'),
    bugunSatis: topla(satislar, 'genel_toplam'),
    bugunTahsilat: topla(tahsilatlar.where((t) => t['tur'] == 'tahsilat').toList(), 'tutar'),
    bugunCikan: topla(tahsilatlar.where((t) => t['tur'] != 'tahsilat').toList(), 'tutar'),
    nakit: yontem('nakit'),
    kart: yontem('kart'),
    havale: yontem('havale'),
    gecikenAlacak: topla(cariler.where((c) => c['tip'] == 'musteri').toList(), 'geciken_tutar'),
    sktRiskliLot: riskler.length,
    vadesiGecenCari: cariler.where((c) => (c['geciken_tutar'] as num) > 0).length,
    kritikUrun: stoklar.where((s) => s['tur'] != 'uretim' && (s['stok'] as num) <= (s['kritik_stok'] as num)).length,
  );
});
