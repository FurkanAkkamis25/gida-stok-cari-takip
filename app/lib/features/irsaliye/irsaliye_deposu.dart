import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';

final irsaliyeDeposuProvider = Provider((ref) => IrsaliyeDeposu(ref.watch(supabaseProvider)));

/// Bir irsaliye satırı için aday ürün
class EslesmeAdayi {
  const EslesmeAdayi({required this.urunId, required this.ad, required this.skor, required this.ogrenilmis});

  final String urunId;
  final String ad;

  /// 0..1 benzerlik; öğrenilmiş eşleşmede 1
  final double skor;
  final bool ogrenilmis;
}

class IrsaliyeDeposu {
  IrsaliyeDeposu(this._db);
  final SupabaseClient _db;

  /// Önce bu tedarikçi için öğrenilmiş eşleşme, yoksa trigram benzerliği (urun_eslestir)
  Future<List<EslesmeAdayi>> adaylar(String metin, String? tedarikciId) async {
    final sonuc = await _db.rpc('urun_eslestir', params: {'p_metin': metin, 'p_tedarikci': tedarikciId}) as List;
    return [
      for (final r in sonuc.cast<Map<String, dynamic>>())
        EslesmeAdayi(
          urunId: r['urun_id'] as String,
          ad: r['ad'] as String,
          skor: (r['skor'] as num).toDouble(),
          ogrenilmis: r['kaynak'] == 'ogrenilmis',
        ),
    ];
  }

  /// Kullanıcının onayladığı eşleşmeyi hatırlar; aynı tedarikçinin aynı yazımı
  /// bir dahaki irsaliyede doğrudan eşleşir
  Future<void> ogren(String metin, String urunId, String? tedarikciId) =>
      _db.rpc('eslestirme_ogren', params: {'p_metin': metin, 'p_urun': urunId, 'p_tedarikci': tedarikciId});
}
