import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/oturum/oturum.dart';
import '../features/oturum/profil.dart';
import 'async_gorunum.dart';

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
List<_Sekme> _sekmeler(Rol rol) => switch (rol) {
      Rol.patron => const [
          _anaSayfa,
          _Sekme(1, 'Cariler', Icons.people_outline, Icons.people),
          _urunler,
          _raporlar,
        ],
      Rol.satis => const [
          _anaSayfa,
          _Sekme(1, 'Müşteriler', Icons.people_outline, Icons.people),
          _urunler,
        ],
      Rol.depo => const [
          _anaSayfa,
          _Sekme(2, 'Stok', Icons.inventory_2_outlined, Icons.inventory_2),
          _Sekme(1, 'Tedarikçiler', Icons.local_shipping_outlined, Icons.local_shipping),
        ],
    };

/// Alt menüyü taşıyan ana iskelet. Profil yüklenmeden içerik gösterilmez.
class AnaIskelet extends ConsumerWidget {
  const AnaIskelet({super.key, required this.kabuk});

  final StatefulNavigationShell kabuk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profil = ref.watch(profilProvider);

    return switch (profil) {
      AsyncData(value: final p?) => _iskelet(p.rol),
      AsyncData() => _Engel(
          mesaj: 'Hesabınız bir işletmeye bağlı değil veya kapatılmış. İşletme yöneticinize başvurun.',
          onCikis: () => ref.read(oturumServisiProvider).cikisYap(),
        ),
      AsyncError(:final error) => _Engel(
          mesaj: 'Hesap bilgileri yüklenemedi.\n${error.toString().split('\n').first}',
          onTekrar: () => ref.invalidate(profilProvider),
          onCikis: () => ref.read(oturumServisiProvider).cikisYap(),
        ),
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
      AsyncData(value: _?) => child,
      AsyncData() => _Engel(
          mesaj: 'Hesabınız bir işletmeye bağlı değil veya kapatılmış. İşletme yöneticinize başvurun.',
          onCikis: () => ref.read(oturumServisiProvider).cikisYap(),
        ),
      AsyncError() => _Engel(
          mesaj: 'Hesap bilgileri yüklenemedi.',
          onTekrar: () => ref.invalidate(profilProvider),
          onCikis: () => ref.read(oturumServisiProvider).cikisYap(),
        ),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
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
