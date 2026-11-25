import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/analiz/skt_riskleri_ekrani.dart';
import '../features/ana_sayfa/ana_sayfa_ekrani.dart';
import '../features/bildirim/bildirim_ekrani.dart';
import '../features/calisan/calisanlar_ekrani.dart';
import '../features/calisan/roller_ekrani.dart';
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
import '../features/kasa/kasa_defteri_ekrani.dart';
import '../features/kasa/kasa_islem_ekrani.dart';
import '../features/kurulum/acilis_bakiye_ekrani.dart';
import '../features/kurulum/acilis_stok_ekrani.dart';
import '../features/kurulum/aktarim.dart';
import '../features/kurulum/aktarim_ekrani.dart';
import '../features/kurulum/hizli_urun_ekrani.dart';
import '../features/kurulum/kurulum_ekrani.dart';
import '../features/oturum/oturum.dart';
import '../features/oturum/profil.dart';
import '../features/personel/personel_ekrani.dart';
import '../features/rapor/rapor_detay_ekrani.dart';
import '../features/rapor/rapor_ekrani.dart';
import '../features/stok/fire_ekrani.dart';
import '../features/stok/sayim_ekrani.dart';
import '../features/uretim/malzeme_cikis_ekrani.dart';
import '../features/urun/urun_formu_ekrani.dart';
import '../features/urun/urun_listesi_ekrani.dart';
import '../shared/ana_iskelet.dart';
import '../shared/masaustu.dart';
import '../shared/tarih_araligi.dart';

/// Rol bu sayfayı açabilir mi? (Asıl denetim veritabanındadır.)
bool _acik(Rol rol, String yol) {
  if (yol.startsWith('/kurulum') || yol == '/calisanlar' || yol == '/roller') return rol.yonetici;
  return switch (yol) {
    '/raporlar' => rol.yapar(Yetki.rapor),
    _ when yol.startsWith('/rapor/') => rol.yapar(Yetki.rapor),
    _ when yol.startsWith('/personel') => rol.yapar(Yetki.personel),
    '/kasa' || '/tahsilat' || '/odeme' || '/gider' => rol.yapar(Yetki.kasa),
    '/satis' => rol.yapar(Yetki.satis),
    '/alis' || '/irsaliye' || '/fire' || '/sayim' || '/malzeme-cikis' => rol.yapar(Yetki.depo),
    _ => true,
  };
}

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
      final rol = ref.read(profilProvider).value?.rol;
      if (rol != null && !_acik(rol, durum.matchedLocation)) return '/';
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
                builder: (_, d) => CariListesiEkrani(istek: d.extra),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/urunler',
                builder: (_, d) => UrunListesiEkrani(istek: d.extra),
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

      // Tam ekran sayfalar: profil yüklenene kadar bekletilir. Ortak kabuk (ShellRoute) yerine
      // her sayfa tek tek sarılır; kabuk içindeki sayfada geri oku çıkmıyordu.
      // Tablolu sayfalar dışındakiler masaüstünde okunur genişlikte (DarSayfa) açılır
      ...[
          // Kart formları (tam ekran)
          GoRoute(
            path: '/urun/yeni',
            builder: (_, durum) =>
                DarSayfa(child: UrunFormuEkrani(barkod: durum.uri.queryParameters['barkod'])),
          ),
          GoRoute(
            path: '/urun/:id',
            builder: (_, durum) =>
                DarSayfa(child: UrunFormuEkrani(urunId: durum.pathParameters['id'])),
          ),
          GoRoute(
            path: '/cari/yeni',
            builder: (_, durum) => DarSayfa(child: CariFormuEkrani(
              tip:
                  CariTip.values
                      .asNameMap()[durum.uri.queryParameters['tip']] ??
                  CariTip.musteri,
            )),
          ),
          GoRoute(
            path: '/cari/:id',
            builder: (_, durum) =>
                CariDetayEkrani(cariId: durum.pathParameters['id']!),
          ),
          GoRoute(
            path: '/cari/:id/duzenle',
            builder: (_, durum) =>
                DarSayfa(child: CariFormuEkrani(cariId: durum.pathParameters['id'])),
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
              builder: (_, d) => DarSayfa(child: KasaIslemEkrani(
                tur: tur,
                cariId: d.uri.queryParameters['cari'],
              )),
            ),
          GoRoute(path: '/malzeme-cikis', builder: (_, _) => const DarSayfa(child: MalzemeCikisEkrani())),
          GoRoute(
            path: '/fire',
            builder: (_, d) => DarSayfa(
              child: FireEkrani(urunId: d.uri.queryParameters['urun'], lotId: d.uri.queryParameters['parti']),
            ),
          ),
          GoRoute(path: '/irsaliye', builder: (_, _) => const DarSayfa(child: IrsaliyeEkrani())),
          GoRoute(path: '/sayim', builder: (_, _) => const DarSayfa(child: SayimEkrani())),
          GoRoute(
            path: '/islemler',
            builder: (_, _) => const IslemGecmisiEkrani(),
          ),
          GoRoute(path: '/kasa', builder: (_, _) => const KasaDefteriEkrani()),
          GoRoute(
            path: '/islem/:id',
            builder: (_, d) =>
                DarSayfa(child: IslemDetayEkrani(islemId: d.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/skt-riskleri',
            builder: (_, _) => const DarSayfa(child: SktRiskleriEkrani()),
          ),
          GoRoute(path: '/calisanlar', builder: (_, _) => const DarSayfa(child: CalisanlarEkrani())),
          GoRoute(path: '/kurulum', builder: (_, _) => const DarSayfa(child: KurulumEkrani())),
          GoRoute(
            path: '/kurulum/aktar/:tur',
            builder: (_, d) => DarSayfa(
              child: AktarimEkrani(tur: AktarimTuru.values.asNameMap()[d.pathParameters['tur']] ?? AktarimTuru.urun),
            ),
          ),
          GoRoute(path: '/kurulum/hizli-urun', builder: (_, _) => const DarSayfa(child: HizliUrunEkrani())),
          GoRoute(path: '/kurulum/stok', builder: (_, _) => const DarSayfa(child: AcilisStokEkrani())),
          GoRoute(path: '/kurulum/bakiye', builder: (_, _) => const DarSayfa(child: AcilisBakiyeEkrani())),
          GoRoute(
            path: '/rapor/:tur',
            builder: (_, d) => DarSayfa(
              child: RaporDetayEkrani(
                tur: RaporTuru.values.asNameMap()[d.pathParameters['tur']] ?? RaporTuru.borc,
                aralik: d.extra as TarihAraligi?,
              ),
            ),
          ),
          GoRoute(path: '/personel', builder: (_, _) => const DarSayfa(child: PersonelEkrani())),
          GoRoute(path: '/personel/:id', builder: (_, d) => DarSayfa(child: PersonelDetayEkrani(id: d.pathParameters['id']!))),
          GoRoute(path: '/roller', builder: (_, _) => const DarSayfa(child: RollerEkrani())),
          GoRoute(path: '/bildirimler', builder: (_, _) => const DarSayfa(child: BildirimEkrani())),
      ].map((r) => GoRoute(path: r.path, builder: (c, d) => ProfilKapisi(child: r.builder!(c, d)))),
    ],
  );
});
