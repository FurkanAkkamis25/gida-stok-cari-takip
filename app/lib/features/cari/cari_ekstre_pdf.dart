import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import '../../core/format.dart';
import '../../shared/pdf_belge.dart';
import '../../shared/tarih_araligi.dart';
import '../kasa/kasa.dart';
import 'cari.dart';

class EkstreSatiri {
  const EkstreSatiri({required this.hareket, required this.bakiye});
  final CariHareketi hareket;

  /// Bu hareketten sonraki bakiye
  final double bakiye;
}

/// Eskiden yeniye yürüyen bakiye. İptal edilen hareketler bakiyeye girmediği için listelenmez.
/// [aralik] verilirse yalnızca o günler listelenir; önceki hareketler de devire eklenir.
/// Hareketlerin toplamı güncel bakiyeyi vermiyorsa aradaki fark devir olarak [devir]'de döner.
({double devir, List<EkstreSatiri> satirlar}) ekstreHesapla(
  double guncelBakiye,
  List<CariHareketi> hareketler, {
  TarihAraligi? aralik,
}) {
  final gecerli = hareketler.where((h) => !h.iptal).toList()..sort((a, b) => a.tarih.compareTo(b.tarih));
  var devir = guncelBakiye - gecerli.fold<double>(0, (t, h) => t + h.etki);
  if (aralik != null) {
    devir += gecerli.where((h) => h.tarih.isBefore(aralik.$1)).fold<double>(0, (t, h) => t + h.etki);
    gecerli.removeWhere((h) => !aralikta(h.tarih, aralik));
  }
  var bakiye = devir;
  return (
    devir: devir.abs() < .005 ? 0 : devir,
    satirlar: [
      for (final h in gecerli) EkstreSatiri(hareket: h, bakiye: bakiye += h.etki),
    ],
  );
}

/// B: cari bize borçlu, A: cari alacaklı
String _bakiyeYaz(double b) {
  final metin = para(b.abs());
  if (metin == para(0)) return metin;
  return '$metin ${b > 0 ? 'B' : 'A'}';
}

/// Cariye gönderilebilen hesap dökümü. Açıklamalar işletme içi not olabileceği için yazılmaz.
Future<Uint8List> ekstrePdf({
  required String firmaAd,
  required Cari cari,
  required List<CariHareketi> hareketler,
  required DateTime olusturma,
  TarihAraligi? aralik,
}) {
  final (:devir, :satirlar) = ekstreHesapla(cari.bakiye, hareketler, aralik: aralik);
  final b = cari.bakiye;
  final durum = para(b.abs()) == para(0)
      ? 'Hesap temiz'
      : b > 0
          ? 'Size ait borç'
          : 'Size ait alacak';

  return pdfBelgesi(
    firmaAd: firmaAd,
    baslik: 'Hesap Ekstresi',
    altBaslik: aralik == null ? '${pdfTarih(olusturma)} tarihi itibarıyla' : '${aralikYaz(aralik)} hareketleri',
    olusturma: olusturma,
    icerik: [
      pw.Container(
        padding: const pw.EdgeInsets.all(14),
        decoration: pw.BoxDecoration(color: PdfRenk.anaAcik, borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(cari.ad, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
              if (cari.telefon != null) pw.Text(cari.telefon!, style: const pw.TextStyle(color: PdfRenk.soluk)),
            ]),
          ),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text(aralik == null ? durum : '$durum (${pdfTarih(olusturma)})', style: const pw.TextStyle(color: PdfRenk.soluk)),
            pw.Text(para(b.abs()), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfRenk.ana)),
            if (cari.gecikenTutar > 0)
              pw.Text('Vadesi geçen: ${para(cari.gecikenTutar)}', style: pw.TextStyle(color: PdfRenk.kirmizi, fontWeight: pw.FontWeight.bold)),
          ]),
        ]),
      ),
      pdfBolum('Hareketler'),
      if (satirlar.isEmpty && devir == 0)
        pw.Text(aralik == null ? 'Henüz hareket yok' : 'Bu tarihlerde hareket yok', style: const pw.TextStyle(color: PdfRenk.soluk))
      else ...[
        pdfTablo(
          basliklar: const ['Tarih', 'İşlem', 'Borç', 'Alacak', 'Bakiye'],
          saga: const {2, 3, 4},
          genislikler: const {
            0: pw.FixedColumnWidth(62),
            1: pw.FlexColumnWidth(3),
            2: pw.FlexColumnWidth(1.6),
            3: pw.FlexColumnWidth(1.6),
            4: pw.FlexColumnWidth(1.9),
          },
          satirlar: [
            if (devir != 0) ['', 'Devir', '', '', _bakiyeYaz(devir)],
            for (final s in satirlar)
              [
                pdfTarih(s.hareket.tarih),
                s.hareket.baslik,
                s.hareket.etki > 0 ? para(s.hareket.etki) : '',
                s.hareket.etki < 0 ? para(-s.hareket.etki) : '',
                _bakiyeYaz(s.bakiye),
              ],
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Text('B: size ait borç, A: size ait alacak', style: const pw.TextStyle(color: PdfRenk.soluk, fontSize: 8)),
      ],
    ],
  );
}
