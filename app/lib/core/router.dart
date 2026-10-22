import 'package:go_router/go_router.dart';

import '../features/ana_sayfa/ana_sayfa_ekrani.dart';
import '../features/giris/giris_ekrani.dart';
import '../shared/ana_iskelet.dart';
import '../shared/yapim_asamasinda.dart';

// Oturum kontrolü (girişsiz kullanıcıyı /giris'e yönlendirme) 5. haftada eklenecek.
final router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/giris', builder: (_, _) => const GirisEkrani()),

    // Alt menülü ana bölümler; her sekme kendi gezinme geçmişini korur
    StatefulShellRoute.indexedStack(
      builder: (_, _, kabuk) => AnaIskelet(kabuk: kabuk),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/', builder: (_, _) => const AnaSayfaEkrani()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/cariler',
            builder: (_, _) => const YapimAsamasinda(baslik: 'Cariler', hafta: 5, geriVar: false),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/urunler',
            builder: (_, _) => const YapimAsamasinda(baslik: 'Ürünler', hafta: 5, geriVar: false),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/raporlar',
            builder: (_, _) => const YapimAsamasinda(baslik: 'Raporlar', hafta: 10, geriVar: false),
          ),
        ]),
      ],
    ),

    // Hızlı işlemler (tam ekran, alt menüsüz)
    for (final (yol, baslik, hafta) in const [
      ('/satis', 'Satış', 6),
      ('/alis', 'Mal Geldi', 6),
      ('/tahsilat', 'Tahsilat', 7),
      ('/odeme', 'Ödeme', 7),
      ('/gider', 'Gider', 7),
      ('/fire', 'Fire', 8),
      ('/skt-riskleri', 'SKT Riskleri', 9),
    ])
      GoRoute(path: yol, builder: (_, _) => YapimAsamasinda(baslik: baslik, hafta: hafta)),
  ],
);
