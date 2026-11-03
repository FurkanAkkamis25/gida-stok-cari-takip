import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('İşlem Geçmişi')),
      body: AsyncGorunum(
        deger: ref.watch(islemListesiProvider),
        tekrarDene: () => ref.invalidate(islemListesiProvider),
        veri: (liste) {
          if (liste.isEmpty) {
            return const BosDurum(ikon: Icons.receipt_long_outlined, baslik: 'Henüz işlem yok');
          }
          final gorunen = liste.where(_uygun).toList();
          return RefreshIndicator(
            onRefresh: () => ref.refresh(islemListesiProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                Wrap(spacing: 8, children: [
                  for (final (f, ad) in const [
                    (_Filtre.tumu, 'Tümü'),
                    (_Filtre.satis, 'Satış'),
                    (_Filtre.alis, 'Alış'),
                    (_Filtre.iade, 'İade'),
                    (_Filtre.iptal, 'İptal'),
                  ])
                    ChoiceChip(label: Text(ad), selected: _filtre == f, onSelected: (_) => setState(() => _filtre = f)),
                ]),
                const SizedBox(height: 4),
                if (gorunen.isEmpty)
                  const Padding(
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

class IslemSatiri extends StatelessWidget {
  const IslemSatiri({super.key, required this.islem});
  final IslemOzeti islem;

  @override
  Widget build(BuildContext context) {
    final i = islem;
    final cizili = i.iptal ? const TextStyle(decoration: TextDecoration.lineThrough, color: Renk.soluk) : null;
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
