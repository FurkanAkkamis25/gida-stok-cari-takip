import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/sayfala.dart';
import '../../core/supabase.dart';
import '../../shared/tarih_araligi.dart';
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

/// Takvimden seçilen aralıktaki işlemlerin tamamı
final islemAraligiProvider = FutureProvider.family<List<IslemOzeti>, TarihAraligi>((ref, aralik) {
  ref.watch(oturumAcikProvider);
  return ref.watch(islemDeposuProvider).islemler(aralik: aralik);
});

final islemDetayProvider = FutureProvider.family<(IslemOzeti, List<IslemKalemi>), String>((ref, id) {
  ref.watch(oturumAcikProvider);
  return ref.watch(islemDeposuProvider).islemDetay(id);
});

const _ozetAlanlari = 'id, tip, tarih, ara_toplam, genel_toplam, durum, cari_id, aciklama, iptal_nedeni, cari:cari_id(ad), islem_kalemi(id)';

class IslemDeposu {
  IslemDeposu(this._db);
  final SupabaseClient _db;

  Future<Map<String, (String, double)>> barkodHaritasi() async {
    final satirlar = await tumSatirlar((b, s) => _db.from('urun_barkod').select('barkod, urun_id, carpan').order('id').range(b, s));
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

  /// Aralık verilmezse son 200 işlem
  Future<List<IslemOzeti>> islemler({TarihAraligi? aralik}) async {
    if (aralik != null) {
      final (bas, bit) = aralikSorgusu(aralik);
      final hepsi = await tumSatirlar((b, s) =>
          _db.from('islem').select(_ozetAlanlari).gte('tarih', bas).lt('tarih', bit).order('tarih', ascending: false).order('id').range(b, s));
      return hepsi.map(IslemOzeti.json).toList();
    }
    final satirlar = await _db.from('islem').select(_ozetAlanlari).order('tarih', ascending: false).limit(200);
    return satirlar.map(IslemOzeti.json).toList();
  }

  Future<(IslemOzeti, List<IslemKalemi>)> islemDetay(String id) async {
    final (ozet, kalemler, iadeler) = await (
      _db.from('islem').select(_ozetAlanlari).eq('id', id).single(),
      _db
          .from('islem_kalemi')
          .select('id, urun_id, miktar, birim_fiyat, iskonto_orani, satir_toplam, urun:urun_id(ad, birim)')
          .eq('islem_id', id),
      _db.from('islem').select('islem_kalemi(urun_id, miktar)').eq('asil_islem_id', id).eq('durum', 'aktif'),
    ).wait;
    // Önceki iadeleri ürün başına topla, aynı üründen birden çok kalem varsa sırayla dağıt
    final kalan = <String, double>{};
    for (final iade in iadeler) {
      for (final k in (iade['islem_kalemi'] as List).cast<Map<String, dynamic>>()) {
        final u = k['urun_id'] as String;
        kalan[u] = (kalan[u] ?? 0) + (k['miktar'] as num).toDouble();
      }
    }
    return (
      IslemOzeti.json(ozet),
      kalemler.map(IslemKalemi.json).map((k) {
        final dusulen = (kalan[k.urunId] ?? 0).clamp(0, k.miktar).toDouble();
        kalan[k.urunId] = (kalan[k.urunId] ?? 0) - dusulen;
        return k.iadeIle(dusulen);
      }).toList(),
    );
  }

  /// İade: fiyat ve iskonto sunucuda asıl işlemden alınır, satılandan fazlası reddedilir.
  Future<String> iadeKaydet(String asilId, List<(String, double)> kalemler, {required bool paraIadesi}) async =>
      await _db.rpc('iade_kaydet', params: {
        'p_asil': asilId,
        'p_kalemler': [
          for (final (id, miktar) in kalemler)
            if (miktar > 0) {'kalem_id': id, 'miktar': miktar},
        ],
        'p_para_iadesi': paraIadesi,
      }) as String;

  /// İptal: kayıt silinmez; stok ve kasa geri alınır (yalnızca yönetici)
  Future<void> iptalEt(String id, String neden) =>
      _db.rpc('islem_iptal', params: {'p_islem': id, 'p_neden': neden});

  /// Yanlışlıkla iptal edilen işlem yeniden geçerli olur
  Future<void> iptalGeriAl(String id) => _db.rpc('islem_iptal_geri_al', params: {'p_islem': id});
}
