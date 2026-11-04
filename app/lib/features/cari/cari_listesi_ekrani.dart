import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import 'cari.dart';
import 'cari_deposu.dart';

/// Rolün görebileceği cari türleri: satış elemanı müşterileri, depocu tedarikçileri görür.
List<CariTip> cariTipleri(Rol rol) => switch (rol) {
  Rol.patron => CariTip.values,
  Rol.satis => const [CariTip.musteri],
  Rol.depo => const [CariTip.tedarikci],
};

class CariListesiEkrani extends ConsumerStatefulWidget {
  const CariListesiEkrani({super.key});

  @override
  ConsumerState<CariListesiEkrani> createState() => _CariListesiEkraniState();
}

class _CariListesiEkraniState extends ConsumerState<CariListesiEkrani> {
  CariTip? _tip;
  String _arama = '';
  bool _sadeceGeciken = false;

  @override
  Widget build(BuildContext context) {
    final rol = ref.watch(profilProvider).value!.rol;
    final tipler = cariTipleri(rol);
    final tip = _tip ?? tipler.first;
    final cariler = ref.watch(cariListesiProvider);

    return Scaffold(
      appBar: AppBar(title: Text(tipler.length == 1 ? tip.cogul : 'Cariler')),
      floatingActionButton: FloatingActionButton.extended(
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
          final gorunen = buTip
              .where((c) => !_sadeceGeciken || c.vadesiGecti)
              .where((c) => aranan.isEmpty || metinSade(c.ad).contains(aranan))
              .toList();
          final geciken = buTip.where((c) => c.vadesiGecti).length;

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
                  const Padding(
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

class _CariSatiri extends StatelessWidget {
  const _CariSatiri({required this.cari, required this.bakiyeGoster});

  final Cari cari;
  final bool bakiyeGoster;

  static final _tarih = DateFormat('dd.MM.yyyy');

  @override
  Widget build(BuildContext context) {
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
            style: const TextStyle(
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
        trailing: bakiyeGoster
            ? Text(
                metin,
                style: TextStyle(fontWeight: FontWeight.w700, color: renk),
              )
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}
