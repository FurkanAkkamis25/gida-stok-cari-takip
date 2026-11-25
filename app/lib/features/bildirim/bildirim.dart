import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../analiz/analiz.dart';
import '../cari/cari.dart';
import '../cari/cari_deposu.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';

enum BildirimTuru { skt, vade, stok }

class Bildirim {
  const Bildirim({
    required this.tur,
    required this.baslik,
    required this.aciklama,
    required this.yol,
    this.acil = false,
  });

  final BildirimTuru tur;
  final String baslik;
  final String aciklama;

  /// Dokununca açılacak ekran
  final String yol;

  /// Kırmızı (SKT geçti, vade geçti) / sarı
  final bool acil;
}

/// Uygulama içi bildirim merkezi: SKT riski yüksek partiler, vadesi geçen cariler,
/// tükenmek üzere olan ürünler. Rol para göremiyorsa vade bildirimleri gösterilmez.
/// Hepsi veritabanındaki görünümlerden anlık hesaplanır; en acil olanlar üstte.
///
/// Ayrı bir sağlayıcı yerine bileşen içinde hesaplanır: kayıt sonrası yenilenen
/// listelere (cari, risk) sağlayıcıdan sağlayıcıya bağlanmak, arka plandaki ekrana
/// dönülürken Riverpod'un çizim sırasında yenileme yapmaya çalışmasına yol açıyordu.
AsyncValue<List<Bildirim>> bildirimleriIzle(WidgetRef ref) {
  final rol = ref.watch(profilProvider).value?.rol;
  if (rol == null) return const AsyncData([]);
  final riskler = ref.watch(sktRiskleriProvider);
  final cariler = rol.paraGorur
      ? ref.watch(cariListesiProvider)
      : const AsyncData(<Cari>[]);
  final siparisler = rol.yapar(Yetki.depo)
      ? ref.watch(siparisOnerileriProvider)
      : const AsyncData(<SiparisOnerisi>[]);

  for (final a in <AsyncValue<Object>>[riskler, cariler, siparisler]) {
    if (a case AsyncError(:final error, :final stackTrace)) {
      return AsyncError(error, stackTrace);
    }
  }
  if (!riskler.hasValue || !cariler.hasValue || !siparisler.hasValue) {
    return const AsyncLoading();
  }
  return AsyncData(
    bildirimleriOlustur(riskler.value!, cariler.value!, siparisler.value!),
  );
}

/// Bildirimleri yeniden yükler
void bildirimleriYenile(WidgetRef ref) {
  ref.invalidate(sktRiskleriProvider);
  ref.invalidate(cariListesiProvider);
  ref.invalidate(siparisOnerileriProvider);
}

List<Bildirim> bildirimleriOlustur(
  List<SktRiski> riskler,
  List<Cari> cariler,
  List<SiparisOnerisi> siparisler,
) => [
  for (final r in riskler)
    if (r.seviye == RiskSeviyesi.suresiGecti)
      Bildirim(
        tur: BildirimTuru.skt,
        acil: true,
        baslik: '${r.urunAd}: SKT geçti',
        aciklama:
            'Parti ${r.lotNo} · ${miktar(r.kalan)} birim satışa sunulmamalı',
        yol: '/skt-riskleri',
      )
    else if (r.seviye == RiskSeviyesi.yuksek)
      Bildirim(
        tur: BildirimTuru.skt,
        baslik: '${r.urunAd}: SKT riski yüksek',
        aciklama:
            'SKT\'ye ${r.kalanGun} gün · tahmini ${miktar(r.tahminiFire)} birim fire',
        yol: '/skt-riskleri',
      ),
  for (final c in cariler)
    if (c.vadesiGecti)
      Bildirim(
        tur: BildirimTuru.vade,
        acil: true,
        baslik: '${c.ad}: vadesi geçen borç',
        aciklama: c.tip == CariTip.musteri
            ? '${para(c.gecikenTutar)} tahsil edilmedi'
            : '${para(c.gecikenTutar)} ödemesi gecikti',
        yol: '/cari/${c.id}',
      ),
  for (final s in siparisler)
    if (s.kacGunYeter != null && s.kacGunYeter! <= 3)
      Bildirim(
        tur: BildirimTuru.stok,
        baslik: '${s.ad}: tükenmek üzere',
        aciklama:
            'Stok ~${miktar(s.kacGunYeter!)} gün yeter · önerilen sipariş ${miktar(s.onerilenMiktar)}',
        yol: '/skt-riskleri',
      ),
]..sort((a, b) => (b.acil ? 1 : 0) - (a.acil ? 1 : 0));
