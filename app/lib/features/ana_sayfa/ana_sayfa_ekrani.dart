import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../core/hata.dart';
import '../bildirim/bildirim_ekrani.dart';
import '../calisan/calisanlar_ekrani.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'ozet.dart';

class AnaSayfaEkrani extends ConsumerWidget {
  const AnaSayfaEkrani({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // AnaIskelet profil yüklenmeden bu ekranı göstermez
    final profil = ref.watch(profilProvider).value!;
    final ozet = ref.watch(anaSayfaOzetiProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(profil.firmaAd),
        actions: [
          const BildirimZili(),
          IconButton(
            tooltip: 'İşlem geçmişi',
            icon: const Icon(Icons.history),
            onPressed: () => context.push('/islemler'),
          ),
          _ProfilMenusu(profil: profil),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(anaSayfaOzetiProvider.future),
        child: AsyncGorunum(
          deger: ozet,
          tekrarDene: () => ref.invalidate(anaSayfaOzetiProvider),
          veri: (o) => ListView(
            padding: const EdgeInsets.all(16),
            children: switch (profil.rol) {
              Rol.patron => [
                  _OzetKarti(ozet: o),
                  ..._uyarilar(context, o, profil.rol),
                  const _HizliIslemler(islemler: [
                    _satis, _malGeldi, _tahsilat,
                    ('Ödeme', Icons.north_east, '/odeme'),
                    _gider, _fire,
                  ]),
                  const _AkilliOneriler(),
                ],
              Rol.satis => [
                  _GunlukKart(ozet: o),
                  ..._uyarilar(context, o, profil.rol),
                  const _HizliIslemler(islemler: [_satis, _tahsilat, _gider]),
                ],
              Rol.depo => [
                  ..._uyarilar(context, o, profil.rol),
                  const _HizliIslemler(sutun: 2, islemler: [
                    _malGeldi,
                    ('İrsaliye Okut', Icons.document_scanner_outlined, '/irsaliye'),
                    _fire,
                    ('Sayım', Icons.fact_check_outlined, '/sayim'),
                  ]),
                  const _AkilliOneriler(),
                ],
            },
          ),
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
        if (rol != Rol.depo && o.vadesiGecenCari > 0)
          _Uyari(
            metin: '${o.vadesiGecenCari} carinin vadesi geçti',
            ikon: Icons.schedule,
            renk: Renk.sari,
            zemin: Renk.sariAcik,
            onTap: () => context.go('/cariler'),
          ),
        if (rol != Rol.satis && o.kritikUrun > 0)
          _Uyari(
            metin: '${o.kritikUrun} ürün kritik seviyede',
            ikon: Icons.inventory_2_outlined,
            renk: Renk.sari,
            zemin: Renk.sariAcik,
            onTap: () => context.go('/urunler'),
          ),
      ];
}

typedef _Islem = (String etiket, IconData ikon, String yol);
const _Islem _satis = ('Satış', Icons.point_of_sale, '/satis');
const _Islem _malGeldi = ('Mal Geldi', Icons.local_shipping_outlined, '/alis');
const _Islem _tahsilat = ('Tahsilat', Icons.south_west, '/tahsilat');
const _Islem _gider = ('Gider', Icons.receipt_long_outlined, '/gider');
const _Islem _fire = ('Fire', Icons.delete_sweep_outlined, '/fire');

class _ProfilMenusu extends ConsumerWidget {
  const _ProfilMenusu({required this.profil});
  final Profil profil;

  Future<void> _sifreDegistir(BuildContext context, WidgetRef ref) async {
    final sifre = await sifreSor(context, baslik: 'Şifremi değiştir');
    if (sifre == null) return;
    try {
      await ref.read(oturumServisiProvider).sifreDegistir(sifre);
      if (context.mounted) bildir(context, 'Şifreniz değiştirildi');
    } catch (e) {
      if (context.mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<void>(
      tooltip: 'Hesap',
      icon: CircleAvatar(
        radius: 16,
        backgroundColor: Renk.anaAcik,
        child: Text(profil.adSoyad.characters.first.toUpperCase(),
            style: const TextStyle(color: Renk.ana, fontWeight: FontWeight.w700)),
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(profil.adSoyad, style: const TextStyle(color: Colors.black87)),
            subtitle: Text(profil.rol.etiket),
          ),
        ),
        const PopupMenuDivider(),
        if (profil.rol == Rol.patron)
          PopupMenuItem(
            onTap: () => context.push('/calisanlar'),
            child: const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.group_outlined),
              title: Text('Çalışanlar'),
            ),
          ),
        PopupMenuItem(
          onTap: () => _sifreDegistir(context, ref),
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.lock_outline),
            title: Text('Şifremi değiştir'),
          ),
        ),
        PopupMenuItem(
          onTap: () => ref.read(oturumServisiProvider).cikisYap(),
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout),
            title: Text('Çıkış yap'),
          ),
        ),
      ],
    );
  }
}

class _OzetKarti extends StatelessWidget {
  const _OzetKarti({required this.ozet});

  final AnaSayfaOzeti ozet;

  @override
  Widget build(BuildContext context) {
    return _YesilKart(children: [
      Row(
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Alacak', style: _YesilKart.etiket),
              FittedBox(fit: BoxFit.scaleDown, child: Text(paraKisa(ozet.alacak), style: _YesilKart.buyuk)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Text('Borç', style: _YesilKart.etiket),
              FittedBox(fit: BoxFit.scaleDown, child: Text(paraKisa(ozet.borc), style: _YesilKart.buyuk)),
            ]),
          ),
        ],
      ),
      const Divider(color: Colors.white24, height: 24),
      _YesilKart.satir('Kasa', paraKisa(ozet.kasa)),
      const SizedBox(height: 4),
      _YesilKart.satir('Bugün satış / tahsilat', '${paraKisa(ozet.bugunSatis)} / ${paraKisa(ozet.bugunTahsilat)}'),
    ]);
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
      const SizedBox(height: 8),
      _YesilKart.satir('Satış', paraKisa(ozet.bugunSatis)),
      const SizedBox(height: 4),
      _YesilKart.satir('Tahsilat', paraKisa(ozet.bugunTahsilat)),
    ]);
  }
}

class _YesilKart extends StatelessWidget {
  const _YesilKart({required this.children});
  final List<Widget> children;

  static const etiket = TextStyle(color: Colors.white70, fontSize: 12);
  static const buyuk = TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700);
  static const _kalin = TextStyle(color: Colors.white, fontWeight: FontWeight.w600);

  /// Tutar sığmazsa kesilmez, küçülür
  static Widget satir(String sol, String sag) => Row(children: [
        Expanded(child: Text(sol, style: etiket)),
        const SizedBox(width: 8),
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(sag, style: _kalin))),
      ]);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Renk.ana, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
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
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Icon(ikon, color: renk, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(metin, style: TextStyle(color: renk, fontWeight: FontWeight.w500))),
              Icon(Icons.chevron_right, color: renk),
            ]),
          ),
        ),
      ),
    );
  }
}

class _HizliIslemler extends StatelessWidget {
  const _HizliIslemler({required this.islemler, this.sutun = 3});

  final List<_Islem> islemler;
  final int sutun;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        const Text(
          'HIZLI İŞLEMLER',
          style: TextStyle(color: Renk.soluk, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: .8),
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
                  borderRadius: BorderRadius.circular(12),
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
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(color: Renk.anaAcik, borderRadius: BorderRadius.circular(10)),
                              child: Icon(ikon, color: Renk.ana),
                            ),
                            const SizedBox(height: 8),
                            Text(etiket, style: const TextStyle(fontWeight: FontWeight.w600)),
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
            child: const Icon(Icons.auto_awesome, color: Renk.ana),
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
