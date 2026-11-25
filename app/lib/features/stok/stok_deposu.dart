import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/sayfala.dart';
import '../../core/supabase.dart';
import '../oturum/oturum.dart';
import 'stok.dart';

final stokDeposuProvider = Provider((ref) => StokDeposu(ref.watch(supabaseProvider)));

/// Kalanı olan tüm partiler, ürün id'sine göre FEFO sırasıyla
final acikLotlarProvider = FutureProvider<Map<String, List<Lot>>>((ref) async {
  ref.watch(oturumAcikProvider);
  final lotlar = await ref.watch(stokDeposuProvider).acikLotlar();
  final harita = <String, List<Lot>>{};
  for (final l in lotlar) {
    harita.putIfAbsent(l.urunId, () => []).add(l);
  }
  for (final liste in harita.values) {
    liste.sort(fefoSirasi);
  }
  return harita;
});

/// Firmanın açık (tamamlanmamış) sayımı ve sayılan kalemleri; açık sayım yoksa null
final acikSayimProvider = FutureProvider<(String, List<SayimKalemi>)?>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(stokDeposuProvider).acikSayim();
});

/// Son fireler; geri alınabilir
final fireListesiProvider = FutureProvider<List<FireKaydi>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(stokDeposuProvider).fireler();
});

/// Tamamlanmış son sayımlar
final gecmisSayimlarProvider = FutureProvider<List<GecmisSayim>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(stokDeposuProvider).gecmisSayimlar();
});

class StokDeposu {
  StokDeposu(this._db);
  final SupabaseClient _db;

  Future<List<Lot>> acikLotlar() async {
    final satirlar = await tumSatirlar(
      (b, s) => _db.from('lot_stok').select('lot_id, urun_id, lot_no, skt, kalan').gt('kalan', 0).order('lot_id').range(b, s),
    );
    return satirlar.map(Lot.json).toList();
  }

  /// Fire / zayi. Parti verilmezse veritabanı FEFO ile SKT'si en yakın partiden düşer.
  Future<void> fireKaydet({
    required String urunId,
    required double miktar,
    required FireNeden neden,
    String? lotId,
    String? aciklama,
  }) =>
      _db.rpc('fire_kaydet', params: {
        'p_urun': urunId,
        'p_miktar': miktar,
        'p_neden': neden.veritabaniAdi,
        'p_lot': lotId,
        'p_aciklama': (aciklama == null || aciklama.trim().isEmpty) ? null : aciklama.trim(),
      });

  Future<List<FireKaydi>> fireler() async {
    try {
      final satirlar = await _db
          .from('stok_hareket')
          .select('id, urun_id, miktar, fire_nedeni, tarih, geri_alindi, urun(ad, birim)')
          .eq('tur', 'fire')
          .order('tarih', ascending: false)
          .limit(60);
      return FireKaydi.grupla(satirlar);
    } on PostgrestException {
      return const []; // Göç henüz çalıştırılmadı
    }
  }

  Future<void> fireGeriAl(String hareketId) => _db.rpc('fire_geri_al', params: {'p_hareket': hareketId});

  Future<List<GecmisSayim>> gecmisSayimlar() async {
    final satirlar = await _db
        .from('sayim')
        .select('id, tarih, durum, sayim_kalemi(id)')
        .neq('durum', 'acik')
        .order('tarih', ascending: false)
        .limit(10);
    return satirlar.map(GecmisSayim.json).toList();
  }

  Future<void> sayimGeriAl(String sayimId) => _db.rpc('sayim_geri_al', params: {'p_sayim': sayimId});

  Future<(String, List<SayimKalemi>)?> acikSayim() async {
    final sayim = await _db.from('sayim').select('id').eq('durum', 'acik').order('tarih', ascending: false).limit(1).maybeSingle();
    if (sayim == null) return null;
    final id = sayim['id'] as String;
    final kalemler = await _db.from('sayim_kalemi').select('urun_id, sayilan_miktar').eq('sayim_id', id);
    return (
      id,
      [
        for (final k in kalemler)
          SayimKalemi(urunId: k['urun_id'] as String, sayilan: (k['sayilan_miktar'] as num).toDouble()),
      ],
    );
  }

  Future<String> sayimBaslat(String firmaId) async =>
      (await _db.from('sayim').insert({'firma_id': firmaId}).select('id').single())['id'] as String;

  /// Ürün bazında sayılan miktarı yazar (aynı ürün tekrar sayılırsa günceller)
  Future<void> sayimKalemiYaz(String firmaId, String sayimId, String urunId, double sayilan) async {
    final mevcut = await _db
        .from('sayim_kalemi')
        .select('id')
        .eq('sayim_id', sayimId)
        .eq('urun_id', urunId)
        .isFilter('lot_id', null)
        .maybeSingle();
    if (mevcut == null) {
      await _db.from('sayim_kalemi').insert({
        'firma_id': firmaId,
        'sayim_id': sayimId,
        'urun_id': urunId,
        'sayilan_miktar': sayilan,
      });
    } else {
      await _db.from('sayim_kalemi').update({'sayilan_miktar': sayilan}).eq('id', mevcut['id'] as String);
    }
  }

  /// Sayılan ile sistemdeki fark kadar düzeltme hareketi yazılır, sayım kapanır
  Future<void> sayimTamamla(String sayimId) => _db.rpc('sayim_tamamla', params: {'p_sayim': sayimId});

  /// Açık sayımı stoka dokunmadan siler
  Future<void> sayimVazgec(String sayimId) => _db.rpc('sayim_vazgec', params: {'p_sayim': sayimId});
}
