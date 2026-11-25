import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/format.dart';
import '../core/hata.dart';
import 'async_gorunum.dart';

/// Telefonun paylaşım menüsünü açar (WhatsApp, e-posta, yazdır); testlerde değiştirilir.
final pdfPaylasProvider = Provider<Future<void> Function(Uint8List veri, String dosyaAdi)>(
  (ref) => (veri, dosyaAdi) => Printing.sharePdf(bytes: veri, filename: dosyaAdi),
);

abstract final class PdfRenk {
  static const ana = PdfColor.fromInt(0xFF0E6B52);
  static const anaAcik = PdfColor.fromInt(0xFFE1F1EB);
  static const kirmizi = PdfColor.fromInt(0xFFC4321F);
  static const cizgi = PdfColor.fromInt(0xFFE4E6E0);
  static const soluk = PdfColor.fromInt(0xFF6B726C);
  static const yazi = PdfColor.fromInt(0xFF1B211D);
}

final _pdfTarih = DateFormat('dd.MM.yyyy');
final _pdfTarihSaat = DateFormat('dd.MM.yyyy HH:mm');

String pdfTarih(DateTime t) => _pdfTarih.format(t);

/// "Ahmet Yılmaz" -> "ahmet-yilmaz" (dosya adında Türkçe karakter ve boşluk sorun çıkarır)
String dosyaAdiParcasi(String metin) {
  final sade = metinSade(metin).replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return sade.isEmpty ? 'kayit' : sade;
}

/// Firma başlığı ve sayfa numarası olan A4 belge. Türkçe karakter ve ₺ için yazı tipi gömülür.
Future<Uint8List> pdfBelgesi({
  required String firmaAd,
  required String baslik,
  required String altBaslik,
  required DateTime olusturma,
  required List<pw.Widget> icerik,
}) async {
  Future<pw.Font> yaziTipi(int kalinlik) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/Manrope-$kalinlik.ttf'));
  final belge = pw.Document(title: '$firmaAd - $baslik', author: firmaAd);
  belge.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      theme: pw.ThemeData.withFont(base: await yaziTipi(400), bold: await yaziTipi(700))
          .copyWith(defaultTextStyle: const pw.TextStyle(fontSize: 10, color: PdfRenk.yazi)),
      header: (ctx) => ctx.pageNumber > 1
          ? pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 10),
              child: pw.Text('$firmaAd · $baslik', style: const pw.TextStyle(color: PdfRenk.soluk, fontSize: 9)),
            )
          : pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 16),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(firmaAd, style: pw.TextStyle(color: PdfRenk.ana, fontSize: 12, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 4),
                pw.Text(baslik, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 2),
                pw.Text(altBaslik, style: const pw.TextStyle(color: PdfRenk.soluk)),
                pw.SizedBox(height: 8),
                pw.Divider(color: PdfRenk.ana, thickness: 1.5, height: 1.5),
              ]),
            ),
      footer: (ctx) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Oluşturulma: ${_pdfTarihSaat.format(olusturma)}', style: const pw.TextStyle(color: PdfRenk.soluk, fontSize: 8)),
        pw.Text('Sayfa ${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(color: PdfRenk.soluk, fontSize: 8)),
      ]),
      build: (_) => icerik,
    ),
  );
  return belge.save();
}

/// Bölüm başlığı
pw.Widget pdfBolum(String baslik) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(baslik, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
    );

/// Başlığı sayfa geçişlerinde yinelenen tablo; [saga] sıradaki sütunlar sağa yaslanır
pw.Widget pdfTablo({
  required List<String> basliklar,
  required List<List<String>> satirlar,
  required Map<int, pw.TableColumnWidth> genislikler,
  Set<int> saga = const {},
}) =>
    pw.TableHelper.fromTextArray(
      headers: basliklar,
      data: satirlar,
      columnWidths: genislikler,
      border: null,
      headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfRenk.ana),
      headerDecoration: const pw.BoxDecoration(color: PdfRenk.anaAcik),
      cellStyle: const pw.TextStyle(fontSize: 9),
      rowDecoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfRenk.cizgi, width: .5))),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      headerAlignments: {for (var i = 0; i < basliklar.length; i++) i: saga.contains(i) ? pw.Alignment.centerRight : pw.Alignment.centerLeft},
      cellAlignments: {for (var i = 0; i < basliklar.length; i++) i: saga.contains(i) ? pw.Alignment.centerRight : pw.Alignment.centerLeft},
    );

/// Belgeyi hazırlayıp paylaşım menüsünü açan düğme; hazırlanırken dönen simge gösterir.
class PdfDugmesi extends ConsumerStatefulWidget {
  const PdfDugmesi({super.key, required this.ipucu, required this.hazirla});

  final String ipucu;

  /// PDF verisi ve dosya adı
  final Future<(Uint8List, String)> Function() hazirla;

  @override
  ConsumerState<PdfDugmesi> createState() => _PdfDugmesiState();
}

class _PdfDugmesiState extends ConsumerState<PdfDugmesi> {
  bool _hazirlaniyor = false;

  Future<void> _calistir() async {
    setState(() => _hazirlaniyor = true);
    try {
      final (veri, ad) = await widget.hazirla();
      await ref.read(pdfPaylasProvider)(veri, ad);
    } catch (e) {
      if (mounted) bildir(context, hataMesaji(e), hata: true);
    } finally {
      if (mounted) setState(() => _hazirlaniyor = false);
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: widget.ipucu,
        onPressed: _hazirlaniyor ? null : _calistir,
        icon: _hazirlaniyor
            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.picture_as_pdf_outlined),
      );
}
