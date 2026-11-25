import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/masaustu.dart';
import '../../shared/tarih_araligi.dart';
import '../oturum/oturum.dart';
import 'islem.dart';
import 'islem_deposu.dart';

final _tarihSaat = DateFormat('dd.MM.yyyy HH:mm');

enum _Filtre { tumu, satis, alis, iade, iptal }

/// Son işlemler. Rol yalnızca görebildiği türleri görür (satış elemanı satışları,
/// depocu alışları). Bir işleme dokunulunca detay, iade ve iptal açılır.
class IslemGecmisiEkrani extends ConsumerStatefulWidget {
  const IslemGecmisiEkrani({super.key});

  @override
  ConsumerState<IslemGecmisiEkrani> createState() => _IslemGecmisiEkraniState();
}

class _IslemGecmisiEkraniState extends ConsumerState<IslemGecmisiEkrani> {
  _Filtre _filtre = _Filtre.tumu;

  bool _uygun(IslemOzeti i) => switch (_filtre) {
        _Filtre.tumu => true,
        _Filtre.satis => i.tip == 'satis' && !i.iptal,
        _Filtre.alis => i.tip == 'alis' && !i.iptal,
        _Filtre.iade => i.tip.endsWith('_iade'),
        _Filtre.iptal => i.iptal,
      };

  /// null: son kayıtlar
  TarihAraligi? _aralik;

  FutureProvider<List<IslemOzeti>> get _kaynak => _aralik == null ? islemListesiProvider : islemAraligiProvider(_aralik!);

  void _yenile() => ref.invalidate(_kaynak);

  @override
  Widget build(BuildContext context) {
    final genis = masaustu(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('İşlem Geçmişi'),
        actions: genis
            ? [
                IconButton(
                  tooltip: 'Yenile',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => _yenile(),
                ),
              ]
            // Masaüstünde kasa defteri yan menüdedir
            : [
                if (ref.watch(profilProvider).value?.rol.paraGorur ?? false)
                  IconButton(
                    tooltip: 'Kasa defteri',
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    onPressed: () => context.push('/kasa'),
                  ),
              ],
      ),
      body: AsyncGorunum(
        deger: ref.watch(_kaynak),
        tekrarDene: () => _yenile(),
        veri: (liste) {
          if (liste.isEmpty && _aralik == null) {
            return const BosDurum(ikon: Icons.receipt_long_outlined, baslik: 'Henüz işlem yok');
          }
          final gorunen = liste.where(_uygun).toList();
          final filtreler = Wrap(spacing: 8, children: [
            for (final (f, ad) in const [
              (_Filtre.tumu, 'Tümü'),
              (_Filtre.satis, 'Satış'),
              (_Filtre.alis, 'Alış'),
              (_Filtre.iade, 'İade'),
              (_Filtre.iptal, 'İptal'),
            ])
              ChoiceChip(label: Text(ad), selected: _filtre == f, onSelected: (_) => setState(() => _filtre = f)),
            TarihAraligiCipi(secili: _aralik, onSecim: (a) => setState(() => _aralik = a)),
          ]);
          if (genis) {
            return IcerikAlani(children: [
              Align(alignment: Alignment.centerLeft, child: filtreler),
              const SizedBox(height: 16),
              if (gorunen.isEmpty)
                Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Bu filtrede işlem yok', textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                )
              else
                IslemTablosu(islemler: gorunen),
            ]);
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(_kaynak.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                filtreler,
                const SizedBox(height: 4),
                if (gorunen.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Bu filtrede işlem yok', textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
                  ),
                for (final i in gorunen) IslemSatiri(islem: i),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Masaüstünde işlem listesi
class IslemTablosu extends StatelessWidget {
  const IslemTablosu({super.key, required this.islemler});
  final List<IslemOzeti> islemler;

  @override
  Widget build(BuildContext context) => VeriTablosu(
        sutunlar: const [
          TabloSutunu('Tarih', esnek: 3),
          TabloSutunu('Tür', esnek: 3),
          TabloSutunu('Cari', esnek: 4),
          TabloSutunu('Kalem', esnek: 2),
          TabloSutunu('Tutar', esnek: 3, sagda: true),
        ],
        satirlar: [
          for (final i in islemler)
            TabloSatiri(
              onTap: () => context.push('/islem/${i.id}'),
              [
                TabloMetni(_tarihSaat.format(i.tarih), renk: Renk.soluk),
                TabloMetni(i.iptal ? '${i.tipAdi} (iptal)' : i.tipAdi, kalin: true, cizili: i.iptal, renk: i.iptal ? Renk.soluk : null),
                TabloMetni(i.cariAd ?? 'Perakende', cizili: i.iptal, renk: i.iptal ? Renk.soluk : null),
                TabloMetni(i.kalemSayisi == 0 ? 'Ürünsüz' : '${i.kalemSayisi} kalem', renk: Renk.soluk),
                TabloMetni(para(i.genelToplam), kalin: true, cizili: i.iptal, renk: i.iptal ? Renk.soluk : null),
              ],
            ),
        ],
      );
}

class IslemSatiri extends StatelessWidget {
  const IslemSatiri({super.key, required this.islem});
  final IslemOzeti islem;

  @override
  Widget build(BuildContext context) {
    final i = islem;
    final cizili = i.iptal ? TextStyle(decoration: TextDecoration.lineThrough, color: Renk.soluk) : null;
    final ikon = switch (i.tip) {
      'satis' => Icons.point_of_sale,
      'alis' => Icons.local_shipping_outlined,
      _ => Icons.undo,
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => context.push('/islem/${i.id}'),
      leading: CircleAvatar(
        backgroundColor: i.iptal ? Renk.cizgi : Renk.anaAcik,
        child: Icon(ikon, color: i.iptal ? Renk.soluk : Renk.ana, size: 20),
      ),
      title: Text('${i.tipAdi}${i.iptal ? ' (iptal)' : ''} · ${i.cariAd ?? 'perakende'}', style: cizili),
      subtitle: Text([_tarihSaat.format(i.tarih), i.kalemSayisi == 0 ? 'ürünsüz' : '${i.kalemSayisi} kalem'].join(' · ')),
      trailing: Text(para(i.genelToplam), style: (cizili ?? const TextStyle()).copyWith(fontWeight: FontWeight.w700)),
    );
  }
}
