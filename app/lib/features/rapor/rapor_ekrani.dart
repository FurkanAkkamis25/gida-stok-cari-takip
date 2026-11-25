import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/masaustu.dart';
import '../../shared/tarih_araligi.dart';
import '../../shared/pdf_belge.dart';
import '../oturum/oturum.dart';
import 'rapor.dart';
import 'rapor_detay_ekrani.dart';
import 'rapor_pdf.dart';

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

  /// Takvimden seçildiyse hazır dönemin yerine geçer
  TarihAraligi? _ozel;

  @override
  Widget build(BuildContext context) {
    final bugun = widget.bugun ?? DateTime.now();
    final aralik = _ozel ?? _donem.aralik(bugun);
    final oncekiAralik = _ozel == null ? _donem.oncekiAralik(bugun) : oncekiEsitAralik(_ozel!);
    final rapor = ref.watch(raporProvider(aralik));
    final oncekiRapor = ref.watch(raporProvider(oncekiAralik)).value;
    final eksik = !karsilastirilabilir(rapor.value?.ilkTarih, oncekiAralik.$1);
    final onceki = eksik ? null : oncekiRapor;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Raporlar'),
        actions: [
          PdfDugmesi(
            ipucu: 'Raporu PDF olarak paylaş',
            hazirla: () async {
              final (r, o, firma) = await (
                ref.read(raporProvider(aralik).future),
                ref.read(raporProvider(oncekiAralik).future),
                ref.read(profilProvider.future),
              ).wait;
              final veri = await raporPdf(
                firmaAd: firma!.firmaAd,
                aralik: aralik,
                oncekiAralik: oncekiAralik,
                r: r,
                onceki: o,
                olusturma: DateTime.now(),
              );
              return (veri, 'rapor-${pdfTarih(aralik.$1)}-${pdfTarih(aralik.$2)}.pdf');
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => Future.wait([ref.refresh(raporProvider(aralik).future), ref.refresh(raporProvider(oncekiAralik).future)]),
        child: _RaporDuzeni(children: [
          if (ref.watch(profilProvider).value?.rol case final rol?) ...[
            RaporKutulari(rol: rol, aralik: aralik, degerler: {
              if (rapor.value case final r?) ...{
                RaporTuru.stok: paraKisa(r.stokDegeri),
                RaporTuru.nakit: 'net ${isaretliPara(r.nakitGiris - r.nakitCikis)}',
              },
            }),
            const SizedBox(height: 16),
          ],
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final d in RaporDonemi.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(d.etiket),
                    selected: _ozel == null && d == _donem,
                    onSelected: (_) => setState(() {
                      _donem = d;
                      _ozel = null;
                    }),
                  ),
                ),
              TarihAraligiCipi(secili: _ozel, onSecim: (a) => setState(() => _ozel = a)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              '${_kisaTarih.format(aralik.$1)} – ${_kisaTarih.format(aralik.$2)}'
              '${eksik ? '' : ' · karşılaştırma: ${_kisaTarih.format(oncekiAralik.$1)} – ${_kisaTarih.format(oncekiAralik.$2)}'}',
              style: TextStyle(color: Renk.soluk, fontSize: 12),
            ),
          ),
          AsyncGorunum(
            deger: rapor,
            tekrarDene: () => ref.invalidate(raporProvider(aralik)),
            veri: (r) => masaustu(context) ? _MasaustuIcerik(r: r, onceki: onceki, eksik: eksik) : _Icerik(r: r, onceki: onceki, eksik: eksik),
          ),
        ]),
      ),
    );
  }
}

/// Telefonda düz liste, masaüstünde içerik alanı
class _RaporDuzeni extends StatelessWidget {
  const _RaporDuzeni({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => masaustu(context)
      ? IcerikAlani(children: children)
      : ListView(padding: const EdgeInsets.all(16), children: children);
}

class _MasaustuIcerik extends StatelessWidget {
  const _MasaustuIcerik({required this.r, this.onceki, required this.eksik});

  final bool eksik;

  final RaporOzeti r;
  final RaporOzeti? onceki;

  @override
  Widget build(BuildContext context) {
    Widget kart(Widget icerik) => Card(child: Padding(padding: const EdgeInsets.all(16), child: icerik));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EsitSatir(children: [
        OzetKutusu(baslik: 'Satış (KDV dahil)', deger: paraKisa(r.satisToplam), alt: '${r.satisSayisi} satış'),
        OzetKutusu(baslik: 'Nakit giriş', deger: paraKisa(r.nakitGiris), alt: 'tahsilatlar'),
        OzetKutusu(baslik: 'Nakit çıkış', deger: paraKisa(r.nakitCikis), alt: 'ödemeler ve giderler'),
        OzetKutusu(baslik: 'Stok değeri', deger: paraKisa(r.stokDegeri), alt: 'şu an, alış fiyatıyla'),
        OzetKutusu(baslik: 'Fire', deger: paraKisa(r.fireTutar), alt: '${miktar(r.fireMiktar)} birim', renk: r.fireTutar > 0 ? Renk.kirmizi : null),
      ]),
      if (r.urunsuzSatis > 0)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            'Ürün seçilmeden girilen ${para(r.urunsuzSatis)} satışın maliyeti bilinmediği için kâra katılmadı.',
            style: TextStyle(color: Renk.soluk, fontSize: 12),
          ),
        ),
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _KarKarti(r: r)),
        const SizedBox(width: 14),
        Expanded(child: _KarsilastirmaKarti(r: r, onceki: onceki, eksik: eksik)),
      ]),
      const SizedBox(height: 14),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: kart(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('En çok satanlar', style: TextStyle(fontWeight: FontWeight.w700)),
            _EnCokSatanlar(r: r),
          ])),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: kart(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Giderler', style: TextStyle(fontWeight: FontWeight.w700)),
            _Giderler(r: r),
          ])),
        ),
      ]),
    ]);
  }
}

class _KarsilastirmaKarti extends StatelessWidget {
  const _KarsilastirmaKarti({required this.r, this.onceki, required this.eksik});

  final bool eksik;

  final RaporOzeti r;
  final RaporOzeti? onceki;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Önceki dönemle karşılaştırma', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            if (eksik) Text(karsilastirmaYok, style: TextStyle(color: Renk.soluk, fontSize: 12)),
            _Karsilastirma('Satış', r.satisToplam, onceki?.satisToplam),
            _Karsilastirma('Tahsilat', r.nakitGiris, onceki?.nakitGiris),
            _Karsilastirma('Gider', r.gider, onceki?.gider, artisKotu: true),
            _Karsilastirma('Fire', r.fireTutar, onceki?.fireTutar, artisKotu: true),
            _Karsilastirma('Tahmini kâr', r.tahminiKar, onceki?.tahminiKar),
          ]),
        ),
      );
}

class _EnCokSatanlar extends StatelessWidget {
  const _EnCokSatanlar({required this.r});
  final RaporOzeti r;

  @override
  Widget build(BuildContext context) {
    if (r.enCokSatanlar.isEmpty) {
      return Padding(padding: EdgeInsets.all(12), child: Text('Bu dönemde ürünlü satış yok', style: TextStyle(color: Renk.soluk)));
    }
    return Column(children: [
      for (final (i, u) in r.enCokSatanlar.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(backgroundColor: Renk.anaAcik, child: Text('${i + 1}', style: TextStyle(color: Renk.ana))),
          title: Text(u.ad),
          subtitle: Text('${miktar(u.miktar)} birim${u.kar == null ? '' : ' · kâr ${para(u.kar!)}'}'),
          trailing: Text(para(u.tutar), style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
    ]);
  }
}

class _Giderler extends StatelessWidget {
  const _Giderler({required this.r});
  final RaporOzeti r;

  @override
  Widget build(BuildContext context) {
    if (r.giderTurleri.isEmpty) {
      return Padding(padding: EdgeInsets.all(12), child: Text('Bu dönemde gider yok', style: TextStyle(color: Renk.soluk)));
    }
    return Column(children: [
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

class _Icerik extends StatelessWidget {
  const _Icerik({required this.r, this.onceki, required this.eksik});

  final bool eksik;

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
            style: TextStyle(color: Renk.soluk, fontSize: 12),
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
      _KarsilastirmaKarti(r: r, onceki: onceki, eksik: eksik),
      const SizedBox(height: 16),
      const Text('En çok satanlar', style: TextStyle(fontWeight: FontWeight.w700)),
      _EnCokSatanlar(r: r),
      const SizedBox(height: 8),
      const Text('Giderler', style: TextStyle(fontWeight: FontWeight.w700)),
      _Giderler(r: r),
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
      decoration: BoxDecoration(color: Renk.anaZemin, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Tahmini net kâr', style: etiket),
        Text(para(r.tahminiKar), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
        Row(children: [
          const Expanded(child: Text('Satış kârı (KDV hariç) − giderler', style: etiket)),
          IconButton(
            tooltip: 'Nasıl hesaplanır?',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.help_outline, color: Colors.white70, size: 20),
            onPressed: () => showDialog<void>(context: context, builder: (_) => const _HesapAciklamasi()),
          ),
        ]),
        const Divider(color: Colors.white24, height: 20),
        satir('Satış (KDV hariç)', para(r.satisNet)),
        satir('Satılan malın maliyeti', dusulenPara(r.maliyet)),
        if (r.kullanim != 0)
          satir('Kullanılan malzeme${r.malzemeOrani == null ? '' : ' · satışa oranı ${r.malzemeOrani}'}', dusulenPara(r.kullanim)),
        satir('Brüt kâr', para(r.brutKar)),
        satir('Giderler', dusulenPara(r.gider)),
        satir('${r.satisSayisi} satış · toplam (KDV dahil)', para(r.satisToplam)),
      ]),
    );
  }
}

class _HesapAciklamasi extends StatelessWidget {
  const _HesapAciklamasi();

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Kâr nasıl hesaplanır?'),
        content: const SingleChildScrollView(
          child: Text(
            'Satış − satılan malın maliyeti − kullanılan malzeme − giderler = tahmini net kâr\n\n'
            '• KDV sizin geliriniz olmadığı için tutarlar KDV hariç alınır.\n'
            '• Maliyet, ürün kartındaki son alış fiyatıyla hesaplanır.\n'
            '• İadeler düşülür, iptaller sayılmaz.\n'
            '• Maaş ve avanslar giderlerin içindedir; ödendiği gün sayılır.\n'
            '• Ürün seçmeden girilen satışın maliyeti bilinmediği için kâra katılmaz.\n'
            '• Fire, kârdan ayrıca düşülmez; ayrı gösterilir.',
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tamam'))],
      );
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
            Text(baslik, style: TextStyle(color: Renk.soluk, fontSize: 12)),
            Text(deger, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: renk)),
            Text(alt, style: TextStyle(color: Renk.soluk, fontSize: 11), overflow: TextOverflow.ellipsis),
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
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ad),
            if (onceki != null) Text('önceki ${paraKisa(onceki!)}', style: TextStyle(color: Renk.soluk, fontSize: 11)),
          ]),
        ),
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
