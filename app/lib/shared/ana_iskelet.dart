import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/hata.dart';
import '../features/cari/cari.dart';
import '../features/cari/cari_listesi_ekrani.dart' show cariTipleri;
import '../features/oturum/oturum.dart';
import '../features/oturum/profil.dart';
import '../features/rehber/rehber.dart';
import 'async_gorunum.dart';
import 'masaustu.dart';
import 'yan_menu.dart';

class _Sekme {
  const _Sekme(this.dal, this.etiket, this.ikon, this.seciliIkon);
  final int dal; // router'daki StatefulShellBranch sırası
  final String etiket;
  final IconData ikon;
  final IconData seciliIkon;
}

const _anaSayfa = _Sekme(0, 'Ana Sayfa', Icons.dashboard_outlined, Icons.dashboard);
const _urunler = _Sekme(2, 'Ürünler', Icons.inventory_2_outlined, Icons.inventory_2);
const _raporlar = _Sekme(3, 'Raporlar', Icons.bar_chart_outlined, Icons.bar_chart);

/// Rolün göreceği alt menü sekmeleri
List<_Sekme> _sekmeler(Rol rol) {
  final tipler = cariTipleri(rol);
  final yalnizDepo = rol.yapar(Yetki.depo) && !rol.yapar(Yetki.satis);
  return [
    _anaSayfa,
    if (yalnizDepo) const _Sekme(2, 'Stok', Icons.inventory_2_outlined, Icons.inventory_2),
    if (tipler.length > 1)
      const _Sekme(1, 'Cariler', Icons.people_outline, Icons.people)
    else if (tipler.contains(CariTip.musteri))
      const _Sekme(1, 'Müşteriler', Icons.people_outline, Icons.people)
    else if (tipler.contains(CariTip.tedarikci))
      const _Sekme(1, 'Tedarikçiler', Icons.local_shipping_outlined, Icons.local_shipping),
    if (!yalnizDepo) _urunler,
    if (rol.yapar(Yetki.rapor)) _raporlar,
  ];
}

const _hedef = {1: Hedef.cariler, 2: Hedef.urunler, 3: Hedef.raporlar};

/// Alt menüyü taşıyan ana iskelet. Profil yüklenmeden içerik gösterilmez.
class AnaIskelet extends ConsumerWidget {
  const AnaIskelet({super.key, required this.kabuk});

  final StatefulNavigationShell kabuk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profil = ref.watch(profilProvider);

    return switch (profil) {
      AsyncData(value: final p?) => masaustu(context) ? MasaustuKabuk(child: kabuk) : _iskelet(p.rol),
      AsyncData() => _Engel(
          mesaj: 'Hesabınız bir işletmeye bağlı değil veya kapatılmış. İşletme yöneticinize başvurun.',
          onCikis: () => ref.read(oturumServisiProvider).cikisYap(),
        ),
      AsyncError(:final error, :final isLoading) => _profilHatasi(ref, error, isLoading),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }

  Widget _iskelet(Rol rol) {
    final sekmeler = _sekmeler(rol);
    final secili = sekmeler.indexWhere((s) => s.dal == kabuk.currentIndex);
    return Scaffold(
      body: kabuk,
      bottomNavigationBar: NavigationBar(
        selectedIndex: secili < 0 ? 0 : secili,
        onDestinationSelected: (i) {
          final dal = sekmeler[i].dal;
          kabuk.goBranch(dal, initialLocation: dal == kabuk.currentIndex);
        },
        destinations: [
          for (final s in sekmeler)
            if (_hedef[s.dal] case final h?)
              RehberHedefi(h, child: NavigationDestination(icon: Icon(s.ikon), selectedIcon: Icon(s.seciliIkon), label: s.etiket))
            else
              NavigationDestination(icon: Icon(s.ikon), selectedIcon: Icon(s.seciliIkon), label: s.etiket),
        ],
      ),
    );
  }
}

/// Alt menü dışındaki tam ekran sayfalar (formlar, işlemler) için: profil yüklenmeden
/// içerik gösterilmez. Sayfa doğrudan adresle açılır veya yenilenirse ekranlar
/// profilin hazır olduğuna güvenebilir.
class ProfilKapisi extends ConsumerWidget {
  const ProfilKapisi({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(profilProvider)) {
      AsyncData(value: _?) => MasaustuKabuk(child: child),
      AsyncData() => _Engel(
          mesaj: 'Hesabınız bir işletmeye bağlı değil veya kapatılmış. İşletme yöneticinize başvurun.',
          onCikis: () => ref.read(oturumServisiProvider).cikisYap(),
        ),
      AsyncError(:final error, :final isLoading) => _profilHatasi(ref, error, isLoading),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }
}

Widget _profilHatasi(WidgetRef ref, Object hata, bool yukleniyor) {
  void tekrar() => ref.invalidate(profilProvider);
  if (baglantiHatasi(hata)) return _BaglantiYok(onTekrar: tekrar, deneniyor: yukleniyor);
  return _Engel(
    mesaj: 'Hesap bilgileri yüklenemedi.\n${hataMesaji(hata)}',
    onTekrar: tekrar,
    onCikis: () => ref.read(oturumServisiProvider).cikisYap(),
  );
}

/// İnternetsiz açılış. Bağlantı gelince kendiliğinden devam eder.
/// Çıkış düğmesi yoktur: internetsiz çıkan kullanıcı yeniden giriş yapamaz.
class _BaglantiYok extends StatefulWidget {
  const _BaglantiYok({required this.onTekrar, required this.deneniyor});

  final VoidCallback onTekrar;
  final bool deneniyor;

  @override
  State<_BaglantiYok> createState() => _BaglantiYokState();
}

class _BaglantiYokState extends State<_BaglantiYok> {
  late final Timer _zamanlayici;

  @override
  void initState() {
    super.initState();
    _zamanlayici = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!widget.deneniyor) widget.onTekrar();
    });
  }

  @override
  void dispose() {
    _zamanlayici.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BosDurum(
        ikon: Icons.wifi_off,
        baslik: 'İnternet bağlantısı yok',
        aciklama: 'Wi-Fi veya mobil verinizi açın. Bağlantı gelince uygulama kendiliğinden açılır.',
        eylem: SizedBox(
          width: 240,
          child: FilledButton(
            onPressed: widget.deneniyor ? null : widget.onTekrar,
            child: Text(widget.deneniyor ? 'Bağlanıyor…' : 'Tekrar dene'),
          ),
        ),
      ),
    );
  }
}

class _Engel extends StatelessWidget {
  const _Engel({required this.mesaj, required this.onCikis, this.onTekrar});

  final String mesaj;
  final VoidCallback onCikis;
  final VoidCallback? onTekrar;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BosDurum(
        ikon: Icons.lock_outline,
        baslik: mesaj,
        // Tema butonları tam genişlik yaptığı için Row/Wrap yerine sabit genişlikli sütun
        eylem: SizedBox(
          width: 240,
          child: Column(children: [
            if (onTekrar != null) ...[
              FilledButton(onPressed: onTekrar, child: const Text('Tekrar dene')),
              const SizedBox(height: 8),
            ],
            OutlinedButton(onPressed: onCikis, child: const Text('Çıkış yap')),
          ]),
        ),
      ),
    );
  }
}
