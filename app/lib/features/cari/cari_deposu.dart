import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/sayfala.dart';
import '../../core/supabase.dart';
import '../oturum/oturum.dart';
import 'cari.dart';

final cariDeposuProvider = Provider((ref) => CariDeposu(ref.watch(supabaseProvider)));

/// Aktif cariler bakiyeleriyle; borcu en yüksek olan üstte
final cariListesiProvider = FutureProvider<List<Cari>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(cariDeposuProvider).cariler();
});

/// Arşivlenmiş cariler (yalnızca yönetici görür)
final arsivCarileriProvider = FutureProvider<List<Cari>>((ref) {
  ref.watch(oturumAcikProvider);
  return ref.watch(cariDeposuProvider).arsivCariler();
});

class CariDeposu {
  CariDeposu(this._db);
  final SupabaseClient _db;

  Future<List<Cari>> cariler() async {
    final satirlar = await tumSatirlar((b, s) => _db.from('cari_bakiye').select().eq('aktif', true).order('cari_id').range(b, s));
    return satirlar.map(Cari.bakiyeJson).toList()
      ..sort((a, b) => b.bakiye.abs().compareTo(a.bakiye.abs()));
  }

  Future<Cari> cari(String id) async =>
      Cari.json(await _db.from('cari').select().eq('id', id).single());

  Future<String> kaydet(String firmaId, Cari cari) async {
    final veri = cari.yazilacak(firmaId);
    if (cari.id == null) {
      return (await _db.from('cari').insert(veri).select('id').single())['id'] as String;
    }
    await _db.from('cari').update(veri).eq('id', cari.id!);
    return cari.id!;
  }

  Future<List<Cari>> arsivCariler() async {
    final satirlar = await tumSatirlar((b, s) => _db.from('cari_bakiye').select().eq('aktif', false).order('ad').order('cari_id').range(b, s));
    return satirlar.map(Cari.bakiyeJson).toList();
  }

  /// Arşivlenen carinin geçmişi ve bakiyesi korunur; yalnızca listelerden kalkar
  Future<void> aktifligiDegistir(String id, {required bool aktif}) =>
      _db.from('cari').update({'aktif': aktif}).eq('id', id);

  /// Hiç hareketi olmayan cari silinebilir; hareketi varsa veritabanı reddeder
  Future<void> sil(String id) => _db.from('cari').delete().eq('id', id);
}
