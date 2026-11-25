import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/tercihler.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/masaustu.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'cari.dart';
import '../kasa/kasa.dart' show aranacakNumara;
import 'cari_deposu.dart';
import 'telefon_eylemleri.dart';

/// Rolün görebileceği cari türleri: satan müşterileri, mal kabul eden tedarikçileri görür.
List<CariTip> cariTipleri(Rol rol) => [
  if (rol.yapar(Yetki.satis)) CariTip.musteri,
  if (rol.yapar(Yetki.depo)) CariTip.tedarikci,
];

/// Eşit olanlar isme göre sıralanır
List<Cari> carileriSirala(List<Cari> cariler, CariSirasi sira) => [...cariler]..sort((a, b) {
    final f = switch (sira) {
      CariSirasi.bakiye => b.bakiye.abs().compareTo(a.bakiye.abs()),
      CariSirasi.isim => 0,
      // Hiç işlemi olmayanlar sonda
      CariSirasi.sonIslem => (b.sonIslem?.millisecondsSinceEpoch ?? 0).compareTo(a.sonIslem?.millisecondsSinceEpoch ?? 0),
    };
    return f != 0 ? f : turkceKarsilastir(a.ad, b.ad);
  });

class CariListesiEkrani extends ConsumerStatefulWidget {
  const CariListesiEkrani({super.key, this.istek});

  /// Ana sayfadaki uyarıdan gelindiyse gecikenler açılır; her gelişte yeni nesnedir
  final Object? istek;

  @override
  ConsumerState<CariListesiEkrani> createState() => _CariListesiEkraniState();
}

class _CariListesiEkraniState extends ConsumerState<CariListesiEkrani> {
  CariTip? _tip;
  String _arama = '';
  late bool _sadeceGeciken = widget.istek != null;

  @override
  void didUpdateWidget(CariListesiEkrani eski) {
    super.didUpdateWidget(eski);
    if (widget.istek != null && widget.istek != eski.istek) _sadeceGeciken = true;
  }

  /// Bakiye göremeyene bakiye sırası da açılmaz
  CariSirasi _sira(Rol rol) {
    final s = ref.watch(cariSirasiProvider);
    return s == CariSirasi.bakiye && !rol.paraGorur ? CariSirasi.isim : s;
  }

  @override
  Widget build(BuildContext context) {
    final rol = ref.watch(profilProvider).value!.rol;
    final tipler = cariTipleri(rol);
    final tip = _tip ?? tipler.firstOrNull ?? CariTip.musteri;
    final cariler = ref.watch(cariListesiProvider);

    final genis = masaustu(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(tipler.length == 1 ? tip.cogul : 'Cariler'),
        actions: genis
            ? [
                _SiralaDugmesi(secili: _sira(rol), bakiyeVar: rol.paraGorur),
                if (rol.yonetici) const _ArsivDugmesi(),
                IconButton(
                  tooltip: 'Yenile',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => ref.invalidate(cariListesiProvider),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => context.push('/cari/yeni?tip=${tip.name}'),
                  icon: const Icon(Icons.person_add_alt),
                  label: Text('${tip.etiket} Ekle'),
                ),
              ]
            : [
                _SiralaDugmesi(secili: _sira(rol), bakiyeVar: rol.paraGorur),
                if (rol.yonetici) const _ArsivDugmesi(),
              ],
      ),
      floatingActionButton: genis
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push('/cari/yeni?tip=${tip.name}'),
              icon: const Icon(Icons.person_add_alt),
              label: Text('${tip.etiket} Ekle'),
            ),
      body: AsyncGorunum(
        deger: cariler,
        tekrarDene: () => ref.invalidate(cariListesiProvider),
        veri: (liste) {
          final buTip = liste.where((c) => c.tip == tip).toList();
          final aranan = metinSade(_arama);
          final gorunen = carileriSirala(buTip, _sira(rol))
              .where((c) => !_sadeceGeciken || c.vadesiGecti)
              .where((c) => aranan.isEmpty || metinSade(c.ad).contains(aranan))
              .toList();
          final geciken = buTip.where((c) => c.vadesiGecti).length;

          if (genis) {
            return IcerikAlani(children: [
              Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                SizedBox(
                  width: 320,
                  child: TextField(
                    decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: '${tip.etiket} ara'),
                    onChanged: (v) => setState(() => _arama = v),
                  ),
                ),
                if (tipler.length > 1)
                  SizedBox(
                    width: 300,
                    child: SegmentedButton<CariTip>(
                      segments: [for (final t in tipler) ButtonSegment(value: t, label: Text(t.cogul))],
                      selected: {tip},
                      onSelectionChanged: (s) => setState(() => _tip = s.first),
                    ),
                  ),
                if (rol.paraGorur && geciken > 0) ...[
                  ChoiceChip(
                    label: Text('Tümü ${buTip.length}'),
                    selected: !_sadeceGeciken,
                    onSelected: (_) => setState(() => _sadeceGeciken = false),
                  ),
                  ChoiceChip(
                    label: Text('Geciken $geciken'),
                    selected: _sadeceGeciken,
                    onSelected: (_) => setState(() => _sadeceGeciken = true),
                  ),
                ],
              ]),
              const SizedBox(height: 16),
              if (buTip.isEmpty)
                BosDurum(
                  ikon: tip == CariTip.musteri ? Icons.people_outline : Icons.local_shipping_outlined,
                  baslik: 'Henüz ${tip.etiket.toLowerCase()} eklenmemiş',
                )
              else if (gorunen.isEmpty)
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('Aramaya uyan kayıt yok', textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                )
              else
                _CariTablosu(cariler: gorunen, bakiyeGoster: rol.paraGorur),
            ]);
          }

          return RefreshIndicator(
            onRefresh: () => ref.refresh(cariListesiProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                if (tipler.length > 1) ...[
                  SegmentedButton<CariTip>(
                    segments: [
                      for (final t in tipler)
                        ButtonSegment(value: t, label: Text(t.cogul)),
                    ],
                    selected: {tip},
                    onSelectionChanged: (s) => setState(() => _tip = s.first),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: '${tip.etiket} ara',
                  ),
                  onChanged: (v) => setState(() => _arama = v),
                ),
                if (rol.paraGorur && geciken > 0) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text('Tümü ${buTip.length}'),
                        selected: !_sadeceGeciken,
                        onSelected: (_) =>
                            setState(() => _sadeceGeciken = false),
                      ),
                      ChoiceChip(
                        label: Text('Geciken $geciken'),
                        selected: _sadeceGeciken,
                        onSelected: (_) =>
                            setState(() => _sadeceGeciken = true),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 4),
                if (buTip.isEmpty)
                  BosDurum(
                    ikon: tip == CariTip.musteri
                        ? Icons.people_outline
                        : Icons.local_shipping_outlined,
                    baslik: 'Henüz ${tip.etiket.toLowerCase()} eklenmemiş',
                    aciklama: tip == CariTip.musteri
                        ? 'İlk müşterini ekleyerek veresiye ve tahsilatları takip et.'
                        : 'Mal aldığın toptancıları ekleyerek borçlarını takip et.',
                  )
                else if (gorunen.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Aramaya uyan kayıt yok',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Renk.soluk),
                    ),
                  ),
                for (final c in gorunen)
                  _CariSatiri(cari: c, bakiyeGoster: rol.paraGorur),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SiralaDugmesi extends ConsumerWidget {
  const _SiralaDugmesi({required this.secili, required this.bakiyeVar});

  final CariSirasi secili;
  final bool bakiyeVar;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PopupMenuButton<CariSirasi>(
        tooltip: 'Sırala',
        icon: const Icon(Icons.sort),
        initialValue: secili,
        onSelected: (s) => ref.read(cariSirasiProvider.notifier).sec(s),
        itemBuilder: (_) => [
          for (final s in CariSirasi.values)
            if (bakiyeVar || s != CariSirasi.bakiye)
              CheckedPopupMenuItem(value: s, checked: s == secili, child: Text(s.etiket)),
        ],
      );
}

/// Arşivlenmiş carileri açar; dokunulan kayıt kartından arşivden çıkarılır veya silinir
class _ArsivDugmesi extends StatelessWidget {
  const _ArsivDugmesi();

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Arşivlenenler',
        icon: const Icon(Icons.archive_outlined),
        onPressed: () async {
          final id = await showDialog<String>(context: context, builder: (_) => const _ArsivPenceresi());
          if (id != null && context.mounted) context.push('/cari/$id/duzenle');
        },
      );
}

class _ArsivPenceresi extends ConsumerWidget {
  const _ArsivPenceresi();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AlertDialog(
      title: const Text('Arşivlenen cariler'),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: 360,
        child: ref.watch(arsivCarileriProvider).when(
              loading: () => const SizedBox(height: 80, child: Center(child: CircularProgressIndicator())),
              error: (_, _) => const Padding(padding: EdgeInsets.all(16), child: Text('Arşiv yüklenemedi')),
              data: (liste) => liste.isEmpty
                  ? Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Arşivde kayıt yok. Artık çalışmadığınız cariyi kartından arşivleyebilirsiniz.',
                          style: TextStyle(color: Renk.soluk)),
                    )
                  : ListView(shrinkWrap: true, children: [
                      for (final c in liste)
                        ListTile(
                          title: Text(c.ad),
                          subtitle: Text([c.tip.etiket, if (c.bakiye != 0) 'bakiye ${isaretliPara(c.bakiye)}'].join(' · ')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.pop(context, c.id),
                        ),
                    ]),
            ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat'))],
    );
  }
}

class _CariTablosu extends ConsumerWidget {
  const _CariTablosu({required this.cariler, required this.bakiyeGoster});

  final List<Cari> cariler;
  final bool bakiyeGoster;

  static final _tarih = DateFormat('dd.MM.yyyy');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return VeriTablosu(
      sutunlar: [
        const TabloSutunu('Ad', esnek: 4),
        const TabloSutunu('Telefon', esnek: 3),
        if (bakiyeGoster) ...const [
          TabloSutunu('En yakın vade', esnek: 3),
          TabloSutunu('Durum', esnek: 2),
          TabloSutunu('Bakiye', esnek: 2, sagda: true),
        ],
        if (Config.telefonOzellikleri) const TabloSutunu('', genislik: 64, sagda: true),
      ],
      satirlar: [
        for (final c in cariler)
          TabloSatiri(
            onTap: () => context.push('/cari/${c.id}'),
            [
              Row(children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: Renk.anaAcik,
                  child: Text(
                    c.ad.characters.first.toUpperCase(),
                    style: TextStyle(color: Renk.ana, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: TabloMetni(c.ad, kalin: true)),
              ]),
              TabloMetni(c.telefon ?? '—', renk: Renk.soluk),
              if (bakiyeGoster) ...[
                TabloMetni(
                  c.enYakinVade != null && c.bakiye > 0 ? _tarih.format(c.enYakinVade!) : '—',
                  renk: c.vadesiGecti ? Renk.kirmizi : Renk.soluk,
                ),
                TabloMetni(
                  switch (c.bakiye) {
                    0 => 'Hesap temiz',
                    > 0 => c.vadesiGecti ? 'Vade geçti' : 'Bize borçlu',
                    _ => 'Borcumuz',
                  },
                  renk: c.vadesiGecti ? Renk.kirmizi : Renk.soluk,
                ),
                TabloMetni(
                  c.bakiye == 0 ? '—' : paraKisa(c.bakiye.abs()),
                  kalin: true,
                  renk: c.bakiye < 0 ? Renk.sari : (c.vadesiGecti ? Renk.kirmizi : null),
                ),
              ],
              if (Config.telefonOzellikleri)
                if (aranacakNumara(c.telefon) case final numara?)
                  IconButton(
                    tooltip: '${c.ad} ara',
                    icon: Icon(Icons.call_outlined, color: Renk.ana, size: 20),
                    onPressed: () => telefonuAra(context, ref, numara),
                  )
                else
                  const SizedBox.shrink(),
            ],
          ),
      ],
    );
  }
}

class _CariSatiri extends ConsumerWidget {
  const _CariSatiri({required this.cari, required this.bakiyeGoster});

  final Cari cari;
  final bool bakiyeGoster;

  static final _tarih = DateFormat('dd.MM.yyyy');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final numara = Config.telefonOzellikleri ? aranacakNumara(cari.telefon) : null;
    final b = cari.bakiye;
    final (String metin, Color? renk) = switch (b) {
      0 => ('Hesap temiz', Renk.soluk),
      > 0 => (paraKisa(b), cari.vadesiGecti ? Renk.kirmizi : null),
      _ => (paraKisa(-b), Renk.sari),
    };
    final altYazi = [
      if (b > 0) 'bize borçlu',
      if (b < 0) 'borcumuz',
      if (cari.enYakinVade != null && b > 0)
        cari.vadesiGecti
            ? 'vade geçti (${_tarih.format(cari.enYakinVade!)})'
            : 'vade ${_tarih.format(cari.enYakinVade!)}',
      if (b == 0 && cari.telefon != null) cari.telefon!,
    ].join(' · ');

    return Card(
      margin: const EdgeInsets.only(top: 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: () => context.push('/cari/${cari.id}'),
        leading: CircleAvatar(
          backgroundColor: Renk.anaAcik,
          child: Text(
            cari.ad.characters.first.toUpperCase(),
            style: TextStyle(
              color: Renk.ana,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        title: Text(
          cari.ad,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: altYazi.isEmpty
            ? null
            : Text(
                altYazi,
                style: TextStyle(
                  color: cari.vadesiGecti ? Renk.kirmizi : Renk.soluk,
                ),
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (bakiyeGoster)
              Text(
                metin,
                style: TextStyle(fontWeight: FontWeight.w700, color: renk),
              )
            else
              const Icon(Icons.chevron_right),
            if (numara != null)
              IconButton(
                tooltip: '${cari.ad} ara',
                icon: Icon(Icons.call_outlined, color: Renk.ana),
                onPressed: () => telefonuAra(context, ref, numara),
              ),
          ],
        ),
      ),
    );
  }
}
