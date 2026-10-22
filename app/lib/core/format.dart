import 'package:intl/intl.dart';

// Türkiye'de alışılmış yazım: sembol sonda ("1.234,50 ₺")
final _para = NumberFormat('#,##0.00', 'tr_TR');
final _paraKisa = NumberFormat('#,##0', 'tr_TR');

/// 1234.5 -> "1.234,50 ₺"
String para(num tutar) => '${_para.format(tutar)} ₺';

/// Özet ekranları için kuruşsuz: 12450 -> "12.450 ₺"
String paraKisa(num tutar) => '${_paraKisa.format(tutar)} ₺';
