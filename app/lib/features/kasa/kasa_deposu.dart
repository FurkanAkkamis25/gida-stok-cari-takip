import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';
import '../oturum/oturum.dart';
import 'kasa.dart';

final kasaDeposuProvider = Provider((ref) => KasaDeposu(ref.watch(supabaseProvider)));

final giderKategorileriProvider = FutureProvider<List<GiderKategori>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(kasaDeposuProvider).giderKategorileri();
});

/// Bir carinin tüm hareketleri, en yeni üstte
final cariHareketleriProvider = FutureProvider.family<List<CariHareketi>, String>((ref, cariId) {
  ref.watch(oturumAcikProvider);
  return ref.watch(kasaDeposuProvider).cariHareketleri(cariId);
});

class KasaDeposu {
  KasaDeposu(this._db);
  final SupabaseClient _db;

  Future<List<GiderKategori>> giderKategorileri() async {
    final satirlar = await _db.from('gider_kategori').select().order('ad');
    return satirlar.map(GiderKategori.json).toList();
  }

  Future<GiderKategori> giderKategorisiEkle(String firmaId, String ad) async => GiderKategori.json(
        await _db.from('gider_kategori').insert({'firma_id': firmaId, 'ad': ad.trim()}).select().single(),
      );

  /// Tahsilat, ödeme veya gider kaydı
  Future<void> kaydet({
    required String firmaId,
    required KasaTur tur,
    required double tutar,
    required KasaYontemi yontem,
    String? cariId,
    String? giderKategoriId,
    String? aciklama,
  }) =>
      _db.from('kasa_hareket').insert({
        'firma_id': firmaId,
        'tur': tur.name,
        'tutar': tutar,
        'yontem': yontem.name,
        'cari_id': ?cariId,
        'gider_kategori_id': ?giderKategoriId,
        if (aciklama != null && aciklama.trim().isNotEmpty) 'aciklama': aciklama.trim(),
      });

  Future<List<CariHareketi>> cariHareketleri(String cariId) async {
    final (islemler, kasa) = await (
      _db
          .from('islem')
          .select('id, tip, tarih, genel_toplam, durum, aciklama, islem_kalemi(id)')
          .eq('cari_id', cariId),
      _db.from('kasa_hareket').select('tur, tarih, tutar, yontem, durum, aciklama, islem_id').eq('cari_id', cariId),
    ).wait;
    return [...islemler.map(islemHareketi), ...kasa.map(kasaHareketi)]..sort((a, b) => b.tarih.compareTo(a.tarih));
  }
}
