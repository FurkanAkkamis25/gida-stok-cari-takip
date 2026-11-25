import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/async_gorunum.dart';
import '../../shared/pdf_belge.dart';
import '../../shared/tarih_araligi.dart';
import '../cari/cari.dart';
import '../cari/cari_deposu.dart';
import '../kasa/kasa.dart';
import '../oturum/oturum.dart';
import '../oturum/profil.dart';
import '../urun/urun.dart';
import 'rapor_detay.dart';

final _gun = DateFormat('dd.MM.yyyy');

enum RaporTuru {
  borc('Borç / Alacak', 'Kim ne kadar borçlu', Icons.people_alt_outlined, false),
  vade('Vadeler', 'Geciken ve yaklaşan', Icons.event_outlined, false),
  nakit('Nakit Akışı', 'Giren ve çıkan para', Icons.swap_vert, true),
  kdv('KDV Özeti', 'Bilgi amaçlı hazırlık', Icons.receipt_long_outlined, true),
  stok('Stok Değeri', 'Depodaki malın tutarı', Icons.inventory_2_outlined, false);

  const RaporTuru(this.baslik, this.aciklama, this.ikon, this.tarihli);
  final String baslik;
  final String aciklama;
  final IconData ikon;

  /// Seçilen tarih aralığına göre hesaplanır; diğerleri bugünkü durumdur
  final bool tarihli;

  (Color, Color) get renk => switch (this) {
        borc => (Renk.ana, Renk.anaAcik),
        vade => (Renk.sari, Renk.sariAcik),
        nakit => (Renk.mavi, Renk.maviAcik),
        kdv => (Renk.mor, Renk.morAcik),
        stok => (Renk.kirmizi, Renk.kirmiziAcik),
      };

  bool acik(Rol rol) => switch (this) {
        borc || vade => rol.paraGorur && rol.yapar(Yetki.rapor),
        _ => rol.yapar(Yetki.rapor),
      };
}

/// Ekranda ve PDF'te aynı görünen rapor
class RaporIcerigi {
  const RaporIcerigi({required this.ozet, required this.bolumler, this.not});

  /// Üstteki toplamlar: (etiket, değer)
  final List<(String, String)> ozet;
  final List<RaporBolumu> bolumler;
  final String? not;
}

class RaporBolumu {
  const RaporBolumu(this.baslik, this.satirlar, {this.bos = 'Kayıt yok'});
  final String baslik;
  final List<RaporSatiri> satirlar;
  final String bos;
}

class RaporSatiri {
  const RaporSatiri(this.sol, this.sag, {this.alt, this.yol, this.vurgu = false});
  final String sol;
  final String sag;
  final String? alt;

  /// Dokununca açılacak sayfa
  final String? yol;

  /// Dikkat gerektiren (geciken)
  final bool vurgu;
}

RaporIcerigi borcIcerigi(List<Cari> cariler) {
  RaporSatiri satir(Cari c) => RaporSatiri(c.ad, para(c.bakiye.abs()),
      alt: c.vadesiGecti ? 'geciken ${para(c.gecikenTutar)}' : c.telefon, yol: '/cari/${c.id}', vurgu: c.vadesiGecti);
  final alacak = cariler.where((c) => c.bakiye > .005).toList()..sort((a, b) => b.bakiye.compareTo(a.bakiye));
  final borc = cariler.where((c) => c.bakiye < -.005).toList()..sort((a, b) => a.bakiye.compareTo(b.bakiye));
  double t(List<Cari> l) => l.fold(0, (t, c) => t + c.bakiye.abs());
  return RaporIcerigi(
    ozet: [('Alacak', para(t(alacak))), ('Borç', para(t(borc))), ('Fark', para(t(alacak) - t(borc)))],
    bolumler: [
      RaporBolumu('Bize borçlu olanlar (${alacak.length})', alacak.map(satir).toList(), bos: 'Alacak yok'),
      RaporBolumu('Borçlu olduklarımız (${borc.length})', borc.map(satir).toList(), bos: 'Borç yok'),
    ],
  );
}

RaporIcerigi vadeIcerigi(List<VadeSatiri> vadeler, DateTime simdi) {
  final bugun = DateTime(simdi.year, simdi.month, simdi.day);
  final hafta = DateTime(bugun.year, bugun.month, bugun.day + 7);
  RaporSatiri satir(VadeSatiri v) => RaporSatiri(v.cariAd, '${v.alacak ? '+' : '−'}${para(v.tutar)}',
      alt: '${_gun.format(v.vade)} · ${v.alacak ? 'alınacak' : 'ödenecek'}', yol: '/cari/${v.cariId}', vurgu: v.vade.isBefore(bugun));
  final geciken = vadeler.where((v) => v.vade.isBefore(bugun)).toList();
  final yakin = vadeler.where((v) => !v.vade.isBefore(bugun) && !v.vade.isAfter(hafta)).toList();
  final sonra = vadeler.where((v) => v.vade.isAfter(hafta)).toList();
  double t(bool alacak) => vadeler.where((v) => v.alacak == alacak).fold(0, (t, v) => t + v.tutar);
  return RaporIcerigi(
    ozet: [('Alınacak', para(t(true))), ('Ödenecek', para(t(false))), ('Geciken', '${geciken.length} kayıt')],
    bolumler: [
      RaporBolumu('Geciken', geciken.map(satir).toList(), bos: 'Geciken yok'),
      RaporBolumu('7 gün içinde', yakin.map(satir).toList(), bos: 'Yaklaşan vade yok'),
      RaporBolumu('Daha sonra', sonra.map(satir).toList()),
    ],
    not: 'Ödemeler en eski borçtan düşülür; yalnızca açık kalan tutarlar listelenir.',
  );
}

RaporIcerigi nakitIcerigi(NakitAkisi n) {
  String yon(double g, double c) => [if (g > 0) '+${para(g)}', if (c > 0) '−${para(c)}'].join('  ');
  return RaporIcerigi(
    ozet: [('Giren', para(n.giris)), ('Çıkan', para(n.cikis)), ('Net', isaretliPara(n.giris - n.cikis))],
    bolumler: [
      RaporBolumu('Nereden, nereye', [for (final (ad, g, c) in n.turler) RaporSatiri(ad, yon(g, c))]),
      RaporBolumu('Yöntem', [
        for (final (y, g, c) in n.yontemler) RaporSatiri(KasaYontemi.values.byName(y).etiket, yon(g, c)),
      ]),
      RaporBolumu('Günlük', [
        for (final (gun, g, c) in n.gunler) RaporSatiri(_gun.format(gun), isaretliPara(g - c), alt: yon(g, c), vurgu: g < c),
      ]),
    ],
  );
}

RaporIcerigi kdvIcerigi(KdvOzeti k) {
  List<RaporSatiri> satirlar(double Function(KdvSatiri) matrah, double Function(KdvSatiri) kdv) => [
        for (final s in k.satirlar)
          if (matrah(s) != 0) RaporSatiri('%${sayiYaz(s.oran)}', para(kdv(s)), alt: 'matrah ${para(matrah(s))}'),
      ];
  return RaporIcerigi(
    ozet: [
      ('Hesaplanan', para(k.hesaplanan)),
      ('İndirilecek', para(k.indirilecek)),
      (k.fark >= 0 ? 'Ödenecek' : 'Devreden', para(k.fark.abs())),
    ],
    bolumler: [
      RaporBolumu('Satış KDV\'si (hesaplanan)', satirlar((s) => s.satisMatrah, (s) => s.satisKdv), bos: 'Ürünlü satış yok'),
      RaporBolumu('Alış KDV\'si (indirilecek)', satirlar((s) => s.alisMatrah, (s) => s.alisKdv), bos: 'Ürünlü alış yok'),
    ],
    not: 'Bilgi amaçlıdır, beyanname yerine geçmez. İadeler düşülmüştür; giderlerin KDV\'si ve önceki aydan devreden hesaba katılmaz.'
        '${k.urunsuzSatis != 0 ? ' Ürün seçilmeden girilen ${para(k.urunsuzSatis)} satış hesapta yok.' : ''}'
        '${k.urunsuzAlis != 0 ? ' Ürün seçilmeden girilen ${para(k.urunsuzAlis)} alış hesapta yok.' : ''}',
  );
}

RaporIcerigi stokIcerigi(List<StokSatiri> s) => RaporIcerigi(
      ozet: [('Toplam değer', para(s.fold<double>(0, (t, u) => t + u.deger))), ('Ürün', '${s.length}')],
      bolumler: [
        RaporBolumu('Ürünler', [
          for (final u in s)
            RaporSatiri(u.ad, para(u.deger),
                alt: '${miktar(u.miktar)} ${Birim.values.byName(u.birim).kisa} × ${para(u.alis)}', vurgu: u.miktar < 0),
        ], bos: 'Stokta ürün yok'),
      ],
      not: 'Alış fiyatıyla, KDV dahil. Eksi stok değere katılmaz.',
    );

class RaporDetayEkrani extends ConsumerStatefulWidget {
  const RaporDetayEkrani({super.key, required this.tur, this.aralik});
  final RaporTuru tur;
  final TarihAraligi? aralik;

  @override
  ConsumerState<RaporDetayEkrani> createState() => _RaporDetayEkraniState();
}

class _RaporDetayEkraniState extends ConsumerState<RaporDetayEkrani> {
  late TarihAraligi? _secilen = widget.aralik;

  TarihAraligi get _aralik {
    final s = DateTime.now();
    return _secilen ?? (DateTime(s.year, s.month), DateTime(s.year, s.month, s.day));
  }

  (AsyncValue<RaporIcerigi>, VoidCallback) _veri() => switch (widget.tur) {
        RaporTuru.borc => (ref.watch(cariListesiProvider).whenData(borcIcerigi), () => ref.invalidate(cariListesiProvider)),
        RaporTuru.vade => (
            ref.watch(vadelerProvider).whenData((v) => vadeIcerigi(v, DateTime.now())),
            () => ref.invalidate(vadelerProvider),
          ),
        RaporTuru.nakit => (ref.watch(nakitAkisiProvider(_aralik)).whenData(nakitIcerigi), () => ref.invalidate(nakitAkisiProvider)),
        RaporTuru.kdv => (ref.watch(kdvProvider(_aralik)).whenData(kdvIcerigi), () => ref.invalidate(kdvProvider)),
        RaporTuru.stok => (ref.watch(stokDegeriProvider).whenData(stokIcerigi), () => ref.invalidate(stokDegeriProvider)),
      };

  @override
  Widget build(BuildContext context) {
    final tur = widget.tur;
    final (veri, tekrar) = _veri();
    return Scaffold(
      appBar: AppBar(
        title: Text(tur.baslik),
        actions: [
          if (veri.value case final icerik?)
            PdfDugmesi(
              ipucu: 'PDF olarak paylaş',
              hazirla: () async {
                final simdi = DateTime.now();
                final pdf = await raporDetayPdf(
                  firmaAd: ref.read(profilProvider).value!.firmaAd,
                  baslik: tur.baslik,
                  altBaslik: tur.tarihli ? aralikYaz(_aralik) : '${pdfTarih(simdi)} itibarıyla',
                  icerik: icerik,
                  olusturma: simdi,
                );
                return (pdf, '${dosyaAdiParcasi(tur.baslik)}-${pdfTarih(simdi)}.pdf');
              },
            ),
        ],
      ),
      body: AsyncGorunum(
        deger: veri,
        tekrarDene: tekrar,
        veri: (icerik) => ListView(padding: const EdgeInsets.all(16), children: [
          if (tur.tarihli)
            Align(
              alignment: Alignment.centerLeft,
              child: TarihAraligiCipi(
                secili: _secilen,
                bosEtiket: 'Bu ay · tarih seç',
                onSecim: (a) => setState(() => _secilen = a),
              ),
            ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                for (final (ad, deger) in icerik.ozet)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Expanded(child: Text(ad, style: TextStyle(color: Renk.soluk))),
                      Text(deger, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ]),
                  ),
              ]),
            ),
          ),
          if (icerik.not != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(icerik.not!, style: TextStyle(color: Renk.soluk, fontSize: 12)),
            ),
          for (final b in icerik.bolumler) ...[
            const SizedBox(height: 20),
            Text(b.baslik, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (b.satirlar.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(b.bos, style: TextStyle(color: Renk.soluk))),
            for (final s in b.satirlar)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(s.sol, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: s.alt == null ? null : Text(s.alt!, style: TextStyle(color: s.vurgu ? Renk.kirmizi : Renk.soluk)),
                trailing: Text(s.sag, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: s.vurgu ? Renk.kirmizi : null)),
                onTap: s.yol == null ? null : () => context.push(s.yol!),
              ),
          ],
        ]),
      ),
    );
  }
}

Future<Uint8List> raporDetayPdf({
  required String firmaAd,
  required String baslik,
  required String altBaslik,
  required RaporIcerigi icerik,
  required DateTime olusturma,
}) =>
    pdfBelgesi(firmaAd: firmaAd, baslik: baslik, altBaslik: altBaslik, olusturma: olusturma, icerik: [
      for (final (ad, deger) in icerik.ozet)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Row(children: [
            pw.Expanded(child: pw.Text(ad)),
            pw.Text(deger, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          ]),
        ),
      if (icerik.not != null) pw.Text(icerik.not!, style: const pw.TextStyle(color: PdfRenk.soluk, fontSize: 8)),
      for (final b in icerik.bolumler)
        if (b.satirlar.isNotEmpty) ...[
          pdfBolum(b.baslik),
          pdfTablo(
            basliklar: const ['', 'Ayrıntı', 'Tutar'],
            saga: const {2},
            genislikler: const {0: pw.FlexColumnWidth(3), 1: pw.FlexColumnWidth(3), 2: pw.FlexColumnWidth(2)},
            satirlar: [for (final s in b.satirlar) [s.sol, s.alt ?? '', s.sag]],
          ),
        ],
    ]);

/// Rapor ekranının üstündeki kısayollar
class RaporKutulari extends StatelessWidget {
  const RaporKutulari({super.key, required this.rol, required this.aralik, required this.degerler});

  final Rol rol;
  final TarihAraligi aralik;

  /// Kutuda açıklama yerine yazılacak canlı değer
  final Map<RaporTuru, String> degerler;

  @override
  Widget build(BuildContext context) {
    final kutular = <Widget>[
      for (final t in RaporTuru.values)
        if (t.acik(rol))
          _Kutu(
            baslik: t.baslik,
            alt: degerler[t] ?? t.aciklama,
            ikon: t.ikon,
            renk: t.renk,
            onTap: () => context.push('/rapor/${t.name}', extra: t.tarihli ? aralik : null),
          ),
      if (rol.yapar(Yetki.personel))
        _Kutu(
          baslik: 'Personel ve Maaş',
          alt: 'Maaş, avans, kalan',
          ikon: Icons.badge_outlined,
          renk: (Renk.ana, Renk.anaAcik),
          onTap: () => context.push('/personel'),
        ),
    ];
    return LayoutBuilder(builder: (_, sinir) {
      final sutun = sinir.maxWidth >= 1000 ? 6 : (sinir.maxWidth >= 560 ? 3 : 2);
      final genislik = (sinir.maxWidth - (sutun - 1) * 10) / sutun;
      return Wrap(spacing: 10, runSpacing: 10, children: [for (final k in kutular) SizedBox(width: genislik, child: k)]);
    });
  }
}

class _Kutu extends StatelessWidget {
  const _Kutu({required this.baslik, required this.alt, required this.ikon, required this.renk, required this.onTap});
  final String baslik, alt;
  final IconData ikon;
  final (Color, Color) renk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        color: renk.$2,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(ikon, color: renk.$1),
              const SizedBox(height: 10),
              Text(baslik, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: Renk.yazi)),
              const SizedBox(height: 2),
              Text(alt, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Renk.yazi)),
            ]),
          ),
        ),
      );
}
