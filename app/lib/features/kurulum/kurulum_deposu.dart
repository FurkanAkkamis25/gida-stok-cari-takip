import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';
import '../oturum/oturum.dart';

final kurulumDeposuProvider = Provider((ref) => KurulumDeposu(ref.watch(supabaseProvider)));

final kurulumDurumuProvider = FutureProvider<KurulumDurumu>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(kurulumDeposuProvider).durum();
});

class KurulumDurumu {
  const KurulumDurumu({
    this.tamam = false,
    this.eksiStok = false,
    this.uretimYapar = false,
    this.urun = 0,
    this.stoklu = 0,
    this.musteri = 0,
    this.tedarikci = 0,
    this.calisan = 1,
    this.nakit = 0,
    this.havale = 0,
  });

  final bool tamam;

  /// Stok girilmeden satışa izin veriliyor
  final bool eksiStok;
  final bool uretimYapar;
  final int urun;
  final int stoklu;
  final int musteri;
  final int tedarikci;
  final int calisan;
  final double nakit;
  final double havale;

  bool get urunHazir => urun > 0 && (stoklu > 0 || eksiStok);
  bool get cariHazir => musteri + tedarikci > 0;
  bool get kasaHazir => nakit + havale > 0;

  factory KurulumDurumu.json(Map<String, dynamic> j) => KurulumDurumu(
        tamam: j['tamam'] as bool,
        eksiStok: j['eksi_stok'] as bool,
        uretimYapar: (j['uretim_yapar'] ?? false) as bool,
        urun: j['urun'] as int,
        stoklu: j['stoklu'] as int,
        musteri: j['musteri'] as int,
        tedarikci: j['tedarikci'] as int,
        calisan: j['calisan'] as int,
        nakit: (j['nakit'] as num).toDouble(),
        havale: (j['havale'] as num).toDouble(),
      );
}

/// Aktarımın sunucudaki sonucu
class AktarimOzeti {
  const AktarimOzeti({this.yeni = 0, this.mevcut = 0, this.acilis = 0, this.atlanan = const [], this.idler = const []});

  final int yeni;
  final int mevcut;

  /// Açılış stoku / bakiyesi yazılan kayıt sayısı
  final int acilis;

  /// Hareket gördüğü için açılışı yazılmayanlar
  final List<String> atlanan;

  /// Yeni eklenenler; aktarım geri alınırken silinir
  final List<String> idler;

  AktarimOzeti operator +(AktarimOzeti o) => AktarimOzeti(
        yeni: yeni + o.yeni,
        mevcut: mevcut + o.mevcut,
        acilis: acilis + o.acilis,
        atlanan: [...atlanan, ...o.atlanan],
        idler: [...idler, ...o.idler],
      );

  factory AktarimOzeti.json(Map<String, dynamic> j) => AktarimOzeti(
        yeni: j['yeni'] as int,
        mevcut: j['mevcut'] as int,
        acilis: j['acilis'] as int,
        atlanan: (j['atlanan'] as List).cast<String>(),
        idler: ((j['idler'] ?? const []) as List).cast<String>(),
      );
}

class KurulumDeposu {
  KurulumDeposu(this._db);
  final SupabaseClient _db;

  Future<KurulumDurumu> durum() async => KurulumDurumu.json(await _db.rpc<Map<String, dynamic>>('kurulum_durumu'));

  Future<void> bitir({required bool tamam}) => _db.rpc('kurulum_bitir', params: {'p_tamam': tamam});

  Future<AktarimOzeti> urunAktar(List<Map<String, Object?>> kayitlar) async =>
      AktarimOzeti.json(await _db.rpc<Map<String, dynamic>>('urun_aktar', params: {'p': kayitlar}));

  Future<AktarimOzeti> cariAktar(List<Map<String, Object?>> kayitlar) async =>
      AktarimOzeti.json(await _db.rpc<Map<String, dynamic>>('cari_aktar', params: {'p': kayitlar}));

  /// Yeni eklenen kayıtları siler, işlem görenlere dokunmaz: (silinen, kalan)
  Future<(int, int)> aktarimGeriAl({List<String> urunler = const [], List<String> cariler = const []}) async {
    final s = await _db.rpc<Map<String, dynamic>>('aktarim_geri_al', params: {'p_urunler': urunler, 'p_cariler': cariler});
    return (s['silinen'] as int, s['kalan'] as int);
  }

  /// Ürünün açılış stokunu verilen partilerle değiştirir
  Future<void> acilisStok(String urunId, List<Map<String, Object?>> partiler) =>
      _db.rpc('acilis_stok', params: {'p_urun': urunId, 'p_partiler': partiler});

  /// + cari bize borçlu, - biz borçluyuz, 0 kaldırır
  Future<void> acilisBakiye(String cariId, double tutar) =>
      _db.rpc('acilis_bakiye', params: {'p_cari': cariId, 'p_tutar': tutar});

  Future<void> acilisKasa({required double nakit, required double havale}) =>
      _db.rpc('acilis_kasa', params: {'p_nakit': nakit, 'p_havale': havale});

  /// Stok girilmeden satış yapılabilsin (kademeli geçiş)
  Future<void> eksiStokIzni(String firmaId, {required bool izin}) =>
      _db.from('firma').update({'eksi_stok_izni': izin}).eq('id', firmaId);
}
