import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import 'rapor.dart';

final _kisaTarih = DateFormat('d MMM', 'tr_TR');

/// Yönetici raporları: tahmini kâr, stok değeri, fire, nakit akışı,
/// önceki dönemle karşılaştırma, en çok satanlar ve gider dağılımı.
class RaporEkrani extends ConsumerStatefulWidget {
  const RaporEkrani({super.key, this.bugun});

  /// Testler için sabit tarih
  final DateTime? bugun;

  @override
  ConsumerState<RaporEkrani> createState() => _RaporEkraniState();
}

class _RaporEkraniState extends ConsumerState<RaporEkrani> {
  RaporDonemi _donem = RaporDonemi.buAy;

  @override
  Widget build(BuildContext context) {
    final bugun = widget.bugun ?? DateTime.now();
    final aralik = _donem.aralik(bugun);
    final oncekiAralik = _donem.oncekiAralik(bugun);
    final rapor = ref.watch(raporProvider(aralik));
    final onceki = ref.watch(raporProvider(oncekiAralik)).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Raporlar')),
      body: RefreshIndicator(
        onRefresh: () => Future.wait([ref.refresh(raporProvider(aralik).future), ref.refresh(raporProvider(oncekiAralik).future)]),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final d in RaporDonemi.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: Text(d.etiket), selected: d == _donem, onSelected: (_) => setState(() => _donem = d)),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              '${_kisaTarih.format(aralik.$1)} – ${_kisaTarih.format(aralik.$2)} · '
              'karşılaştırma: ${_kisaTarih.format(oncekiAralik.$1)} – ${_kisaTarih.format(oncekiAralik.$2)}',
              style: const TextStyle(color: Renk.soluk, fontSize: 12),
            ),
          ),
          AsyncGorunum(
            deger: rapor,
            tekrarDene: () => ref.invalidate(raporProvider(aralik)),
            veri: (r) => _Icerik(r: r, onceki: onceki),
          ),
        ]),
      ),
    );
  }
}

class _Icerik extends StatelessWidget {
  const _Icerik({required this.r, this.onceki});

  final RaporOzeti r;
  final RaporOzeti? onceki;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _KarKarti(r: r),
      if (r.urunsuzSatis > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Ürün seçilmeden girilen ${para(r.urunsuzSatis)} satışın maliyeti bilinmediği için kâra katılmadı.',
            style: const TextStyle(color: Renk.soluk, fontSize: 12),
          ),
        ),
      const SizedBox(height: 12),
      // Sabit oranlı ızgara yerine: yükseklik içeriğe göre, aynı satırdaki kutular eşit
      _KutuSatiri(
        _Kutu('Stok değeri', paraKisa(r.stokDegeri), alt: 'şu an, alış fiyatıyla'),
        _Kutu('Fire', paraKisa(r.fireTutar), alt: '${miktar(r.fireMiktar)} birim', renk: r.fireTutar > 0 ? Renk.kirmizi : null),
      ),
      const SizedBox(height: 10),
      _KutuSatiri(
        _Kutu('Nakit giriş', paraKisa(r.nakitGiris), alt: 'tahsilatlar'),
        _Kutu('Nakit çıkış', paraKisa(r.nakitCikis), alt: 'ödemeler ve giderler'),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Önceki dönemle karşılaştırma', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            _Karsilastirma('Satış', r.satisToplam, onceki?.satisToplam),
            _Karsilastirma('Tahsilat', r.nakitGiris, onceki?.nakitGiris),
            _Karsilastirma('Gider', r.gider, onceki?.gider, artisKotu: true),
            _Karsilastirma('Fire', r.fireTutar, onceki?.fireTutar, artisKotu: true),
            _Karsilastirma('Tahmini kâr', r.tahminiKar, onceki?.tahminiKar),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      const Text('En çok satanlar', style: TextStyle(fontWeight: FontWeight.w700)),
      if (r.enCokSatanlar.isEmpty)
        const Padding(padding: EdgeInsets.all(12), child: Text('Bu dönemde ürünlü satış yok', style: TextStyle(color: Renk.soluk))),
      for (final (i, u) in r.enCokSatanlar.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(backgroundColor: Renk.anaAcik, child: Text('${i + 1}', style: const TextStyle(color: Renk.ana))),
          title: Text(u.ad),
          subtitle: Text('${miktar(u.miktar)} birim · kâr ${para(u.kar)}'),
          trailing: Text(para(u.tutar), style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      const SizedBox(height: 8),
      const Text('Giderler', style: TextStyle(fontWeight: FontWeight.w700)),
      if (r.giderTurleri.isEmpty)
        const Padding(padding: EdgeInsets.all(12), child: Text('Bu dönemde gider yok', style: TextStyle(color: Renk.soluk))),
      for (final (ad, tutar) in r.giderTurleri)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(ad),
          trailing: Text(para(tutar), style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
    ]);
  }
}

class _KarKarti extends StatelessWidget {
  const _KarKarti({required this.r});
  final RaporOzeti r;

  @override
  Widget build(BuildContext context) {
    const etiket = TextStyle(color: Colors.white70, fontSize: 12);
    const deger = TextStyle(color: Colors.white, fontWeight: FontWeight.w600);
    Widget satir(String a, String b) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [Expanded(child: Text(a, style: etiket)), Text(b, style: deger)]),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Renk.ana, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Tahmini net kâr', style: etiket),
        Text(para(r.tahminiKar), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
        const Text('Satış kârı (KDV hariç) − giderler', style: etiket),
        const Divider(color: Colors.white24, height: 20),
        satir('Satış (KDV hariç)', para(r.satisNet)),
        satir('Satılan malın maliyeti', dusulenPara(r.maliyet)),
        satir('Brüt kâr', para(r.brutKar)),
        satir('Giderler', dusulenPara(r.gider)),
        satir('${r.satisSayisi} satış · toplam (KDV dahil)', para(r.satisToplam)),
      ]),
    );
  }
}

class _KutuSatiri extends StatelessWidget {
  const _KutuSatiri(this.sol, this.sag);

  final Widget sol;
  final Widget sag;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: sol),
          const SizedBox(width: 10),
          Expanded(child: sag),
        ]),
      );
}

class _Kutu extends StatelessWidget {
  const _Kutu(this.baslik, this.deger, {required this.alt, this.renk});

  final String baslik;
  final String deger;
  final String alt;
  final Color? renk;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(baslik, style: const TextStyle(color: Renk.soluk, fontSize: 12)),
            Text(deger, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: renk)),
            Text(alt, style: const TextStyle(color: Renk.soluk, fontSize: 11), overflow: TextOverflow.ellipsis),
          ]),
        ),
      );
}

class _Karsilastirma extends StatelessWidget {
  const _Karsilastirma(this.ad, this.simdi, this.onceki, {this.artisKotu = false});

  final String ad;
  final double simdi;
  final double? onceki;

  /// Gider ve firede artış kötüdür (kırmızı)
  final bool artisKotu;

  @override
  Widget build(BuildContext context) {
    final yuzde = onceki == null ? null : degisim(simdi, onceki!);
    final yuvarlak = yuzde?.round();
    final iyi = yuvarlak == null || yuvarlak == 0 ? null : (yuvarlak > 0) != artisKotu;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(child: Text(ad)),
        Text(paraKisa(simdi), style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(width: 8),
        Container(
          width: 64,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: iyi == null ? Renk.cizgi.withValues(alpha: .4) : (iyi ? Renk.anaAcik : Renk.kirmiziAcik),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            yuvarlak == null ? '—' : degisimYaz(yuvarlak),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: iyi == null ? Renk.soluk : (iyi ? Renk.ana : Renk.kirmizi),
            ),
          ),
        ),
      ]),
    );
  }
}
