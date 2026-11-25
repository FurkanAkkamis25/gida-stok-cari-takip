import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/sayfala.dart';
import '../../core/supabase.dart';
import '../../shared/tarih_araligi.dart';
import '../islem/islem.dart' show tarihYaz;
import '../oturum/oturum.dart';

double _d(Object? v) => ((v ?? 0) as num).toDouble();

class KdvSatiri {
  const KdvSatiri({required this.oran, required this.satisMatrah, required this.satisKdv, required this.alisMatrah, required this.alisKdv});
  final double oran, satisMatrah, satisKdv, alisMatrah, alisKdv;

  factory KdvSatiri.json(Map<String, dynamic> j) => KdvSatiri(
        oran: _d(j['oran']),
        satisMatrah: _d(j['satis_matrah']),
        satisKdv: _d(j['satis_kdv']),
        alisMatrah: _d(j['alis_matrah']),
        alisKdv: _d(j['alis_kdv']),
      );
}

class KdvOzeti {
  const KdvOzeti({this.satirlar = const [], this.urunsuzSatis = 0, this.urunsuzAlis = 0});
  final List<KdvSatiri> satirlar;

  /// KDV oranı bilinmediği için hesaba girmeyen tutarlar
  final double urunsuzSatis, urunsuzAlis;

  double get hesaplanan => satirlar.fold(0, (t, s) => t + s.satisKdv);
  double get indirilecek => satirlar.fold(0, (t, s) => t + s.alisKdv);

  /// Artı: ödenecek, eksi: devreden
  double get fark => hesaplanan - indirilecek;

  factory KdvOzeti.json(Map<String, dynamic> j) => KdvOzeti(
        satirlar: (j['satirlar'] as List).cast<Map<String, dynamic>>().map(KdvSatiri.json).toList(),
        urunsuzSatis: _d(j['urunsuz_satis']),
        urunsuzAlis: _d(j['urunsuz_alis']),
      );
}

/// Ad, giren, çıkan
typedef AkisSatiri = (String, double, double);

class NakitAkisi {
  const NakitAkisi({this.gunler = const [], this.yontemler = const [], this.turler = const []});
  final List<(DateTime, double, double)> gunler;
  final List<AkisSatiri> yontemler;
  final List<AkisSatiri> turler;

  double get giris => gunler.fold(0, (t, g) => t + g.$2);
  double get cikis => gunler.fold(0, (t, g) => t + g.$3);

  factory NakitAkisi.json(Map<String, dynamic> j) {
    List<Map<String, dynamic>> l(String k) => (j[k] as List).cast<Map<String, dynamic>>();
    return NakitAkisi(
      gunler: [for (final g in l('gunler')) (DateTime.parse(g['gun'] as String), _d(g['giris']), _d(g['cikis']))],
      yontemler: [for (final y in l('yontemler')) (y['yontem'] as String, _d(y['giris']), _d(y['cikis']))],
      turler: [
        for (final t in l('turler'))
          (t['ad'] as String, t['giris'] as bool ? _d(t['tutar']) : 0, t['giris'] as bool ? 0 : _d(t['tutar'])),
      ],
    );
  }
}

class StokSatiri {
  const StokSatiri({required this.ad, required this.birim, required this.miktar, required this.alis, required this.deger});
  final String ad, birim;
  final double miktar, alis, deger;

  factory StokSatiri.json(Map<String, dynamic> j) => StokSatiri(
        ad: j['ad'] as String,
        birim: j['birim'] as String,
        miktar: _d(j['miktar']),
        alis: _d(j['alis']),
        deger: _d(j['deger']),
      );
}

/// Açık (ödenmemiş) faturanın vadesi
class VadeSatiri {
  const VadeSatiri({required this.cariId, required this.cariAd, required this.alacak, required this.vade, required this.tutar});
  final String cariId, cariAd;

  /// true: müşteriden alınacak, false: tedarikçiye ödenecek
  final bool alacak;
  final DateTime vade;
  final double tutar;

  factory VadeSatiri.json(Map<String, dynamic> j) => VadeSatiri(
        cariId: j['cari_id'] as String,
        cariAd: j['ad'] as String,
        alacak: j['tip'] == 'satis',
        vade: DateTime.parse(j['vade_tarihi'] as String),
        tutar: _d(j['acik_tutar']),
      );
}

final raporDetayDeposuProvider = Provider((ref) => RaporDetayDeposu(ref.watch(supabaseProvider)));

final kdvProvider = FutureProvider.family<KdvOzeti, TarihAraligi>((ref, a) {
  ref.watch(oturumAcikProvider);
  return ref.watch(raporDetayDeposuProvider).kdv(a);
});
final nakitAkisiProvider = FutureProvider.family<NakitAkisi, TarihAraligi>((ref, a) {
  ref.watch(oturumAcikProvider);
  return ref.watch(raporDetayDeposuProvider).nakitAkisi(a);
});
final stokDegeriProvider = FutureProvider<List<StokSatiri>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(raporDetayDeposuProvider).stokDegeri();
});
final vadelerProvider = FutureProvider<List<VadeSatiri>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(raporDetayDeposuProvider).vadeler();
});

class RaporDetayDeposu {
  RaporDetayDeposu(this._db);
  final SupabaseClient _db;

  Map<String, String> _p(TarihAraligi a) => {'p_baslangic': tarihYaz(a.$1), 'p_bitis': tarihYaz(a.$2)};

  Future<KdvOzeti> kdv(TarihAraligi a) async => KdvOzeti.json(await _db.rpc<Map<String, dynamic>>('kdv_ozet', params: _p(a)));

  Future<NakitAkisi> nakitAkisi(TarihAraligi a) async =>
      NakitAkisi.json(await _db.rpc<Map<String, dynamic>>('nakit_akisi', params: _p(a)));

  Future<List<StokSatiri>> stokDegeri() async =>
      (await _db.rpc<List<dynamic>>('stok_degeri')).cast<Map<String, dynamic>>().map(StokSatiri.json).toList();

  Future<List<VadeSatiri>> vadeler() async {
    final (faturalar, cariler) = await (
      tumSatirlar((b, s) => _db
          .from('cari_fatura_durumu')
          .select('cari_id, tip, vade_tarihi, acik_tutar')
          .gt('acik_tutar', 0)
          .not('vade_tarihi', 'is', null)
          .order('vade_tarihi')
          .order('islem_id')
          .range(b, s)),
      tumSatirlar((b, s) => _db.from('cari').select('id, ad').order('id').range(b, s)),
    ).wait;
    final adlar = {for (final c in cariler) c['id']: c['ad']};
    return [for (final f in faturalar) VadeSatiri.json({...f, 'ad': adlar[f['cari_id']] ?? ''})];
  }
}
