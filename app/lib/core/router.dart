import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/analiz/skt_riskleri_ekrani.dart';
import '../features/ana_sayfa/ana_sayfa_ekrani.dart';
import '../features/bildirim/bildirim_ekrani.dart';
import '../features/calisan/calisanlar_ekrani.dart';
import '../features/cari/cari.dart';
import '../features/cari/cari_detay_ekrani.dart';
import '../features/cari/cari_formu_ekrani.dart';
import '../features/cari/cari_listesi_ekrani.dart';
import '../features/giris/giris_ekrani.dart';
import '../features/islem/islem.dart';
import '../features/islem/islem_detay_ekrani.dart';
import '../features/islem/islem_ekrani.dart';
import '../features/islem/islem_gecmisi_ekrani.dart';
import '../features/irsaliye/irsaliye_ekrani.dart';
import '../features/kasa/kasa.dart';
import '../features/kasa/kasa_islem_ekrani.dart';
import '../features/oturum/oturum.dart';
import '../features/oturum/profil.dart';
import '../features/rapor/rapor_ekrani.dart';
import '../features/stok/fire_ekrani.dart';
import '../features/stok/sayim_ekrani.dart';
import '../features/urun/urun_formu_ekrani.dart';
import '../features/urun/urun_listesi_ekrani.dart';
import '../shared/ana_iskelet.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // Oturum veya rol değişince yönlendirme kuralları yeniden değerlendirilir
  final yenile = ValueNotifier(0);
  ref.listen(oturumAcikProvider, (_, _) => yenile.value++);
  ref.listen(profilProvider, (_, _) => yenile.value++);
  ref.onDispose(yenile.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: yenile,
    redirect: (_, durum) {
      final girisEkraninda = durum.matchedLocation == '/giris';
      if (!ref.read(oturumAcikProvider)) {
        return girisEkraninda ? null : '/giris';
      }
      if (girisEkraninda) return '/';
      // Raporlar sadece yöneticiye açık
      final rol = ref.read(profilProvider).value?.rol;
      const yoneticiEkranlari = {'/raporlar', '/calisanlar'};
      if (yoneticiEkranlari.contains(durum.matchedLocation) && rol != null && rol != Rol.patron) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/giris', builder: (_, _) => const GirisEkrani()),

      // Alt menülü ana bölümler; her sekme kendi gezinme geçmişini korur
      StatefulShellRoute.indexedStack(
        builder: (_, _, kabuk) => AnaIskelet(kabuk: kabuk),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const AnaSayfaEkrani()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/cariler',
                builder: (_, _) => const CariListesiEkrani(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/urunler',
                builder: (_, _) => const UrunListesiEkrani(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/raporlar', builder: (_, _) => const RaporEkrani()),
            ],
          ),
        ],
      ),

      // Tam ekran sayfalar: profil yüklenene kadar bekletilir
      ShellRoute(
        builder: (_, _, sayfa) => ProfilKapisi(child: sayfa),
        routes: [
          // Kart formları (tam ekran)
          GoRoute(
            path: '/urun/yeni',
            builder: (_, durum) =>
                UrunFormuEkrani(barkod: durum.uri.queryParameters['barkod']),
          ),
          GoRoute(
            path: '/urun/:id',
            builder: (_, durum) =>
                UrunFormuEkrani(urunId: durum.pathParameters['id']),
          ),
          GoRoute(
            path: '/cari/yeni',
            builder: (_, durum) => CariFormuEkrani(
              tip:
                  CariTip.values
                      .asNameMap()[durum.uri.queryParameters['tip']] ??
                  CariTip.musteri,
            ),
          ),
          GoRoute(
            path: '/cari/:id',
            builder: (_, durum) =>
                CariDetayEkrani(cariId: durum.pathParameters['id']!),
          ),
          GoRoute(
            path: '/cari/:id/duzenle',
            builder: (_, durum) =>
                CariFormuEkrani(cariId: durum.pathParameters['id']),
          ),

          // Hızlı işlemler
          // ?cari=<id> ile önceden seçili cari (cari detayından gelindiğinde)
          GoRoute(
            path: '/satis',
            builder: (_, d) => IslemEkrani(
              tip: IslemTip.satis,
              cariId: d.uri.queryParameters['cari'],
              taslak: d.extra as IslemTaslagi?,
            ),
          ),
          GoRoute(
            path: '/alis',
            builder: (_, d) => IslemEkrani(
              tip: IslemTip.alis,
              cariId: d.uri.queryParameters['cari'],
              taslak: d.extra as IslemTaslagi?,
            ),
          ),
          for (final tur in KasaTur.values)
            GoRoute(
              path: '/${tur.name}',
              builder: (_, d) => KasaIslemEkrani(
                tur: tur,
                cariId: d.uri.queryParameters['cari'],
              ),
            ),
          GoRoute(path: '/fire', builder: (_, _) => const FireEkrani()),
          GoRoute(path: '/irsaliye', builder: (_, _) => const IrsaliyeEkrani()),
          GoRoute(path: '/sayim', builder: (_, _) => const SayimEkrani()),
          GoRoute(
            path: '/islemler',
            builder: (_, _) => const IslemGecmisiEkrani(),
          ),
          GoRoute(
            path: '/islem/:id',
            builder: (_, d) =>
                IslemDetayEkrani(islemId: d.pathParameters['id']!),
          ),
          GoRoute(
            path: '/skt-riskleri',
            builder: (_, _) => const SktRiskleriEkrani(),
          ),
          GoRoute(path: '/calisanlar', builder: (_, _) => const CalisanlarEkrani()),
          GoRoute(path: '/bildirimler', builder: (_, _) => const BildirimEkrani()),
        ],
      ),
    ],
  );
});
