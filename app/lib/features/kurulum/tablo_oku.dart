import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Okunamayan dosya için kullanıcıya gösterilecek mesaj
class TabloHatasi implements Exception {
  const TabloHatasi(this.mesaj);
  final String mesaj;
}

/// Excel (.xlsx) veya CSV dosyasını satır ve hücrelere ayırır; boş satırlar atılır.
List<List<String>> dosyaOku(String ad, Uint8List veri) {
  // Uzantı yanlış olabilir: xlsx aslında zip'tir ve "PK" ile başlar
  if (veri.length > 1 && veri[0] == 0x50 && veri[1] == 0x4B) return xlsxOku(veri);
  if (veri.length > 1 && veri[0] == 0xD0 && veri[1] == 0xCF) {
    throw const TabloHatasi('Bu eski bir Excel dosyası (.xls). Excel\'de "Farklı kaydet" ile .xlsx olarak kaydedip yeniden deneyin.');
  }
  return metinOku(_metneCevir(veri));
}

String _metneCevir(Uint8List veri) {
  try {
    final s = utf8.decode(veri);
    return s.startsWith('﻿') ? s.substring(1) : s;
  } on FormatException {
    // Türkçe Excel'in "CSV" kaydı Windows-1254'tür; latin1'den farkı bu altı harftir
    const farklar = {0xD0: 'Ğ', 0xDD: 'İ', 0xDE: 'Ş', 0xF0: 'ğ', 0xFD: 'ı', 0xFE: 'ş', 0x80: '€'};
    return [for (final b in veri) farklar[b] ?? String.fromCharCode(b)].join();
  }
}

/// CSV metni veya Excel'den kopyalanıp yapıştırılan (sekme ayraçlı) hücreler
List<List<String>> metinOku(String metin) {
  final s = metin.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final ilkSatir = s.split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
  final ayrac = ilkSatir.contains('\t') ? '\t' : (ilkSatir.contains(';') ? ';' : ',');

  final satirlar = <List<String>>[];
  var satir = <String>[];
  final hucre = StringBuffer();
  var tirnakta = false;
  void hucreBitir() {
    satir.add(hucre.toString().trim());
    hucre.clear();
  }

  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (tirnakta) {
      if (c != '"') {
        hucre.write(c);
      } else if (i + 1 < s.length && s[i + 1] == '"') {
        hucre.write('"');
        i++;
      } else {
        tirnakta = false;
      }
    } else if (c == '"' && hucre.isEmpty) {
      tirnakta = true;
    } else if (c == ayrac) {
      hucreBitir();
    } else if (c == '\n') {
      hucreBitir();
      satirlar.add(satir);
      satir = [];
    } else {
      hucre.write(c);
    }
  }
  hucreBitir();
  satirlar.add(satir);
  return satirlar.where((r) => r.any((h) => h.isNotEmpty)).toList();
}

/// Excel çalışma kitabının ilk sayfası
List<List<String>> xlsxOku(Uint8List veri) {
  try {
    final arsiv = ZipDecoder().decodeBytes(veri);
    XmlDocument? belge(String yol) {
      final d = arsiv.findFile(yol);
      return d == null ? null : XmlDocument.parse(utf8.decode(d.content as List<int>));
    }

    Iterable<XmlElement> hepsi(XmlNode n, String ad) =>
        n.descendants.whereType<XmlElement>().where((e) => e.name.local == ad);
    // Zengin metinde okunuş (rPh) bölümü hücrenin parçası değildir
    String metni(XmlElement e) => hepsi(e, 't')
        .where((t) => !t.ancestors.whereType<XmlElement>().any((a) => a.name.local == 'rPh'))
        .map((t) => t.innerText)
        .join();

    final ortakBelge = belge('xl/sharedStrings.xml');
    final ortak = ortakBelge == null ? const <String>[] : hepsi(ortakBelge, 'si').map(metni).toList();

    var yol = 'xl/worksheets/sheet1.xml';
    final kitap = belge('xl/workbook.xml');
    final baglar = belge('xl/_rels/workbook.xml.rels');
    if (kitap != null && baglar != null) {
      final ilk = hepsi(kitap, 'sheet').firstOrNull;
      final bagId = ilk?.attributes.where((a) => a.name.local == 'id').firstOrNull?.value;
      final hedef = hepsi(baglar, 'Relationship').where((r) => r.getAttribute('Id') == bagId).firstOrNull?.getAttribute('Target');
      if (hedef != null) yol = hedef.startsWith('/') ? hedef.substring(1) : 'xl/$hedef';
    }
    final sayfa = belge(yol);
    if (sayfa == null) throw const TabloHatasi('Dosyada sayfa bulunamadı.');

    final satirlar = <List<String>>[];
    for (final r in hepsi(sayfa, 'row')) {
      final satir = <String>[];
      for (final c in r.childElements.where((e) => e.name.local == 'c')) {
        final sutun = _sutunNo(c.getAttribute('r')) ?? satir.length;
        while (satir.length < sutun) {
          satir.add('');
        }
        final v = c.childElements.where((e) => e.name.local == 'v').firstOrNull?.innerText ?? '';
        satir.add(switch (c.getAttribute('t')) {
          's' => ortak[int.parse(v)],
          'inlineStr' => metni(c),
          'str' => v,
          'b' => v == '1' ? 'evet' : 'hayır',
          'e' => '',
          _ => _sayiMetni(v),
        }.trim());
      }
      if (satir.any((h) => h.isNotEmpty)) satirlar.add(satir);
    }
    return satirlar;
  } on TabloHatasi {
    rethrow;
  } catch (_) {
    throw const TabloHatasi('Excel dosyası okunamadı. Dosya şifreli veya bozuk olabilir.');
  }
}

/// "AB12" -> 27
int? _sutunNo(String? adres) {
  if (adres == null) return null;
  var n = 0;
  for (final h in adres.codeUnits) {
    if (h < 65 || h > 90) break;
    n = n * 26 + h - 64;
  }
  return n == 0 ? null : n - 1;
}

/// Excel sayıyı "1.25" ya da "8.69E+12" diye saklar; Türkçe yazıma çevrilir ki
/// nokta binlik ayraç sanılmasın.
String _sayiMetni(String v) {
  final d = double.tryParse(v);
  if (d == null) return v;
  if (d == d.roundToDouble() && d.abs() < 1e15) return d.toInt().toString();
  return double.parse(d.toStringAsFixed(6)).toString().replaceAll('.', ',');
}

/// Tek sayfalık basit bir Excel dosyası (şablon için); hücrelerin hepsi metindir
Uint8List xlsxYaz(List<List<String>> satirlar) {
  String kacis(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
  final govde = StringBuffer();
  for (final (i, satir) in satirlar.indexed) {
    govde.write('<row r="${i + 1}">');
    for (final (j, h) in satir.indexed) {
      govde.write('<c r="${String.fromCharCode(65 + j)}${i + 1}" t="inlineStr" s="1"><is><t>${kacis(h)}</t></is></c>');
    }
    govde.write('</row>');
  }
  const bas = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  const ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const bag = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const tur = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final dosyalar = {
    '[Content_Types].xml': '$bas<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="$tur.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="$tur.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="$tur.styles+xml"/></Types>',
    '_rels/.rels': '$bas<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$bag/officeDocument" Target="xl/workbook.xml"/></Relationships>',
    'xl/workbook.xml': '$bas<workbook xmlns="$ns" xmlns:r="$bag"><sheets><sheet name="Liste" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '$bas<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$bag/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="$bag/styles" Target="styles.xml"/></Relationships>',
    // 1 numaralı biçim "Metin": Excel barkodu 8,69E+12 yapmasın, tarihi değiştirmesin
    'xl/styles.xml': '$bas<styleSheet xmlns="$ns"><fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
        '<borders count="1"><border/></borders><cellStyleXfs count="1"><xf/></cellStyleXfs>'
        '<cellXfs count="2"><xf numFmtId="0"/><xf numFmtId="49" applyNumberFormat="1"/></cellXfs></styleSheet>',
    'xl/worksheets/sheet1.xml': '$bas<worksheet xmlns="$ns"><cols><col min="1" max="${satirlar.first.length}" width="20" style="1" customWidth="1"/></cols>'
        '<sheetData>$govde</sheetData></worksheet>',
  };
  final arsiv = Archive();
  dosyalar.forEach((ad, icerik) {
    final b = utf8.encode(icerik);
    arsiv.addFile(ArchiveFile(ad, b.length, b));
  });
  return Uint8List.fromList(ZipEncoder().encode(arsiv));
}
