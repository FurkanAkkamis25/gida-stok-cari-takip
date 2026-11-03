import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';
import '../oturum/oturum.dart';
import 'islem.dart';

final islemDeposuProvider = Provider((ref) => IslemDeposu(ref.watch(supabaseProvider)));

/// Firmanın tüm barkodları: barkod -> (ürün id, çarpan).
/// Bir kez yüklenir; okutmalar ağ beklemeden anında eşleşir.
final barkodHaritasiProvider = FutureProvider<Map<String, (String, double)>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(islemDeposuProvider).barkodHaritasi();
});

/// Son işlemler (rolün görebildiği türler; RLS süzer), en yeni üstte
final islemListesiProvider = FutureProvider<List<IslemOzeti>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(islemDeposuProvider).islemler();
});

final islemDetayProvider = FutureProvider.family<(IslemOzeti, List<IslemKalemi>), String>((ref, id) {
  ref.watch(oturumAcikProvider);
  return ref.watch(islemDeposuProvider).islemDetay(id);
});

const _ozetAlanlari = 'id, tip, tarih, genel_toplam, durum, cari_id, aciklama, iptal_nedeni, cari:cari_id(ad), islem_kalemi(id)';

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

  Future<List<IslemOzeti>> islemler() async {
    final satirlar = await _db.from('islem').select(_ozetAlanlari).order('tarih', ascending: false).limit(200);
    return satirlar.map(IslemOzeti.json).toList();
  }

  Future<(IslemOzeti, List<IslemKalemi>)> islemDetay(String id) async {
    final (ozet, kalemler) = await (
      _db.from('islem').select(_ozetAlanlari).eq('id', id).single(),
      _db
          .from('islem_kalemi')
          .select('urun_id, miktar, birim_fiyat, iskonto_orani, satir_toplam, urun:urun_id(ad, birim)')
          .eq('islem_id', id),
    ).wait;
    return (IslemOzeti.json(ozet), kalemler.map(IslemKalemi.json).toList());
  }

  /// İptal: kayıt silinmez; stok ve kasa geri alınır (yalnızca yönetici)
  Future<void> iptalEt(String id, String neden) =>
      _db.rpc('islem_iptal', params: {'p_islem': id, 'p_neden': neden});
}
