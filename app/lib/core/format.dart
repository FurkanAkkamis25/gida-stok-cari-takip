import 'package:intl/intl.dart';

// Türkiye'de alışılmış yazım: sembol sonda ("1.234,50 ₺")
final _para = NumberFormat('#,##0.00', 'tr_TR');
final _paraKisa = NumberFormat('#,##0', 'tr_TR');
final _miktar = NumberFormat('#,##0.###', 'tr_TR');
final _sade = NumberFormat('0.###', 'tr_TR');

/// 1234.5 -> "1.234,50 ₺"
String para(num tutar) => '${_para.format(tutar.abs() < .005 ? 0 : tutar)} ₺';

/// Özet ekranları için kuruşsuz: 12450 -> "12.450 ₺"
String paraKisa(num tutar) => '${_paraKisa.format(tutar.abs() < .5 ? 0 : tutar)} ₺';

/// Toplamdan düşülen tutar: 12.5 -> "− 12,50 ₺", 0 -> "0,00 ₺".
/// Negatif tutar (ör. dönemdeki iade satıştan fazlaysa) düşülmez, eklenir: -12.5 -> "+ 12,50 ₺"
String dusulenPara(num tutar) {
  final metin = para(tutar.abs());
  if (metin == para(0)) return metin;
  return '${tutar > 0 ? '−' : '+'} $metin';
}

/// Hareketin yönüyle: 12.5 -> "+12,50 ₺", -12.5 -> "−12,50 ₺", 0 -> "0,00 ₺"
String isaretliPara(num tutar) {
  final metin = para(tutar.abs());
  if (metin == para(0)) return metin;
  return '${tutar > 0 ? '+' : '−'}$metin';
}

/// Değişim yüzdesi, Türkçe yazımla: 20 -> "+%20", -50 -> "-%50", 0 -> "%0"
String degisimYaz(int yuzde) => switch (yuzde) {
  > 0 => '+%$yuzde',
  < 0 => '-%${-yuzde}',
  _ => '%0',
};

/// Stok miktarı: 1250.5 -> "1.250,5"
String miktar(num deger) => _miktar.format(deger.abs() < .0005 ? 0 : deger);

/// Form alanına yazılacak hali, binlik ayraçsız: 12.5 -> "12,5"
String sayiYaz(num? deger) => deger == null ? '' : _sade.format(deger);

/// Kullanıcının girdiği sayıyı okur: "1.234,50", "1234,5", "1.500" (bin beş yüz) ve "1234.5" kabul edilir.
/// Boş veya geçersizse null.
double? sayiOku(String metin) {
  var s = metin.trim().replaceAll(' ', '').replaceAll('₺', '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    // Türk biçimi: nokta binlik, virgül ondalık
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
    // Virgülsüz ve noktadan sonra hep üçlü gruplar: "1.500", "12.345.678" -> binlik ayırıcı
    s = s.replaceAll('.', '');
  }
  return double.tryParse(s);
}

/// Aramada Türkçe karakter ve büyük/küçük harf farkını yok sayar:
/// "GÜNLÜK Süt" -> "gunluk sut" (veritabanındaki metin_normalize ile aynı mantık)
String metinSade(String s) => s
    .toLowerCase()
    .replaceAll('i̇', 'i')
    .replaceAll('ı', 'i')
    .replaceAll('ç', 'c')
    .replaceAll('ğ', 'g')
    .replaceAll('ö', 'o')
    .replaceAll('ş', 's')
    .replaceAll('ü', 'u')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
