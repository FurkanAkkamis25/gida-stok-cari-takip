// Müşteriye verilecek boş Excel şablonlarını üretir: dart run tool/sablon_uret.dart
import 'dart:io';

import 'package:stok_cari/features/kurulum/aktarim.dart';
import 'package:stok_cari/features/kurulum/tablo_oku.dart';

void main() {
  for (final tur in AktarimTuru.values) {
    File('../docs/sablonlar/terazi-${tur.name}-sablon.xlsx').writeAsBytesSync(xlsxYaz(tur.sablon));
  }
}
