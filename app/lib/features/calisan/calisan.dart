import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';

class Calisan {
  const Calisan({required this.id, required this.adSoyad, required this.rol, required this.aktif});

  final String id;
  final String adSoyad;
  final Rol rol;
  final bool aktif;

  factory Calisan.json(Map<String, dynamic> j) => Calisan(
        id: j['id'] as String,
        adSoyad: j['ad_soyad'] as String,
        rol: Rol.oku(j['rol'] as String),
        aktif: j['aktif'] as bool,
      );
}

final calisanDeposuProvider = Provider((ref) => CalisanDeposu(ref.watch(supabaseProvider)));

final calisanlarProvider = FutureProvider<List<Calisan>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(calisanDeposuProvider).calisanlar();
});

class CalisanDeposu {
  CalisanDeposu(this._db);
  final SupabaseClient _db;

  Future<List<Calisan>> calisanlar() async {
    final satirlar = await _db.from('kullanici').select('id, ad_soyad, rol, aktif').order('ad_soyad');
    return satirlar.map(Calisan.json).toList();
  }

  /// Hesap açma yönetici anahtarı gerektirir; sunucu fonksiyonu üzerinden yapılır
  Future<void> ekle({required String adSoyad, required String eposta, required String sifre, required Rol rol}) =>
      _db.functions.invoke('calisan-yonet', body: {
        'eylem': 'ekle',
        'ad_soyad': adSoyad,
        'eposta': eposta,
        'sifre': sifre,
        'rol': rol.name,
      });

  Future<void> sifreSifirla(String kullaniciId, String sifre) => _db.functions.invoke('calisan-yonet', body: {
        'eylem': 'sifre_sifirla',
        'kullanici_id': kullaniciId,
        'sifre': sifre,
      });

  Future<void> rolDegistir(String id, Rol rol) => _db.from('kullanici').update({'rol': rol.name}).eq('id', id);

  /// Kapatılan çalışanın erişimi anında biter; kayıtları ve geçmişi korunur
  Future<void> aktifligiDegistir(String id, {required bool aktif}) =>
      _db.from('kullanici').update({'aktif': aktif}).eq('id', id);
}
