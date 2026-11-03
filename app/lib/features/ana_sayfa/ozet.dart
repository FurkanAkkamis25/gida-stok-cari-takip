import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    this.sktRiskliLot = 0,
    this.vadesiGecenCari = 0,
    this.kritikUrun = 0,
  });

  final double alacak;
  final double borc;
  final double kasa;
  final double bugunSatis;
  final double bugunTahsilat;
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
    db.from('cari_bakiye').select('bakiye, geciken_tutar'),
    db.from('kasa_durum').select('bakiye'),
    db.from('islem').select('genel_toplam').eq('tip', 'satis').eq('durum', 'aktif').gte('tarih', bugun),
    db.from('kasa_hareket').select('tutar').eq('tur', 'tahsilat').eq('durum', 'aktif').gte('tarih', bugun),
    db.from('skt_risk').select('lot_id').inFilter('risk_seviye', ['yuksek', 'suresi_gecti']),
    db.from('urun_gorunum').select('stok, kritik_stok').eq('aktif', true),
  ).wait;

  double topla(List<Map<String, dynamic>> satirlar, String alan) =>
      satirlar.fold(0, (t, s) => t + (s[alan] as num).toDouble());
  final bakiyeler = cariler.map((c) => (c['bakiye'] as num).toDouble());

  return AnaSayfaOzeti(
    alacak: bakiyeler.where((b) => b > 0).fold(0, (t, b) => t + b),
    borc: bakiyeler.where((b) => b < 0).fold(0, (t, b) => t - b),
    kasa: topla(kasa, 'bakiye'),
    bugunSatis: topla(satislar, 'genel_toplam'),
    bugunTahsilat: topla(tahsilatlar, 'tutar'),
    sktRiskliLot: riskler.length,
    vadesiGecenCari: cariler.where((c) => (c['geciken_tutar'] as num) > 0).length,
    kritikUrun: stoklar.where((s) => (s['stok'] as num) <= (s['kritik_stok'] as num)).length,
  );
});
