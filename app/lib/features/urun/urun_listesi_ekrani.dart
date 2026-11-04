import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'urun.dart';
import 'urun_deposu.dart';

enum _Filtre { tumu, kritik, sik, arsiv }

class UrunListesiEkrani extends ConsumerStatefulWidget {
  const UrunListesiEkrani({super.key});

  @override
  ConsumerState<UrunListesiEkrani> createState() => _UrunListesiEkraniState();
}

class _UrunListesiEkraniState extends ConsumerState<UrunListesiEkrani> {
  String _arama = '';
  _Filtre _filtre = _Filtre.tumu;

  @override
  Widget build(BuildContext context) {
    final urunler = ref.watch(urunListesiProvider);
    final yonetici = ref.watch(profilProvider).value?.rol == Rol.patron;
    final arsiv = yonetici
        ? (ref.watch(arsivUrunleriProvider).value ?? const <Urun>[])
        : const <Urun>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Ürünler')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/urun/yeni'),
        icon: const Icon(Icons.add),
        label: const Text('Ürün Ekle'),
      ),
      body: AsyncGorunum(
        deger: urunler,
        tekrarDene: () => ref.invalidate(urunListesiProvider),
        veri: (liste) {
          if (liste.isEmpty && arsiv.isEmpty) {
            return const BosDurum(
              ikon: Icons.inventory_2_outlined,
              baslik: 'Henüz ürün eklenmemiş',
              aciklama: 'İlk ürününüzü ekleyerek başlayın.',
            );
          }
          final aranan = metinSade(_arama);
          final kaynak = _filtre == _Filtre.arsiv ? arsiv : liste;
          final gorunen = kaynak.where((u) {
            if (_filtre == _Filtre.kritik && !u.kritikte) return false;
            if (_filtre == _Filtre.sik && !u.sikKullanilan) return false;
            return aranan.isEmpty || metinSade(u.ad).contains(aranan);
          }).toList();
          final kritikSayisi = liste.where((u) => u.kritikte).length;

          return RefreshIndicator(
            onRefresh: () => ref.refresh(urunListesiProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Ürün ara',
                  ),
                  onChanged: (v) => setState(() => _arama = v),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text('Tümü ${liste.length}'),
                      selected: _filtre == _Filtre.tumu,
                      onSelected: (_) => setState(() => _filtre = _Filtre.tumu),
                    ),
                    ChoiceChip(
                      label: Text('Kritik $kritikSayisi'),
                      selected: _filtre == _Filtre.kritik,
                      onSelected: (_) =>
                          setState(() => _filtre = _Filtre.kritik),
                    ),
                    ChoiceChip(
                      label: const Text('Sık kullanılan'),
                      selected: _filtre == _Filtre.sik,
                      onSelected: (_) => setState(() => _filtre = _Filtre.sik),
                    ),
                    if (arsiv.isNotEmpty)
                      ChoiceChip(
                        label: Text('Arşiv ${arsiv.length}'),
                        selected: _filtre == _Filtre.arsiv,
                        onSelected: (_) =>
                            setState(() => _filtre = _Filtre.arsiv),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                if (gorunen.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Aramaya uyan ürün yok',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Renk.soluk),
                    ),
                  ),
                for (final u in gorunen) _UrunSatiri(urun: u),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _UrunSatiri extends StatelessWidget {
  const _UrunSatiri({required this.urun});
  final Urun urun;

  @override
  Widget build(BuildContext context) {
    final kritik = urun.kritikte;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: () => context.push('/urun/${urun.id}'),
        title: Text(
          urun.ad,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          kritik
              ? 'kritik seviyede'
              : (urun.sktTakibi ? 'SKT takipli' : 'SKT takibi yok'),
          style: TextStyle(color: kritik ? Renk.kirmizi : Renk.soluk),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${miktar(urun.stok)} ${urun.birim.kisa}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: kritik ? Renk.kirmizi : null,
              ),
            ),
            if (urun.satisFiyati != null)
              Text(
                para(urun.satisFiyati!),
                style: const TextStyle(color: Renk.soluk, fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }
}
