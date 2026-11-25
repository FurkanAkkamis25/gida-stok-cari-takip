/// Bir barkod okutulduğunda hangi ürünün ne kadar ekleneceği.
class BarkodSonucu {
  const BarkodSonucu(this.urunId, this.miktar);
  final String urunId;
  final double miktar;
}

/// Okutulan barkodu çözer.
///
/// [harita]: firmadaki barkod -> (ürün id, çarpan). Koli barkodu okutulunca çarpan kadar
/// (ör. 12 adet) eklenir.
///
/// Terazi barkodu: Tartılı ürün etiketleri 13 haneli olup 27, 28 veya 29 ile başlar:
/// `2 7 | P P P P P | A A A A A | K` -> ilk 7 hane ürün kodu, sonraki 5 hane gram, son hane
/// kontrol. Ürüne ilk 7 haneyi (ör. "2700012") barkod olarak tanımlamak yeterlidir;
/// okutulan etiketteki ağırlık kg olarak eklenir.
BarkodSonucu? barkodCoz(String okunan, Map<String, (String, double)> harita) {
  final barkod = okunan.trim();
  final tam = harita[barkod];
  if (tam != null) return BarkodSonucu(tam.$1, tam.$2);

  if (RegExp(r'^2[789]\d{11}$').hasMatch(barkod)) {
    final urun = harita[barkod.substring(0, 7)];
    final gram = int.parse(barkod.substring(7, 12));
    if (urun != null && gram > 0) return BarkodSonucu(urun.$1, gram / 1000);
  }
  return null;
}

/// Eksik ya da hatalı okunmuş / yazılmış barkod için
const barkodBulunamadi = 'Barkod bulunamadı. Tekrar okutun veya numarayı elle yazın.';

/// Market barkodlarının (EAN-8, UPC, EAN-13) son hanesi kontrol rakamıdır; tutmuyorsa
/// numara eksik veya hatalıdır. Diğer uzunluklar işletmenin kendi barkodu olabilir.
bool barkodGecerli(String kod) {
  final s = kod.trim();
  if (s.isEmpty || s.runes.any((r) => r < 32)) return false;
  if (!RegExp(r'^(\d{8}|\d{12}|\d{13})$').hasMatch(s)) return true;
  var toplam = 0;
  for (var i = 0; i < s.length - 1; i++) {
    final agirlik = (s.length - 1 - i).isOdd ? 3 : 1;
    toplam += int.parse(s[i]) * agirlik;
  }
  return (10 - toplam % 10) % 10 == int.parse(s[s.length - 1]);
}
