import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/ana_sayfa/ozet.dart';
import '../features/analiz/analiz.dart';
import '../features/cari/cari_deposu.dart';
import '../features/islem/islem_deposu.dart';
import '../features/kasa/kasa_deposu.dart';
import '../features/rapor/rapor.dart';
import '../features/stok/stok_deposu.dart';
import '../features/urun/urun_deposu.dart';

/// Stok, cari veya kasayı etkileyen her kayıttan sonra çağrılır: bu verilere bağlı
/// tüm ekranlar (geçmiş, hareketler, partiler, riskler, raporlar) güncel kalır.
void verileriYenile(WidgetRef ref) {
  ref.invalidate(urunListesiProvider);
  ref.invalidate(arsivUrunleriProvider);
  ref.invalidate(acikLotlarProvider);
  ref.invalidate(cariListesiProvider);
  ref.invalidate(cariHareketleriProvider);
  ref.invalidate(islemListesiProvider);
  ref.invalidate(islemDetayProvider);
  ref.invalidate(anaSayfaOzetiProvider);
  ref.invalidate(sktRiskleriProvider);
  ref.invalidate(siparisOnerileriProvider);
  ref.invalidate(raporProvider);
}
