import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/tercihler.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/masaustu.dart';
import '../bildirim/bildirim_ekrani.dart';
import '../islem/islem_deposu.dart';
import '../islem/islem_gecmisi_ekrani.dart';
import '../kurulum/kurulum_ekrani.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import '../oturum/profil_menusu.dart';
import '../rehber/rehber.dart';
import '../uretim/uretim.dart';
import 'hizli_islemler.dart';
import 'ozet.dart';

class AnaSayfaEkrani extends ConsumerWidget {
  const AnaSayfaEkrani({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // AnaIskelet profil yüklenmeden bu ekranı göstermez
    final profil = ref.watch(profilProvider).value!;
    final ozet = ref.watch(anaSayfaOzetiProvider);
    final genis = masaustu(context);
    final uretim = ref.watch(uretimYaparProvider).value ?? false;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            'Merhaba, ${profil.adSoyad.split(' ').first}',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Renk.soluk),
          ),
          Text(profil.firmaAd, overflow: TextOverflow.ellipsis),
        ]),
        actions: [
          const RehberHedefi(Hedef.zil, child: BildirimZili()),
          // Masaüstünde işlem geçmişi ve hesap menüsü yan menüdedir
          if (genis)
            IconButton(
              tooltip: 'Yenile',
              icon: const Icon(Icons.refresh),
              onPressed: () => ref
                ..invalidate(anaSayfaOzetiProvider)
                ..invalidate(islemListesiProvider),
            )
          else ...[
            RehberHedefi(
              Hedef.gecmis,
              child: IconButton(
                tooltip: 'İşlem geçmişi',
                icon: const Icon(Icons.history),
                onPressed: () => context.push('/islemler'),
              ),
            ),
            RehberHedefi(Hedef.hesap, child: ProfilMenusu(profil: profil)),
          ],
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(anaSayfaOzetiProvider.future),
        child: AsyncGorunum(
          deger: ozet,
          tekrarDene: () => ref.invalidate(anaSayfaOzetiProvider),
          veri: (o) => RehberBaslatici(child: genis ? _MasaustuPano(ozet: o, rol: profil.rol, uyarilar: _uyarilar(context, o, profil.rol)) : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (profil.rol.yonetici) const KurulumKarti(),
              if (profil.rol.yonetici)
                RehberHedefi(Hedef.kart, child: _OzetKarti(ozet: o))
              else if (profil.rol.yapar(Yetki.satis) && profil.rol.paraGorur)
                RehberHedefi(Hedef.kart, child: _GunlukKart(ozet: o)),
              RehberHedefi(Hedef.uyari, child: _UyariSatiri(ozet: o, rol: profil.rol)),
              if (hizliIslemler(profil.rol, uretim: uretim) case final islemler when islemler.isNotEmpty)
                RehberHedefi(Hedef.hizli, child: _HizliIslemler(sutun: profil.rol.yapar(Yetki.satis) ? 3 : 2, islemler: islemler)),
              if (profil.rol.yapar(Yetki.depo)) const _AkilliOneriler(),
            ],
          )),
        ),
      ),
    );
  }

  List<Widget> _uyarilar(BuildContext context, AnaSayfaOzeti o, Rol rol) => [
        if (o.sktRiskliLot > 0)
          _Uyari(
            metin: '${o.sktRiskliLot} partinin SKT riski yüksek',
            ikon: Icons.warning_amber_rounded,
            renk: Renk.kirmizi,
            zemin: Renk.kirmiziAcik,
            onTap: () => context.push('/skt-riskleri'),
          ),
        if (rol.paraGorur && o.vadesiGecenCari > 0)
          _Uyari(
            metin: '${o.vadesiGecenCari} carinin vadesi geçti',
            ikon: Icons.schedule,
            renk: Renk.sari,
            zemin: Renk.sariAcik,
            onTap: () => context.go('/cariler', extra: Object()),
          ),
        if (rol.yapar(Yetki.depo) && o.kritikUrun > 0)
          _Uyari(
            metin: '${o.kritikUrun} ürün kritik seviyede',
            ikon: Icons.inventory_2_outlined,
            renk: Renk.sari,
            zemin: Renk.sariAcik,
            onTap: () => context.go('/urunler', extra: Object()),
          ),
      ];
}

/// Geniş ekran panosu: üstte rakamlar, solda son işlemler, sağda yapılacaklar
class _MasaustuPano extends ConsumerWidget {
  const _MasaustuPano({required this.ozet, required this.rol, required this.uyarilar});

  final AnaSayfaOzeti ozet;
  final Rol rol;
  final List<Widget> uyarilar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = ozet;
    return IcerikAlani(children: [
      if (rol.yonetici) const KurulumKarti(),
      RehberHedefi(Hedef.kart, child: rol.yonetici
        ? EsitSatir(children: [
            OzetKutusu(baslik: 'Kasa', deger: paraKisa(o.kasa), alt: 'nakit ${paraKisa(o.nakit)} · banka ${paraKisa(o.kart + o.havale)}', ikon: Icons.account_balance_wallet_outlined, vurgulu: true),
            OzetKutusu(baslik: 'Alacak', deger: paraKisa(o.alacak), alt: 'müşterilerden', ikon: Icons.south_west),
            OzetKutusu(baslik: 'Borç', deger: paraKisa(o.borc), alt: 'ödenecek', ikon: Icons.north_east),
            OzetKutusu(baslik: 'Bugün satış', deger: paraKisa(o.bugunSatis), ikon: Icons.point_of_sale, alt: 'KDV dahil'),
            OzetKutusu(baslik: 'Bugün tahsilat', deger: paraKisa(o.bugunTahsilat), ikon: Icons.payments_outlined, alt: 'kasaya giren'),
        ])
      : rol.yapar(Yetki.satis) && rol.paraGorur
        ? EsitSatir(children: [
            OzetKutusu(baslik: 'Bugün satış', deger: paraKisa(o.bugunSatis), ikon: Icons.point_of_sale, vurgulu: true, alt: 'KDV dahil'),
            OzetKutusu(baslik: 'Bugün tahsilat', deger: paraKisa(o.bugunTahsilat), ikon: Icons.payments_outlined, alt: 'kasaya giren'),
            OzetKutusu(baslik: 'Vadesi geçen cari', deger: '${o.vadesiGecenCari}', ikon: Icons.schedule, alt: 'takip edilmeli'),
        ])
      : EsitSatir(children: [
            OzetKutusu(baslik: 'Kritik ürün', deger: '${o.kritikUrun}', ikon: Icons.inventory_2_outlined, vurgulu: true, alt: 'stok seviyesinin altında'),
            OzetKutusu(baslik: 'SKT riski', deger: '${o.sktRiskliLot}', ikon: Icons.warning_amber_rounded, alt: 'yüksek riskli parti'),
        ])),
      const SizedBox(height: 20),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          flex: 3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            BolumBasligi(
              'Son işlemler',
              eylem: TextButton(onPressed: () => context.go('/islemler'), child: const Text('Tümünü gör')),
            ),
            AsyncGorunum(
              deger: ref.watch(islemListesiProvider),
              tekrarDene: () => ref.invalidate(islemListesiProvider),
              veri: (liste) => liste.isEmpty
                  ? Card(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text('Henüz işlem yok', textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                      ),
                    )
                  : IslemTablosu(islemler: liste.take(8).toList()),
            ),
          ]),
        ),
        const SizedBox(width: 20),
        Expanded(
          flex: 2,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const BolumBasligi('Hızlı işlemler'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (etiket, ikon, yol) in hizliIslemler(rol, uretim: ref.watch(uretimYaparProvider).value ?? false))
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  icon: Icon(ikon, size: 18, color: _islemRengi(yol).$1),
                  label: Text(etiket, style: TextStyle(color: Renk.yazi, fontSize: 13)),
                  onPressed: () => context.push(yol),
                ),
            ]),
            const SizedBox(height: 20),
            const BolumBasligi('Dikkat gerektirenler'),
            if (uyarilar.isEmpty)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('Şu an dikkat gerektiren bir şey yok', style: TextStyle(color: Renk.soluk)),
                ),
              )
            else
              ...uyarilar,
          ]),
        ),
      ]),
    ]);
  }
}

class _OzetKarti extends StatelessWidget {
  const _OzetKarti({required this.ozet});

  final AnaSayfaOzeti ozet;

  @override
  Widget build(BuildContext context) {
    final o = ozet;
    return _YesilKart(children: [
      InkWell(
        onTap: () => context.push('/kasa'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Expanded(child: Text('Kasadaki toplam', style: _YesilKart.etiket)),
            Text('Kasa defteri', style: _YesilKart.etiket),
            Icon(Icons.chevron_right, size: 18, color: Colors.white70),
          ]),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: Text(paraKisa(o.kasa), style: _YesilKart.buyuk)),
          const SizedBox(height: 6),
          _KasaDagilimi(ozet: o),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: _MiniPanel(
            baslik: 'Alacak',
            deger: paraKisa(o.alacak),
            ikon: Icons.south_west,
            alt: o.gecikenAlacak > 0 ? 'geciken ${paraKisa(o.gecikenAlacak)}' : null,
            onTap: () => context.go('/cariler'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MiniPanel(
            baslik: 'Borç',
            deger: paraKisa(o.borc),
            ikon: Icons.north_east,
            alt: o.gecikenAlacak > 0 ? 'ödenecek' : null,
            onTap: () => context.go('/cariler'),
          ),
        ),
      ]),
      const Divider(color: Colors.white24, height: 22),
      Row(children: [
        for (final (ad, deger) in [
          ('Bugün satış', paraKisa(o.bugunSatis)),
          ('Giren', '${o.bugunTahsilat > 0 ? '+' : ''}${paraKisa(o.bugunTahsilat)}'),
          ('Çıkan', '${o.bugunCikan > 0 ? '−' : ''}${paraKisa(o.bugunCikan)}'),
        ])
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ad, style: _YesilKart.etiket, overflow: TextOverflow.ellipsis),
              FittedBox(fit: BoxFit.scaleDown, child: Text(deger, style: _YesilKart._kalin)),
            ]),
          ),
      ]),
    ]);
  }
}

/// Nakit, kart ve bankadaki paranın tutarı ve oranı
class _KasaDagilimi extends StatelessWidget {
  const _KasaDagilimi({required this.ozet});
  final AnaSayfaOzeti ozet;

  @override
  Widget build(BuildContext context) {
    final parcalar = [
      ('Nakit', ozet.nakit, Colors.white),
      ('Kart', ozet.kart, const Color(0xFF9BE3C8)),
      ('Havale', ozet.havale, const Color(0xFFF3D27A)),
    ];
    // Eksi bakiye çubukta gösterilemez; tutar olarak yazılır
    final arti = parcalar.where((p) => p.$2 > 0).toList();
    return Column(children: [
      if (arti.isNotEmpty)
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Row(children: [
            for (final (_, tutar, renk) in arti)
              Expanded(flex: (tutar * 100).round().clamp(1, 1 << 30), child: Container(height: 8, color: renk)),
          ]),
        ),
      const SizedBox(height: 8),
      Row(children: [
        for (final (ad, tutar, renk) in parcalar)
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: renk, shape: BoxShape.circle)),
                const SizedBox(width: 5),
                Flexible(child: Text(ad, style: _YesilKart.etiket, overflow: TextOverflow.ellipsis)),
              ]),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${tutar < -.5 ? '−' : ''}${paraKisa(tutar.abs())}', style: _YesilKart._kalin),
              ),
            ]),
          ),
      ]),
    ]);
  }
}

class _MiniPanel extends StatelessWidget {
  const _MiniPanel({required this.baslik, required this.deger, required this.ikon, this.alt, this.onTap});

  final String? alt;
  final VoidCallback? onTap;

  final String baslik;
  final String deger;
  final IconData ikon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(ikon, size: 14, color: Colors.white70),
          const SizedBox(width: 4),
          Flexible(child: Text(baslik, style: _YesilKart.etiket, overflow: TextOverflow.ellipsis)),
        ]),
        const SizedBox(height: 4),
        FittedBox(fit: BoxFit.scaleDown, child: Text(deger, style: _YesilKart.orta)),
        if (alt != null)
          FittedBox(fit: BoxFit.scaleDown, child: Text(alt!, style: const TextStyle(color: Colors.white70, fontSize: 12))),
      ]),
      ),
    );
  }
}

/// Satış elemanı için: sadece günün rakamları
class _GunlukKart extends StatelessWidget {
  const _GunlukKart({required this.ozet});

  final AnaSayfaOzeti ozet;

  @override
  Widget build(BuildContext context) {
    return _YesilKart(children: [
      const Text('Bugün', style: _YesilKart.etiket),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _MiniPanel(baslik: 'Satış', deger: paraKisa(ozet.bugunSatis), ikon: Icons.point_of_sale)),
        const SizedBox(width: 10),
        Expanded(child: _MiniPanel(baslik: 'Tahsilat', deger: paraKisa(ozet.bugunTahsilat), ikon: Icons.south_west)),
      ]),
    ]);
  }
}

class _YesilKart extends StatelessWidget {
  const _YesilKart({required this.children});
  final List<Widget> children;

  static const etiket = TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600);
  static const buyuk = TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800, letterSpacing: -.5);
  static const orta = TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800);
  static const _kalin = TextStyle(color: Colors.white, fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Renk.anaKoyu, Renk.anaZemin],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}

/// Telefonda tek satırlık uyarı özeti; gün boyu gizlenebilir
class _UyariSatiri extends ConsumerWidget {
  const _UyariSatiri({required this.ozet, required this.rol});

  final AnaSayfaOzeti ozet;
  final Rol rol;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sayilar = [
      ozet.sktRiskliLot,
      rol.paraGorur ? ozet.vadesiGecenCari : 0,
      rol.yapar(Yetki.depo) ? ozet.kritikUrun : 0,
    ];
    ref.watch(gizliUyariProvider);
    final gizleyici = ref.read(gizliUyariProvider.notifier);
    if (sayilar.every((s) => s == 0) || gizleyici.gizli(sayilar, DateTime.now())) return const SizedBox.shrink();
    final parcalar = [
      ('SKT', Icons.warning_amber_rounded, Renk.kirmizi, () => context.push('/skt-riskleri')),
      ('Vade', Icons.schedule, Renk.sari, () => context.go('/cariler', extra: Object())),
      ('Kritik', Icons.inventory_2_outlined, Renk.sari, () => context.go('/urunler', extra: Object())),
    ];
    return Row(children: [
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (i, (ad, ikon, renk, git)) in parcalar.indexed)
              if (sayilar[i] > 0)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: git,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(ikon, size: 16, color: renk),
                      const SizedBox(width: 4),
                      Text('$ad ${sayilar[i]}', style: TextStyle(color: renk, fontSize: 13, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
          ]),
        ),
      ),
      IconButton(
        tooltip: 'Bugün gösterme',
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.close, size: 18, color: Renk.soluk),
        onPressed: () => gizleyici.gizle(sayilar, DateTime.now()),
      ),
    ]);
  }
}

class _Uyari extends StatelessWidget {
  const _Uyari({
    required this.metin,
    required this.ikon,
    required this.renk,
    required this.zemin,
    required this.onTap,
  });

  final String metin;
  final IconData ikon;
  final Color renk;
  final Color zemin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: zemin,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              Icon(ikon, color: renk, size: 18),
              const SizedBox(width: 10),
              Expanded(child: Text(metin, style: TextStyle(color: renk, fontSize: 13, fontWeight: FontWeight.w600))),
              Icon(Icons.chevron_right, color: renk),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Her işlem türünün rengi: gelen para yeşil, giden para turuncu, mal mavi, gider mor, fire kırmızı
(Color, Color) _islemRengi(String yol) => switch (yol) {
      '/satis' || '/tahsilat' => (Renk.ana, Renk.anaAcik),
      '/alis' || '/irsaliye' || '/sayim' => (Renk.mavi, Renk.maviAcik),
      '/odeme' => (Renk.sari, Renk.sariAcik),
      '/gider' => (Renk.mor, Renk.morAcik),
      _ => (Renk.kirmizi, Renk.kirmiziAcik),
    };

class _HizliIslemler extends StatelessWidget {
  const _HizliIslemler({required this.islemler, this.sutun = 3});

  final List<HizliIslem> islemler;
  final int sutun;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          'Hızlı işlemler',
          style: TextStyle(color: Renk.yazi, fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: sutun,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: sutun == 2 ? 1.3 : 1,
          children: [
            for (final (etiket, ikon, yol) in islemler)
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => context.push(yol),
                  // Dar ekranda veya büyük yazı ayarında içerik kutuya sığacak şekilde küçülür
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(color: _islemRengi(yol).$2, borderRadius: BorderRadius.circular(14)),
                              child: Icon(ikon, color: _islemRengi(yol).$1),
                            ),
                            const SizedBox(height: 8),
                            Text(etiket, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// SKT riskleri ve sipariş önerileri (tahmine dayalı analiz) ekranına giriş
class _AkilliOneriler extends StatelessWidget {
  const _AkilliOneriler();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Renk.anaAcik, borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.auto_awesome, color: Renk.ana),
          ),
          title: const Text('Akıllı Öneriler', style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: const Text('SKT riski ve sipariş önerisi'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/skt-riskleri'),
        ),
      ),
    );
  }
}
