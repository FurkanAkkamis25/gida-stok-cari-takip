import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/sayfala.dart';
import '../../core/supabase.dart';
import '../../shared/tarih_araligi.dart';
import '../oturum/oturum.dart';

final uretimDeposuProvider = Provider((ref) => UretimDeposu(ref.watch(supabaseProvider)));

/// İşletme kendi ürettiğini satıyor mu? Kapalıysa üretimle ilgili hiçbir şey gösterilmez.
final uretimYaparProvider = FutureProvider<bool>((ref) async {
  if (!ref.watch(oturumAcikProvider)) return false;
  return ref.watch(uretimDeposuProvider).uretimYapar();
});

/// null: son çıkışlar
final malzemeCikislariProvider = FutureProvider.family<List<MalzemeCikisi>, TarihAraligi?>((ref, aralik) {
  ref.watch(oturumAcikProvider);
  return ref.watch(uretimDeposuProvider).cikislar(aralik: aralik);
});

class MalzemeCikisi {
  const MalzemeCikisi({required this.id, required this.tarih, required this.kalemler, this.aciklama, this.iptal = false});

  final String id;
  final DateTime tarih;
  final String? aciklama;
  final bool iptal;

  /// (ürün adı, miktar, birim)
  final List<(String, double, String)> kalemler;

  factory MalzemeCikisi.json(Map<String, dynamic> j) {
    // Aynı ürün birden çok partiden düşmüş olabilir; tek satırda toplanır
    final toplam = <String, (double, String)>{};
    for (final h in (j['stok_hareket'] as List).cast<Map<String, dynamic>>()) {
      if (h['tur'] != 'kullanim') continue;
      final ad = h['urun']['ad'] as String;
      toplam[ad] = ((toplam[ad]?.$1 ?? 0) - (h['miktar'] as num), h['urun']['birim'] as String);
    }
    return MalzemeCikisi(
      id: j['id'] as String,
      tarih: DateTime.parse(j['tarih'] as String).toLocal(),
      aciklama: j['aciklama'] as String?,
      iptal: j['durum'] == 'iptal',
      kalemler: [for (final e in toplam.entries) (e.key, e.value.$1, e.value.$2)],
    );
  }
}

class UretimDeposu {
  UretimDeposu(this._db);
  final SupabaseClient _db;

  Future<bool> uretimYapar() async {
    try {
      return (await _db.from('firma').select('uretim_yapar').single())['uretim_yapar'] as bool;
    } on PostgrestException {
      return false; // Göç henüz çalıştırılmadı
    }
  }

  Future<void> uretimAyarla(String firmaId, {required bool yapar}) =>
      _db.from('firma').update({'uretim_yapar': yapar}).eq('id', firmaId);

  /// [id] formda bir kez üretilir; yeniden denemede aynı çıkış ikinci kez yazılmaz
  Future<void> cikisKaydet(String id, List<(String urunId, double miktar)> kalemler, {String? aciklama}) =>
      _db.rpc('malzeme_cikis_kaydet', params: {
        'p_id': id,
        'p_kalemler': [for (final (u, m) in kalemler) {'urun_id': u, 'miktar': m}],
        'p_aciklama': aciklama,
      });

  Future<void> cikisIptal(String id, String neden) =>
      _db.rpc('malzeme_cikis_iptal', params: {'p_id': id, 'p_neden': neden});

  Future<void> iptalGeriAl(String id) => _db.rpc('malzeme_iptal_geri_al', params: {'p_id': id});

  Future<List<MalzemeCikisi>> cikislar({TarihAraligi? aralik}) async {
    const alanlar = 'id, tarih, aciklama, durum, stok_hareket(tur, miktar, urun(ad, birim))';
    if (aralik != null) {
      final (bas, bit) = aralikSorgusu(aralik);
      final hepsi = await tumSatirlar((b, s) =>
          _db.from('malzeme_cikis').select(alanlar).gte('tarih', bas).lt('tarih', bit).order('tarih', ascending: false).order('id').range(b, s));
      return hepsi.map(MalzemeCikisi.json).toList();
    }
    final satirlar = await _db
        .from('malzeme_cikis')
        .select(alanlar)
        .order('tarih', ascending: false)
        .limit(50);
    return satirlar.map(MalzemeCikisi.json).toList();
  }
}
