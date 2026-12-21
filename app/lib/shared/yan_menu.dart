import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../features/ana_sayfa/hizli_islemler.dart';
import '../features/oturum/oturum.dart';
import '../features/oturum/profil.dart';
import '../features/cari/cari.dart';
import '../features/cari/cari_listesi_ekrani.dart' show cariTipleri;
import '../features/oturum/profil_menusu.dart';
import '../features/rehber/rehber.dart';
import '../features/uretim/uretim.dart';
import 'masaustu.dart';

class _Oge {
  const _Oge(this.etiket, this.ikon, this.yol, {String? kok}) : kok = kok ?? yol;

  final String etiket;
  final IconData ikon;
  final String yol;

  /// Bu ögenin alt sayfaları da seçili sayılır (/cari/123 -> Cariler)
  final String kok;
}

const _anaSayfa = _Oge('Ana Sayfa', Icons.dashboard_outlined, '/');
const _urunler = _Oge('Ürünler', Icons.inventory_2_outlined, '/urunler', kok: '/urun');
const _islemler = _Oge('İşlem Geçmişi', Icons.history, '/islemler', kok: '/islem');
const _kasa = _Oge('Kasa Defteri', Icons.account_balance_wallet_outlined, '/kasa');
const _oneriler = _Oge('Akıllı Öneriler', Icons.auto_awesome_outlined, '/skt-riskleri');

List<_Oge> _ogeler(Rol rol) {
  final tipler = cariTipleri(rol);
  final yalnizDepo = rol.yapar(Yetki.depo) && !rol.yapar(Yetki.satis);
  return [
    _anaSayfa,
    if (yalnizDepo) const _Oge('Stok', Icons.inventory_2_outlined, '/urunler', kok: '/urun'),
    if (tipler.length > 1)
      const _Oge('Cariler', Icons.people_outline, '/cariler', kok: '/cari')
    else if (tipler.contains(CariTip.musteri))
      const _Oge('Müşteriler', Icons.people_outline, '/cariler', kok: '/cari')
    else if (tipler.contains(CariTip.tedarikci))
      const _Oge('Tedarikçiler', Icons.local_shipping_outlined, '/cariler', kok: '/cari'),
    if (!yalnizDepo) _urunler,
    if (rol.yapar(Yetki.satis) || rol.yapar(Yetki.depo)) _islemler,
    if (rol.paraGorur) _kasa,
    if (rol.yapar(Yetki.rapor)) const _Oge('Raporlar', Icons.bar_chart_outlined, '/raporlar'),
    if (rol.yapar(Yetki.depo)) _oneriler,
    if (rol.yapar(Yetki.personel)) const _Oge('Personel ve Maaş', Icons.badge_outlined, '/personel'),
    if (rol.yonetici) const _Oge('Çalışanlar', Icons.group_outlined, '/calisanlar'),
  ];
}

/// Bu sayfalarda kaydedilmemiş bilgi olabilir; menüden çıkmadan önce sorulur.
final _kaydedilmemisOlabilir = RegExp(r'^/(satis|alis|tahsilat|odeme|gider|fire|malzeme-cikis|irsaliye|kurulum/.+|urun/.+|cari/yeni|cari/.+/duzenle)$');

/// push ile açılan sayfalar listenin adresini değiştirmez; en üstteki sayfaya inilir.
String _sonKonum(RouteMatchList liste) {
  var son = liste;
  for (var ust = son.lastOrNull; ust is ImperativeRouteMatch; ust = son.lastOrNull) {
    son = ust.matches;
  }
  return son.uri.path;
}

/// Masaüstünde sayfayı yan menüyle birlikte gösterir; telefonda sayfaya dokunmaz.
class MasaustuKabuk extends StatelessWidget {
  const MasaustuKabuk({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!masaustu(context)) return child;
    return Theme(
      data: masaustuTemasi(Theme.of(context)),
      child: Material(
        color: Renk.zemin,
        child: Row(children: [
          const _YanMenu(),
          Expanded(child: child),
        ]),
      ),
    );
  }
}

class _YanMenu extends ConsumerWidget {
  const _YanMenu();

  Future<void> _git(BuildContext context, String konum, String yol) async {
    if (_kaydedilmemisOlabilir.hasMatch(konum)) {
      final onay = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Sayfadan çıkılsın mı?'),
          content: const Text('Girilen bilgiler kaydedilmeyecek.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Devam et')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Çık')),
          ],
        ),
      );
      if (onay != true) return;
    }
    if (context.mounted) context.go(yol);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profil = ref.watch(profilProvider).value!;
    final tam = MediaQuery.sizeOf(context).width >= yanMenuTamGenislik;
    final yonlendirici = GoRouter.of(context).routerDelegate;

    return ListenableBuilder(
      listenable: yonlendirici,
      builder: (context, _) {
        final konum = _sonKonum(yonlendirici.currentConfiguration);
        return Container(
          width: tam ? 256 : 76,
          color: Renk.anaKoyu,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Marka(tam: tam),
            const SizedBox(height: 20),
            if (hizliIslemler(profil.rol).isNotEmpty) RehberHedefi(Hedef.yeniIslem, child: _YeniIslem(rol: profil.rol, tam: tam)),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(children: [
                for (final o in _ogeler(profil.rol))
                  _hedefli(
                    o.yol,
                    _MenuOgesi(
                      oge: o,
                      tam: tam,
                      secili: o.yol == '/' ? konum == '/' : konum.startsWith(o.kok),
                      onTap: () => _git(context, konum, o.yol),
                    ),
                  ),
              ]),
            ),
            const Divider(color: Colors.white24, height: 24),
            RehberHedefi(Hedef.hesap, child: ProfilMenusu(
              profil: profil,
              dugme: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(mainAxisAlignment: tam ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
                  ProfilSimgesi(profil: profil),
                  if (tam) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          profil.adSoyad,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        Text(
                          profil.firmaAd,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ]),
                    ),
                    const Icon(Icons.unfold_more, color: Colors.white70, size: 18),
                  ],
                ]),
              ),
            )),
          ]),
        );
      },
    );
  }
}

Widget _hedefli(String yol, Widget oge) => switch (yol) {
      '/cariler' => RehberHedefi(Hedef.cariler, child: oge),
      '/urunler' => RehberHedefi(Hedef.urunler, child: oge),
      '/raporlar' => RehberHedefi(Hedef.raporlar, child: oge),
      _ => oge,
    };

class _Marka extends StatelessWidget {
  const _Marka({required this.tam});
  final bool tam;

  @override
  Widget build(BuildContext context) {
    final logo = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.asset('assets/gorseller/logo.png', width: 40, height: 40),
    );
    if (!tam) return Center(child: logo);
    return Row(children: [
      logo,
      const SizedBox(width: 10),
      const Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(Config.uygulamaAdi, style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
          Text(
            'Stok ve Veresiye Defteri',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ]),
      ),
    ]);
  }
}

/// İşlem başlatma: nerede olunursa olunsun tek tıkla satış, tahsilat...
class _YeniIslem extends ConsumerWidget {
  const _YeniIslem({required this.rol, required this.tam});

  final Rol rol;
  final bool tam;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'Yeni işlem',
      offset: const Offset(0, 52),
      // Üstteki sayfa kaybolmaz; yeni işlem onun üzerine açılır
      onSelected: (yol) => context.push(yol),
      itemBuilder: (_) => [
        for (final (etiket, ikon, yol) in hizliIslemler(rol, uretim: ref.watch(uretimYaparProvider).value ?? false))
          PopupMenuItem(
            value: yol,
            child: Row(children: [Icon(ikon, size: 20, color: Renk.ana), const SizedBox(width: 12), Text(etiket)]),
          ),
      ],
      child: Container(
        height: 46,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.add, color: Renk.anaKoyu),
          if (tam) ...[
            const SizedBox(width: 6),
            const Text('Yeni İşlem', style: TextStyle(color: Renk.anaKoyu, fontWeight: FontWeight.w800)),
          ],
        ]),
      ),
    );
  }
}

class _MenuOgesi extends StatelessWidget {
  const _MenuOgesi({required this.oge, required this.tam, required this.secili, required this.onTap});

  final _Oge oge;
  final bool tam;
  final bool secili;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final renk = secili ? Colors.white : Colors.white70;
    final oge = Material(
      color: secili ? Colors.white.withValues(alpha: .14) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        hoverColor: Colors.white.withValues(alpha: .08),
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Row(mainAxisAlignment: tam ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
            if (tam) const SizedBox(width: 12),
            Icon(this.oge.ikon, color: renk, size: 21),
            if (tam) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  this.oge.etiket,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: renk, fontWeight: secili ? FontWeight.w700 : FontWeight.w600, fontSize: 14),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: tam ? oge : Tooltip(message: this.oge.etiket, child: oge),
    );
  }
}
