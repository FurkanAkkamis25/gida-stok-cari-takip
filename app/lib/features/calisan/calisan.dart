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

  factory Calisan.json(Map<String, dynamic> j, {List<Rol> ozeller = const []}) => Calisan(
        id: j['id'] as String,
        adSoyad: j['ad_soyad'] as String,
        rol: Rol.oku(j['rol'] as String, rolId: j['rol_id'] as String?, ozeller: ozeller),
        aktif: j['aktif'] as bool,
      );
}

final calisanDeposuProvider = Provider((ref) => CalisanDeposu(ref.watch(supabaseProvider)));

final calisanlarProvider = FutureProvider<List<Calisan>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(calisanDeposuProvider).calisanlar();
});

final rollerProvider = FutureProvider<List<Rol>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(calisanDeposuProvider).roller();
});

class CalisanDeposu {
  CalisanDeposu(this._db);
  final SupabaseClient _db;

  Future<List<Calisan>> calisanlar() async {
    final (satirlar, ozeller) = await (
      _db.from('kullanici').select().isFilter('silinme', null).order('ad_soyad'),
      roller(),
    ).wait;
    return [for (final s in satirlar) Calisan.json(s, ozeller: ozeller)];
  }

  /// Hesap açma yönetici anahtarı gerektirir; sunucu fonksiyonu üzerinden yapılır
  Future<void> ekle({required String adSoyad, required String eposta, required String sifre, required Rol rol}) =>
      _db.functions.invoke('calisan-yonet', body: {
        'eylem': 'ekle',
        'ad_soyad': adSoyad,
        'eposta': eposta,
        'sifre': sifre,
        'rol': rol.ad,
        'rol_id': ?rol.id,
      });

  Future<void> sifreSifirla(String kullaniciId, String sifre) => _db.functions.invoke('calisan-yonet', body: {
        'eylem': 'sifre_sifirla',
        'kullanici_id': kullaniciId,
        'sifre': sifre,
      });

  /// Giriş hesabı kalıcı olarak silinir; yaptığı işlemler kayıtlarda kalır
  Future<void> sil(String kullaniciId) => _db.functions.invoke('calisan-yonet', body: {
        'eylem': 'sil',
        'kullanici_id': kullaniciId,
      });

  Future<void> rolDegistir(String id, Rol rol) => _db.from('kullanici').update({'rol': rol.ad, 'rol_id': ?rol.id}).eq('id', id);

  /// İşletmenin kendi tanımladığı roller
  Future<List<Rol>> roller() async {
    try {
      return (await _db.from('calisan_rolu').select().order('ad')).map(Rol.ozelJson).toList();
    } on PostgrestException {
      return const []; // Göç henüz çalıştırılmadı
    }
  }

  /// Yeni rol açar ([id] null) veya var olanı değiştirir; değişiklik çalışanlara hemen yansır
  Future<void> rolKaydet({required String firmaId, String? id, required String ad, required Set<Yetki> yetkiler}) {
    final veri = {'ad': ad.trim(), 'yetkiler': [for (final y in yetkiler) y.kod]};
    return id == null
        ? _db.from('calisan_rolu').insert({...veri, 'firma_id': firmaId})
        : _db.from('calisan_rolu').update(veri).eq('id', id);
  }

  Future<void> rolSil(String id) => _db.from('calisan_rolu').delete().eq('id', id);

  /// Kapatılan çalışanın erişimi anında biter; kayıtları ve geçmişi korunur
  Future<void> aktifligiDegistir(String id, {required bool aktif}) =>
      _db.from('kullanici').update({'aktif': aktif}).eq('id', id);
}
