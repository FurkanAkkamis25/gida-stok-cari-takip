import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/hata.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../islem/barkod.dart';
import '../islem/barkod_tarayici.dart';
import '../islem/islem_deposu.dart';
import '../islem/islem_pencereleri.dart';
import '../urun/urun.dart';
import '../urun/urun_deposu.dart';
import 'stok.dart';
import 'stok_deposu.dart';

/// Fire ve sayım ekranlarında ortak ürün bulma alanı: isimle arama, elle barkod
/// ve kamerayla barkod. Seçilen ürün ve (koli / terazi barkodundan gelen) miktar bildirilir.
class UrunAramaAlani extends ConsumerStatefulWidget {
  const UrunAramaAlani({super.key, required this.onSec, this.uygun = _stokTutulan, this.ipucu = 'Ürün ara veya barkod yaz'});

  final void Function(Urun urun, double? miktar) onSec;
  final String ipucu;

  /// Seçilebilecek ürünler; varsayılan olarak stoğu tutulanlar
  final bool Function(Urun urun) uygun;

  static bool _stokTutulan(Urun u) => u.stokTutulur;

  @override
  ConsumerState<UrunAramaAlani> createState() => _UrunAramaAlaniState();
}

class _UrunAramaAlaniState extends ConsumerState<UrunAramaAlani> {
  final _arama = TextEditingController();

  @override
  void dispose() {
    _arama.dispose();
    super.dispose();
  }

  Future<void> _barkod(String kod, {bool elle = false}) async {
    try {
      final harita = await ref.read(barkodHaritasiProvider.future);
      final urunler = await ref.read(urunListesiProvider.future);
      final sonuc = barkodCoz(kod, harita);
      final urun = sonuc == null ? null : urunler.where((u) => u.id == sonuc.urunId).firstOrNull;
      if (!mounted) return;
      if (urun == null) {
        if (sonuc != null) return bildir(context, 'Bu barkod arşivlenmiş bir ürüne ait', hata: true);
        if (elle && !barkodGecerli(kod)) return bildir(context, barkodBulunamadi, hata: true);
        if (await bilinmeyenBarkodEkle(context, ref, kod) && mounted) await _barkod(kod);
        return;
      }
      if (!widget.uygun(urun)) return bildir(context, '${urun.ad} için stok tutulmuyor', hata: true);
      setState(_arama.clear);
      widget.onSec(urun, sonuc!.miktar == 1 ? null : sonuc.miktar);
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final urunler = ref.watch(urunListesiProvider);
    final lotlar = ref.watch(acikLotlarProvider).value ?? const <String, List<Lot>>{};
    ref.watch(barkodHaritasiProvider);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: TextField(
            controller: _arama,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: widget.ipucu),
            onChanged: (_) => setState(() {}),
            onSubmitted: (m) {
              if (RegExp(r'^\d{7,14}$').hasMatch(m.trim())) _barkod(m.trim(), elle: true);
            },
          ),
        ),
        if (Config.telefonOzellikleri) ...[
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Kamerayla barkod okut',
            iconSize: 28,
            style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
            onPressed: () async {
              final kod = await BarkodTarayici.ac(context);
              if (kod != null) await _barkod(kod);
            },
            icon: const Icon(Icons.qr_code_scanner),
          ),
        ],
      ]),
      if (_arama.text.trim().isNotEmpty)
        AsyncGorunum(
          deger: urunler,
          veri: (liste) {
            final aranan = metinSade(_arama.text);
            final uygun = liste.where((u) => widget.uygun(u) && metinSade(u.ad).contains(aranan)).take(20).toList();
            if (uygun.isEmpty) {
              return Padding(
                padding: EdgeInsets.all(12),
                child: Text('Ürün bulunamadı', style: TextStyle(color: Renk.soluk)),
              );
            }
            return Column(children: [
              for (final u in uygun)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(u.ad, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(sktOzeti(u, lotlar[u.id])),
                  trailing: Icon(Icons.add_circle, color: Renk.ana),
                  onTap: () {
                    setState(_arama.clear);
                    widget.onSec(u, null);
                  },
                ),
            ]);
          },
        ),
    ]);
  }
}

/// "Stok 58 ad · en yakın SKT 28.10.2026" gibi kısa özet
String sktOzeti(Urun u, List<Lot>? lotlar) {
  if (!u.stokTutulur) return u.tur.kisa;
  final ilk = lotlar?.where((l) => l.skt != null).firstOrNull;
  final skt = ilk == null ? '' : ' · en yakın SKT ${ilk.skt!.day.toString().padLeft(2, '0')}.${ilk.skt!.month.toString().padLeft(2, '0')}.${ilk.skt!.year}';
  return 'Stok ${miktar(u.stok)} ${u.birim.kisa}$skt';
}
