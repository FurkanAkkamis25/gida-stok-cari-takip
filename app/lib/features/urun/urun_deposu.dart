import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/sayfala.dart';
import '../../core/supabase.dart';
import '../oturum/oturum.dart';
import 'urun.dart';

final urunDeposuProvider = Provider((ref) => UrunDeposu(ref.watch(supabaseProvider)));

/// Aktif ürünler, stoklarıyla birlikte (fiyatlar role göre gizlenmiş).
/// Oturum değişince (çıkış / başka kullanıcıyla giriş) sıfırlanır.
final urunListesiProvider = FutureProvider<List<Urun>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(urunDeposuProvider).urunler();
});

/// Arşivlenmiş ürünler
final arsivUrunleriProvider = FutureProvider<List<Urun>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(urunDeposuProvider).arsivUrunleri();
});

final kategorilerProvider = FutureProvider<List<Kategori>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(urunDeposuProvider).kategoriler();
});

class UrunDeposu {
  UrunDeposu(this._db);
  final SupabaseClient _db;

  Future<List<Urun>> urunler() async {
    final satirlar = await tumSatirlar((b, s) => _db.from('urun_gorunum').select().eq('aktif', true).order('ad').order('id').range(b, s));
    return satirlar.map(Urun.json).toList();
  }

  Future<List<Urun>> arsivUrunleri() async {
    final satirlar = await tumSatirlar((b, s) => _db.from('urun_gorunum').select().eq('aktif', false).order('ad').order('id').range(b, s));
    return satirlar.map(Urun.json).toList();
  }

  /// Arşivle / arşivden çıkar (yalnızca yönetici; veritabanı kuralı)
  Future<void> aktifligiDegistir(String id, {required bool aktif}) =>
      _db.from('urun').update({'aktif': aktif}).eq('id', id);

  /// Kalıcı siler. İşlem geçmişi olan ürünü veritabanı reddeder (23503), o ürün arşivlenir.
  Future<void> sil(String id) => _db.from('urun').delete().eq('id', id);

  Future<Urun> urun(String id) async =>
      Urun.json(await _db.from('urun_gorunum').select().eq('id', id).single());

  Future<List<UrunBarkod>> barkodlar(String urunId) async {
    final satirlar = await _db.from('urun_barkod').select().eq('urun_id', urunId).order('carpan');
    return satirlar.map(UrunBarkod.json).toList();
  }

  Future<List<Kategori>> kategoriler() async {
    final satirlar = await _db.from('kategori').select().order('ad');
    return satirlar.map(Kategori.json).toList();
  }

  Future<Kategori> kategoriEkle(String firmaId, String ad) async => Kategori.json(
        await _db.from('kategori').insert({'firma_id': firmaId, 'ad': ad.trim()}).select().single(),
      );

  /// Ürünü ve barkodlarını kaydeder; yeni ürünse oluşturur. Ürün id'sini döndürür.
  Future<String> kaydet({
    required String firmaId,
    required Urun urun,
    required List<UrunBarkod> barkodlar,
    required List<String> silinenBarkodlar,
  }) async {
    final veri = urun.yazilacak(firmaId);
    final String id;
    if (urun.id == null) {
      id = (await _db.from('urun').insert(veri).select('id').single())['id'] as String;
    } else {
      id = urun.id!;
      await _db.from('urun').update(veri).eq('id', id);
    }

    if (silinenBarkodlar.isNotEmpty) {
      await _db.from('urun_barkod').delete().inFilter('id', silinenBarkodlar);
    }
    final yeniler = barkodlar.where((b) => b.id == null).toList();
    if (yeniler.isNotEmpty) {
      await _db.from('urun_barkod').insert([
        for (final b in yeniler)
          {
            'firma_id': firmaId,
            'urun_id': id,
            'barkod': b.barkod.trim(),
            'carpan': b.carpan,
            'aciklama': b.aciklama,
          },
      ]);
    }
    return id;
  }
}
