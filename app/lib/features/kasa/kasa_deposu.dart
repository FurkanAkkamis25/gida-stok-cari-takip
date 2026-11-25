import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/sayfala.dart';
import '../../core/supabase.dart';
import '../../shared/tarih_araligi.dart';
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

/// Kasa defteri: son tahsilat, ödeme ve giderler
final kasaHareketleriProvider = FutureProvider<List<KasaKaydi>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(kasaDeposuProvider).kasaHareketleri();
});

/// Takvimden seçilen aralıktaki kasa hareketlerinin tamamı
final kasaAraligiProvider = FutureProvider.family<List<KasaKaydi>, TarihAraligi>((ref, aralik) {
  ref.watch(oturumAcikProvider);
  return ref.watch(kasaDeposuProvider).kasaHareketleri(aralik: aralik);
});

const _kasaAlanlari = 'id, tur, tarih, tutar, yontem, durum, aciklama, islem_id, cari(ad), gider_kategori(ad)';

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

  /// Tahsilat, ödeme veya gider kaydı. [kayitId] formda bir kez üretilir: bağlantı
  /// kopup yeniden denenirse aynı kayıt ikinci kez yazılmaz.
  Future<void> kaydet({
    required String firmaId,
    required KasaTur tur,
    required double tutar,
    required KasaYontemi yontem,
    String? kayitId,
    String? cariId,
    String? giderKategoriId,
    String? aciklama,
  }) async {
    try {
      await _db.from('kasa_hareket').insert({
        'id': ?kayitId,
        'firma_id': firmaId,
        'tur': tur.name,
        'tutar': tutar,
        'yontem': yontem.name,
        'cari_id': ?cariId,
        'gider_kategori_id': ?giderKategoriId,
        if (aciklama != null && aciklama.trim().isNotEmpty) 'aciklama': aciklama.trim(),
      });
    } on PostgrestException catch (e) {
      // Aynı kimlik zaten yazılmış: ilk deneme sunucuya ulaşmış demektir
      if (kayitId == null || e.code != '23505') rethrow;
    }
  }

  /// Aralık verilmezse son 300 kayıt
  Future<List<KasaKaydi>> kasaHareketleri({TarihAraligi? aralik}) async {
    if (aralik != null) {
      final (bas, bit) = aralikSorgusu(aralik);
      final hepsi = await tumSatirlar((b, s) =>
          _db.from('kasa_hareket').select(_kasaAlanlari).gte('tarih', bas).lt('tarih', bit).order('tarih', ascending: false).order('id').range(b, s));
      return hepsi.map(KasaKaydi.json).toList();
    }
    final satirlar = await _db
        .from('kasa_hareket')
        .select(_kasaAlanlari)
        .order('tarih', ascending: false)
        .limit(300);
    return satirlar.map(KasaKaydi.json).toList();
  }

  /// Tek başına girilmiş tahsilat / ödeme / gideri iptal eder (yalnızca yönetici)
  Future<void> iptalEt(String id, String neden) => _db.rpc('kasa_iptal', params: {'p_hareket': id, 'p_neden': neden});

  Future<void> iptalGeriAl(String id) => _db.rpc('kasa_iptal_geri_al', params: {'p_hareket': id});

  /// İlk kurulumda girilen devir. Tablo henüz kurulmamışsa (göç çalıştırılmadıysa) yok sayılır.
  Future<List<CariHareketi>> _acilis(String cariId) async {
    try {
      final satirlar = await _db.from('cari_acilis').select('tutar, tarih').eq('cari_id', cariId);
      return [
        for (final s in satirlar)
          CariHareketi(
            tarih: DateTime.parse(s['tarih'] as String).toLocal(),
            baslik: 'Açılış bakiyesi (devir)',
            etki: (s['tutar'] as num).toDouble(),
          ),
      ];
    } on PostgrestException {
      return const [];
    }
  }

  Future<List<CariHareketi>> cariHareketleri(String cariId) async {
    final (islemler, kasa, acilis) = await (
      tumSatirlar((b, s) => _db
          .from('islem')
          .select('id, tip, tarih, genel_toplam, durum, aciklama, islem_kalemi(id)')
          .eq('cari_id', cariId)
          .order('id')
          .range(b, s)),
      tumSatirlar((b, s) => _db
          .from('kasa_hareket')
          .select('id, tur, tarih, tutar, yontem, durum, aciklama, islem_id')
          .eq('cari_id', cariId)
          .order('id')
          .range(b, s)),
      _acilis(cariId),
    ).wait;
    return [...islemler.map(islemHareketi), ...kasa.map(kasaHareketi), ...acilis]..sort((a, b) => b.tarih.compareTo(a.tarih));
  }
}
