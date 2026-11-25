import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../features/ana_sayfa/ozet.dart';
import '../features/analiz/analiz.dart';
import '../features/calisan/calisan.dart';
import '../features/cari/cari_deposu.dart';
import '../features/islem/islem_deposu.dart';
import '../features/kasa/kasa_deposu.dart';
import '../features/kurulum/kurulum_deposu.dart';
import '../features/personel/personel.dart';
import '../features/rapor/rapor.dart';
import '../features/rapor/rapor_detay.dart';
import '../features/stok/stok_deposu.dart';
import '../features/uretim/uretim.dart';
import '../features/urun/urun_deposu.dart';

/// Stok, cari veya kasayı etkileyen her kayıttan sonra çağrılır: bu verilere bağlı
/// tüm ekranlar (geçmiş, hareketler, partiler, riskler, raporlar) güncel kalır.
void verileriYenile(WidgetRef ref) => tumunuYenile(ref.invalidate);

void tumunuYenile(void Function(ProviderOrFamily) yenile) {
  yenile(urunListesiProvider);
  yenile(arsivUrunleriProvider);
  yenile(acikLotlarProvider);
  yenile(cariListesiProvider);
  yenile(cariHareketleriProvider);
  yenile(kasaHareketleriProvider);
  yenile(kasaAraligiProvider);
  yenile(arsivCarileriProvider);
  yenile(islemListesiProvider);
  yenile(islemAraligiProvider);
  yenile(islemDetayProvider);
  yenile(anaSayfaOzetiProvider);
  yenile(sktRiskleriProvider);
  yenile(siparisOnerileriProvider);
  yenile(raporProvider);
  yenile(kdvProvider);
  yenile(nakitAkisiProvider);
  yenile(stokDegeriProvider);
  yenile(vadelerProvider);
  yenile(personelProvider);
  yenile(calisanlarProvider);
  yenile(rollerProvider);
  yenile(fireListesiProvider);
  yenile(gecmisSayimlarProvider);
  yenile(acikSayimProvider);
  yenile(barkodHaritasiProvider);
  yenile(kategorilerProvider);
  yenile(malzemeCikislariProvider);
  yenile(kurulumDurumuProvider);
}
