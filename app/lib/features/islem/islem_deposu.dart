import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';
import '../oturum/oturum.dart';

final islemDeposuProvider = Provider((ref) => IslemDeposu(ref.watch(supabaseProvider)));

/// Firmanın tüm barkodları: barkod -> (ürün id, çarpan).
/// Bir kez yüklenir; okutmalar ağ beklemeden anında eşleşir.
final barkodHaritasiProvider = FutureProvider<Map<String, (String, double)>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(islemDeposuProvider).barkodHaritasi();
});

class IslemDeposu {
  IslemDeposu(this._db);
  final SupabaseClient _db;

  Future<Map<String, (String, double)>> barkodHaritasi() async {
    final satirlar = await _db.from('urun_barkod').select('barkod, urun_id, carpan');
    return {
      for (final s in satirlar)
        s['barkod'] as String: (s['urun_id'] as String, (s['carpan'] as num).toDouble()),
    };
  }

  /// Tanınmayan barkodu mevcut bir ürüne bağlar
  Future<void> barkodBagla(String firmaId, String urunId, String barkod) =>
      _db.from('urun_barkod').insert({'firma_id': firmaId, 'urun_id': urunId, 'barkod': barkod.trim()});

  /// Satış / alış kaydı: fiş, kalemler, stok, cari ve kasa tek transaction'da (islem_kaydet)
  Future<String> kaydet(Map<String, dynamic> islem) async =>
      await _db.rpc('islem_kaydet', params: {'p': islem}) as String;
}
