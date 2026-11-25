import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/masaustu.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'urun.dart';
import 'urun_deposu.dart';

enum _Filtre { tumu, kritik, sik, arsiv }

class UrunListesiEkrani extends ConsumerStatefulWidget {
  const UrunListesiEkrani({super.key, this.istek});

  /// Ana sayfadaki uyarıdan gelindiyse liste süzülmüş açılır; her gelişte yeni nesnedir
  final Object? istek;

  @override
  ConsumerState<UrunListesiEkrani> createState() => _UrunListesiEkraniState();
}

class _UrunListesiEkraniState extends ConsumerState<UrunListesiEkrani> {
  String _arama = '';
  late _Filtre _filtre = widget.istek == null ? _Filtre.tumu : _Filtre.kritik;

  @override
  void didUpdateWidget(UrunListesiEkrani eski) {
    super.didUpdateWidget(eski);
    if (widget.istek != null && widget.istek != eski.istek) _filtre = _Filtre.kritik;
  }

  @override
  Widget build(BuildContext context) {
    final urunler = ref.watch(urunListesiProvider);
    final yonetici = (ref.watch(profilProvider).value?.rol.yapar(Yetki.urun) ?? false);
    final arsiv = yonetici
        ? (ref.watch(arsivUrunleriProvider).value ?? const <Urun>[])
        : const <Urun>[];

    final genis = masaustu(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ürünler'),
        actions: genis
            ? [
                IconButton(
                  tooltip: 'Yenile',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => ref.invalidate(urunListesiProvider),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => context.push('/urun/yeni'),
                  icon: const Icon(Icons.add),
                  label: const Text('Ürün Ekle'),
                ),
              ]
            : null,
      ),
      floatingActionButton: genis
          ? null
          : FloatingActionButton.extended(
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
          final filtreler = Wrap(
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
          );

          if (genis) {
            return IcerikAlani(children: [
              Wrap(spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                SizedBox(
                  width: 320,
                  child: TextField(
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Ürün ara'),
                    onChanged: (v) => setState(() => _arama = v),
                  ),
                ),
                filtreler,
              ]),
              const SizedBox(height: 16),
              if (gorunen.isEmpty)
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('Aramaya uyan ürün yok', textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                )
              else
                _UrunTablosu(urunler: gorunen),
            ]);
          }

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
                filtreler,
                const SizedBox(height: 4),
                if (gorunen.isEmpty)
                  Padding(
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

String _durumMetni(Urun u) => [
      if (u.tur != UrunTur.alsat) u.tur.kisa,
      if (u.stokTutulur) u.sktTakibi ? 'SKT takipli' : 'SKT takibi yok',
    ].join(' · ');

class _UrunTablosu extends StatelessWidget {
  const _UrunTablosu({required this.urunler});
  final List<Urun> urunler;

  @override
  Widget build(BuildContext context) {
    // Rolün göremediği fiyat sütunları hiç çıkmaz
    final alisVar = urunler.any((u) => u.alisFiyati != null);
    final satisVar = urunler.any((u) => u.satisFiyati != null);
    return VeriTablosu(
      sutunlar: [
        const TabloSutunu('Ürün', esnek: 5),
        const TabloSutunu('Stok', esnek: 2, sagda: true),
        const TabloSutunu('Kritik seviye', esnek: 2, sagda: true),
        if (alisVar) const TabloSutunu('Alış', esnek: 2, sagda: true),
        if (satisVar) const TabloSutunu('Satış', esnek: 2, sagda: true),
        const TabloSutunu('Durum', esnek: 2),
      ],
      satirlar: [
        for (final u in urunler)
          TabloSatiri(
            onTap: () => context.push('/urun/${u.id}'),
            [
              TabloMetni(u.ad, kalin: true),
              TabloMetni(u.stokTutulur ? '${miktar(u.stok)} ${u.birim.kisa}' : '—', kalin: true, renk: u.kritikte ? Renk.kirmizi : null),
              TabloMetni(u.stokTutulur ? '${miktar(u.kritikStok)} ${u.birim.kisa}' : '—', renk: Renk.soluk),
              if (alisVar) TabloMetni(u.alisFiyati == null ? '—' : para(u.alisFiyati!), renk: Renk.soluk),
              if (satisVar) TabloMetni(u.satisFiyati == null ? '—' : para(u.satisFiyati!)),
              u.kritikte
                  ? TabloMetni('Kritik', kalin: true, renk: Renk.kirmizi)
                  : TabloMetni(_durumMetni(u), renk: Renk.soluk),
            ],
          ),
      ],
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
              : _durumMetni(urun),
          style: TextStyle(color: kritik ? Renk.kirmizi : Renk.soluk),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              urun.stokTutulur ? '${miktar(urun.stok)} ${urun.birim.kisa}' : '',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: kritik ? Renk.kirmizi : null,
              ),
            ),
            if (urun.satisFiyati != null)
              Text(
                para(urun.satisFiyati!),
                style: TextStyle(color: Renk.soluk, fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }
}
