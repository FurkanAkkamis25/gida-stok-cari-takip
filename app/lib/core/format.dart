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
  } else if (RegExp(r'^[1-9]\d{0,2}(\.\d{3})+$').hasMatch(s)) {
    // Virgülsüz ve noktadan sonra hep üçlü gruplar: "1.500", "12.345.678" -> binlik ayırıcı.
    // "0.250" binlik olamaz; ondalıktır.
    s = s.replaceAll('.', '');
  }
  return double.tryParse(s);
}

/// Miktar alanı için. Tartılı üründe (kg, lt) tek nokta ondalıktır: "1.250" -> 1,25 kg.
/// Adetli üründe para ile aynı okunur: "1.500" -> 1500 adet.
double? miktarOku(String metin, {required bool tartili}) {
  final s = metin.trim().replaceAll(' ', '');
  if (tartili && !s.contains(',') && '.'.allMatches(s).length == 1) return double.tryParse(s);
  return sayiOku(s);
}

/// Türkçe alfabe sırası: "Çelik" C'den sonra, D'den önce gelir
int turkceKarsilastir(String a, String b) {
  const harfler = 'abcçdefgğhıijklmnoöpqrsştuüvwxyz';
  // Dart'ın toLowerCase'i I ve İ'yi Türkçe çevirmez
  String kucuk(String s) => s.trim().replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
  int deger(String h) {
    final i = harfler.indexOf(h);
    return i < 0 ? h.codeUnitAt(0) - 1000 : i; // rakam ve işaretler harflerden önce
  }

  final x = kucuk(a), y = kucuk(b);
  for (var i = 0; i < x.length && i < y.length; i++) {
    final f = deger(x[i]).compareTo(deger(y[i]));
    if (f != 0) return f;
  }
  return x.length.compareTo(y.length);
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
