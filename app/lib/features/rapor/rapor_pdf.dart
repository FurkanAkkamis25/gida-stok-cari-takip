import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import '../../core/format.dart';
import '../../shared/pdf_belge.dart';
import 'rapor.dart';

/// Rapor ekranındaki dönem özetinin PDF hali. Maliyet ve kâr içerir: yalnızca yönetici alır.
Future<Uint8List> raporPdf({
  required String firmaAd,
  required (DateTime, DateTime) aralik,
  required (DateTime, DateTime) oncekiAralik,
  required RaporOzeti r,
  required RaporOzeti onceki,
  required DateTime olusturma,
}) {
  pw.Widget satir(String ad, String tutar, {bool kalin = false}) {
    final stil = pw.TextStyle(fontWeight: kalin ? pw.FontWeight.bold : pw.FontWeight.normal);
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: PdfRenk.cizgi, width: .5)),
      ),
      child: pw.Row(
        children: [
          pw.Expanded(child: pw.Text(ad, style: stil)),
          pw.Text(tutar, style: stil),
        ],
      ),
    );
  }

  // Başlık tablosundan ayrı sayfada kalmasın: Column sayfaya bölünür, Stack bölünmez
  pw.Widget blok(List<pw.Widget> parcalar) => pw.Stack(children: [
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: parcalar),
      ]);

  List<String> karsilastirma(String ad, double simdi, double oncekiDeger) {
    final yuzde = degisim(simdi, oncekiDeger);
    return [ad, para(simdi), para(oncekiDeger), yuzde == null ? '—' : degisimYaz(yuzde.round())];
  }

  return pdfBelgesi(
    firmaAd: firmaAd,
    baslik: 'Dönem Raporu',
    altBaslik: '${pdfTarih(aralik.$1)} – ${pdfTarih(aralik.$2)}',
    olusturma: olusturma,
    icerik: [
      pw.Container(
        padding: const pw.EdgeInsets.all(14),
        decoration: pw.BoxDecoration(color: PdfRenk.anaAcik, borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text('Tahmini net kâr', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            ),
            pw.Text(
              para(r.tahminiKar),
              style: pw.TextStyle(
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
                color: r.tahminiKar < 0 ? PdfRenk.kirmizi : PdfRenk.ana,
              ),
            ),
          ],
        ),
      ),
      pdfBolum('Kâr hesabı'),
      satir('Satış (KDV hariç)', para(r.satisNet)),
      satir('Satılan malın maliyeti', dusulenPara(r.maliyet)),
      if (r.kullanim != 0)
        satir('Kullanılan malzeme${r.malzemeOrani == null ? '' : ' (satışa oranı ${r.malzemeOrani})'}', dusulenPara(r.kullanim)),
      satir('Brüt kâr', para(r.brutKar), kalin: true),
      satir('Giderler', dusulenPara(r.gider)),
      satir('Tahmini net kâr', para(r.tahminiKar), kalin: true),
      pw.SizedBox(height: 6),
      pw.Text(
        '${r.satisSayisi} satış, toplam ${para(r.satisToplam)} (KDV dahil).'
        '${r.urunsuzSatis > 0 ? ' Ürün seçilmeden girilen ${para(r.urunsuzSatis)} satışın maliyeti bilinmediği için kâra katılmadı.' : ''}',
        style: const pw.TextStyle(color: PdfRenk.soluk, fontSize: 9),
      ),
      pdfBolum('Nakit ve stok'),
      satir('Nakit giriş (tahsilatlar)', para(r.nakitGiris)),
      satir('Nakit çıkış (ödemeler ve giderler)', para(r.nakitCikis)),
      satir('Fire (${miktar(r.fireMiktar)} birim)', para(r.fireTutar)),
      satir('Stok değeri (rapor alındığı an, alış fiyatıyla)', para(r.stokDegeri)),
      pdfBolum('Önceki dönemle karşılaştırma (${pdfTarih(oncekiAralik.$1)} – ${pdfTarih(oncekiAralik.$2)})'),
      if (!karsilastirilabilir(r.ilkTarih, oncekiAralik.$1))
        pw.Text(karsilastirmaYok, style: const pw.TextStyle(color: PdfRenk.soluk, fontSize: 9))
      else
        pdfTablo(
          basliklar: const ['', 'Bu dönem', 'Önceki dönem', 'Değişim'],
          saga: const {1, 2, 3},
          genislikler: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(2),
            2: pw.FlexColumnWidth(2),
            3: pw.FlexColumnWidth(1.2),
          },
          satirlar: [
            karsilastirma('Satış', r.satisToplam, onceki.satisToplam),
            karsilastirma('Tahsilat', r.nakitGiris, onceki.nakitGiris),
            karsilastirma('Gider', r.gider, onceki.gider),
            karsilastirma('Fire', r.fireTutar, onceki.fireTutar),
            karsilastirma('Tahmini kâr', r.tahminiKar, onceki.tahminiKar),
          ],
        ),
      if (r.enCokSatanlar.isNotEmpty)
        blok([
          pdfBolum('En çok satanlar'),
          pdfTablo(
            basliklar: const ['Ürün', 'Miktar', 'Satış', 'Kâr'],
            saga: const {1, 2, 3},
            genislikler: const {
              0: pw.FlexColumnWidth(4),
              1: pw.FlexColumnWidth(1.2),
              2: pw.FlexColumnWidth(2),
              3: pw.FlexColumnWidth(2),
            },
            satirlar: [
              for (final u in r.enCokSatanlar) [u.ad, miktar(u.miktar), para(u.tutar), u.kar == null ? '—' : para(u.kar!)],
            ],
          ),
        ]),
      if (r.giderTurleri.isNotEmpty)
        blok([
          pdfBolum('Giderler'),
          pdfTablo(
            basliklar: const ['Tür', 'Tutar'],
            saga: const {1},
            genislikler: const {0: pw.FlexColumnWidth(4), 1: pw.FlexColumnWidth(2)},
            satirlar: [
              for (final (ad, tutar) in r.giderTurleri) [ad, para(tutar)],
            ],
          ),
        ]),
    ],
  );
}
