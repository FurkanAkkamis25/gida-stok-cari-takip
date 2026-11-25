import '../../core/format.dart';
import '../cari/cari.dart';
import '../urun/urun.dart';

enum AktarimTuru {
  urun('Ürün ve stok aktarımı', [
    Alan.ad, Alan.barkod, Alan.kategori, Alan.birim, Alan.kdv, Alan.alis, Alan.satis, Alan.stok, Alan.skt, Alan.lot, Alan.kritik, Alan.urunTuru,
  ]),
  cari('Müşteri ve tedarikçi aktarımı', [Alan.ad, Alan.tip, Alan.telefon, Alan.bakiye, Alan.vade, Alan.vergiNo, Alan.adres]);

  const AktarimTuru(this.baslik, this.alanlar);
  final String baslik;
  final List<Alan> alanlar;

  List<List<String>> get sablon => switch (this) {
        urun => const [
            ['Ürün Adı', 'Barkod', 'Kategori', 'Birim', 'KDV', 'Alış Fiyatı', 'Satış Fiyatı', 'Stok', 'SKT', 'Parti No', 'Kritik Stok', 'Ürün Türü'],
            ['ÖRNEK Süt 1 L (silin)', '8690000000028', 'Süt Ürünleri', 'adet', '1', '30', '40', '24', '31.12.2027', '', '10', 'al-sat'],
            ['ÖRNEK Peynir (silin)', '', 'Şarküteri', 'kg', '1', '180', '260', '5,5', '', '', '2', ''],
            ['ÖRNEK Un (silin)', '', 'Malzeme', 'kg', '1', '25', '', '50', '', '', '10', 'malzeme'],
            ['ÖRNEK Pasta (silin)', '', 'Pasta', 'adet', '10', '', '600', '', '', '', '', 'üretim'],
          ],
        cari => const [
            ['Ad', 'Tür', 'Telefon', 'Bakiye', 'Vade Günü', 'Vergi No', 'Adres'],
            ['ÖRNEK Ahmet Yılmaz (silin)', 'müşteri', '0555 333 33 33', '1500', '15', '', ''],
            ['ÖRNEK Toptancı (silin)', 'tedarikçi', '0555 111 11 11', '8000', '30', '', ''],
          ],
      };
}

/// Aktarılabilen alanlar ve başka programların kullandığı başlık adları (metinSade ile yazılmış)
enum Alan {
  ad('Ad', ['ad', 'adi', 'urun adi', 'urun', 'stok adi', 'malzeme adi', 'mal adi', 'urun ismi', 'isim', 'aciklama', 'unvan', 'cari adi', 'cari unvan', 'cari unvani', 'musteri', 'musteri adi', 'ad soyad', 'adi soyadi', 'firma', 'firma adi', 'tedarikci adi', 'cari']),
  barkod('Barkod', ['barkod', 'barkod no', 'barkodu', 'barcode', 'ean', 'ean13', 'barkod numarasi']),
  kategori('Kategori', ['kategori', 'grup', 'urun grubu', 'stok grubu', 'reyon', 'kategori adi']),
  birim('Birim', ['birim', 'olcu birimi', 'birimi']),
  kdv('KDV oranı', ['kdv', 'kdv orani', 'kdv %', 'vergi orani', 'satis kdv']),
  alis('Alış fiyatı', ['alis', 'alis fiyati', 'alis fiyat', 'maliyet', 'alis tutari', 'geliş fiyatı', 'gelis fiyati']),
  satis('Satış fiyatı', ['satis', 'satis fiyati', 'satis fiyat', 'fiyat', 'perakende', 'perakende fiyati', 'satis fiyati 1', 'fiyati']),
  stok('Stok', ['stok', 'miktar', 'stok miktari', 'mevcut', 'mevcut stok', 'kalan', 'bakiye miktar', 'eldeki miktar']),
  skt('Son kullanma tarihi', ['skt', 'son kullanma tarihi', 'son kullanma', 'miad', 'tett', 'son tuketim tarihi']),
  lot('Parti no', ['lot', 'lot no', 'parti', 'parti no']),
  kritik('Kritik stok', ['kritik stok', 'kritik', 'min stok', 'minimum stok', 'asgari stok', 'kritik seviye']),
  urunTuru('Ürün türü', ['urun turu', 'turu', 'tur', 'tip']),
  tip('Tür', ['tur', 'turu', 'tip', 'tipi', 'cari tipi', 'cari turu', 'hesap turu']),
  telefon('Telefon', ['telefon', 'tel', 'gsm', 'cep', 'cep telefonu', 'telefon no', 'cep tel']),
  bakiye('Bakiye', ['bakiye', 'borc', 'alacak', 'kalan borc', 'veresiye', 'devir', 'acilis bakiyesi', 'tutar', 'borc bakiye']),
  vade('Vade günü', ['vade', 'vade gunu', 'vade gun']),
  vergiNo('Vergi no', ['vergi no', 'vkn', 'tckn', 'vergi numarasi', 'vkn tckn']),
  adres('Adres', ['adres', 'adresi']);

  const Alan(this.etiket, this.basliklar);
  final String etiket;
  final List<String> basliklar;
}

/// Başlık satırı ve hangi alanın kaçıncı sütunda olduğu
typedef Esleme = ({int baslikSatiri, Map<Alan, int> sutunlar});

String _baslikSade(String s) => metinSade(s).replaceAll(RegExp(r'[^a-z0-9% ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Başlık ilk satırda olmayabilir (üstte rapor adı bulunur); ilk 10 satırdan en çok alanı tanınan seçilir.
Esleme basliklariTani(List<List<String>> tablo, AktarimTuru tur) {
  Esleme enIyi = (baslikSatiri: 0, sutunlar: {});
  for (var i = 0; i < tablo.length && i < 10; i++) {
    final sutunlar = <Alan, int>{};
    for (final alan in tur.alanlar) {
      // Listede önde yazan başlık adı daha kesindir
      for (final b in alan.basliklar) {
        final j = tablo[i].indexWhere((h) => _baslikSade(h) == b);
        if (j >= 0 && !sutunlar.containsValue(j)) {
          sutunlar[alan] = j;
          break;
        }
      }
    }
    if (sutunlar.length > enIyi.sutunlar.length) enIyi = (baslikSatiri: i, sutunlar: sutunlar);
  }
  return enIyi;
}

/// Veritabanına gönderilecek kayıtlar ve aktarılamayan satırların nedenleri
class AktarimSonucu {
  AktarimSonucu(this.kayitlar, this.hatalar);
  final List<Map<String, Object?>> kayitlar;

  /// "5. satır: satış fiyatı okunamadı"
  final List<String> hatalar;
}

final _bos = RegExp(r'^\s*$');

AktarimSonucu urunleriHazirla(List<List<String>> tablo, Esleme e) {
  final hatalar = <String>[];
  final gruplar = <String, Map<String, Object?>>{};
  final adaGore = <String, String>{}; // ad -> grup anahtarı (barkodsuz tekrar satırı için)

  for (var i = e.baslikSatiri + 1; i < tablo.length; i++) {
    String al(Alan a) {
      final j = e.sutunlar[a];
      return j == null || j >= tablo[i].length ? '' : tablo[i][j].trim();
    }

    final ad = al(Alan.ad);
    if (ad.isEmpty && al(Alan.barkod).isEmpty) continue;
    void hata(String m) => hatalar.add('${i + 1}. satır${ad.isEmpty ? '' : ' ($ad)'}: $m');
    if (ad.isEmpty) {
      hata('ürün adı boş');
      continue;
    }

    final barkod = al(Alan.barkod).replaceAll(' ', '');
    if (RegExp(r'^\d+[.,]\d+E\+?\d+$', caseSensitive: false).hasMatch(barkod)) {
      hata('barkod Excel\'de bozulmuş ($barkod); sütunu "Metin" yapıp yeniden yazın');
      continue;
    }
    final birimMetni = metinSade(al(Alan.birim));
    final birim = _birimOku(birimMetni);
    if (birim == null) {
      hata('birim tanınmadı (${al(Alan.birim)}); adet, kg veya lt yazın');
      continue;
    }

    String? sayiHatasi;
    double? sayi(Alan a, {bool tartili = false}) {
      final m = al(a).replaceAll(RegExp(r'\s*(TL|₺|%)\s*', caseSensitive: false), '');
      if (_bos.hasMatch(m)) return null;
      final s = tartili ? miktarOku(m, tartili: true) : sayiOku(m);
      if (s == null) sayiHatasi ??= '${a.etiket.toLowerCase()} okunamadı (${al(a)})';
      if (s != null && s < 0) sayiHatasi ??= '${a.etiket.toLowerCase()} eksi olamaz (${al(a)})';
      return s;
    }

    final tartili = birim != Birim.adet;
    var kdv = sayi(Alan.kdv);
    // Excel'de yüzde biçimli hücre %10'u 0,1 olarak saklar
    if (kdv != null && kdv > 0 && kdv < 1) kdv = kdv * 100;
    final alis = sayi(Alan.alis), satis = sayi(Alan.satis), kritik = sayi(Alan.kritik, tartili: tartili);
    final stok = sayi(Alan.stok, tartili: tartili);
    if (kdv != null && kdv > 100) sayiHatasi ??= 'KDV oranı 100\'den büyük olamaz';
    if (sayiHatasi != null) {
      hata(sayiHatasi!);
      continue;
    }
    final sktMetni = al(Alan.skt);
    final skt = tarihOku(sktMetni);
    if (sktMetni.isNotEmpty && skt == null) {
      hata('son kullanma tarihi okunamadı ($sktMetni); 31.12.2027 gibi yazın');
      continue;
    }

    final tur = _turOku(metinSade(al(Alan.urunTuru)));
    if (tur == null) {
      hata('ürün türü tanınmadı (${al(Alan.urunTuru)}); al-sat, malzeme veya üretim yazın');
      continue;
    }
    if (tur == UrunTur.uretim && stok != null && stok > 0) {
      hata('kendi üretilen ürünün stoğu tutulmaz; stok sütununu boşaltın');
      continue;
    }

    final adAnahtari = 'a:${metinSade(ad)}';
    final anahtar = barkod.isNotEmpty ? 'b:$barkod' : (adaGore[adAnahtari] ?? adAnahtari);
    adaGore.putIfAbsent(adAnahtari, () => anahtar);
    // Aynı ürün birden çok satırdaysa (farklı SKT'ler) tek ürün, çok partidir
    final kayit = gruplar.putIfAbsent(anahtar, () => {
          'ad': ad,
          if (barkod.isNotEmpty) 'barkod': barkod,
          if (al(Alan.kategori).isNotEmpty) 'kategori': al(Alan.kategori),
          'birim': birim.name,
          'kdv_orani': ?kdv,
          'alis_fiyati': ?alis,
          'satis_fiyati': ?satis,
          'kritik_stok': ?kritik,
          if (tur != UrunTur.alsat) 'tur': tur.name,
          if (tur == UrunTur.uretim) 'skt_takibi': false,
          'partiler': <Map<String, Object?>>[],
        });
    if (stok != null && stok > 0) {
      (kayit['partiler']! as List).add({
        'miktar': stok,
        if (skt != null) 'skt': tarihYaz(skt),
        if (al(Alan.lot).isNotEmpty) 'lot_no': al(Alan.lot),
      });
    }
  }
  return AktarimSonucu(gruplar.values.toList(), hatalar);
}

Birim? _birimOku(String s) => switch (s.replaceAll('.', '')) {
      '' || 'adet' || 'ad' || 'tane' || 'paket' || 'pk' || 'kutu' || 'sise' || 'ad/adet' || 'piece' => Birim.adet,
      'kg' || 'kilo' || 'kilogram' || 'kgr' => Birim.kg,
      'lt' || 'l' || 'litre' => Birim.lt,
      _ => null,
    };

UrunTur? _turOku(String s) => switch (s.replaceAll(RegExp(r'[^a-z]'), '')) {
      '' || 'alsat' || 'ticari' || 'ticarimal' || 'urun' => UrunTur.alsat,
      'malzeme' || 'hammadde' => UrunTur.malzeme,
      'uretim' || 'mamul' || 'kendiuretimimiz' => UrunTur.uretim,
      _ => null,
    };

AktarimSonucu carileriHazirla(List<List<String>> tablo, Esleme e, {CariTip? varsayilanTip}) {
  final hatalar = <String>[];
  final kayitlar = <Map<String, Object?>>[];
  final gorulen = <String>{};

  for (var i = e.baslikSatiri + 1; i < tablo.length; i++) {
    String al(Alan a) {
      final j = e.sutunlar[a];
      return j == null || j >= tablo[i].length ? '' : tablo[i][j].trim();
    }

    final ad = al(Alan.ad);
    if (ad.isEmpty) continue;
    void hata(String m) => hatalar.add('${i + 1}. satır ($ad): $m');

    final tipMetni = metinSade(al(Alan.tip));
    final CariTip? tip;
    if (tipMetni.isEmpty) {
      tip = varsayilanTip;
    } else if (tipMetni.startsWith('mus') || tipMetni.startsWith('alici')) {
      tip = CariTip.musteri;
    } else if (tipMetni.startsWith('ted') || tipMetni.startsWith('sat') || tipMetni.startsWith('top')) {
      tip = CariTip.tedarikci;
    } else {
      tip = null;
    }
    if (tip == null) {
      hata('türü belli değil; müşteri veya tedarikçi yazın');
      continue;
    }

    final bakiyeMetni = al(Alan.bakiye).replaceAll(RegExp(r'\s*(TL|₺)\s*', caseSensitive: false), '');
    final bakiye = bakiyeMetni.isEmpty ? 0.0 : sayiOku(bakiyeMetni);
    if (bakiye == null) {
      hata('bakiye okunamadı (${al(Alan.bakiye)})');
      continue;
    }
    final vadeMetni = al(Alan.vade);
    final vade = vadeMetni.isEmpty ? 0 : int.tryParse(vadeMetni.replaceAll(RegExp(r'\D'), ''));
    if (vade == null || vade > 3650) {
      hata('vade günü okunamadı ($vadeMetni)');
      continue;
    }
    final telefon = al(Alan.telefon);
    final rakam = telefon.replaceAll(RegExp(r'\D'), '');
    final anahtar = '${tip.name}|${metinSade(ad)}|${rakam.length > 10 ? rakam.substring(rakam.length - 10) : rakam}';
    final telefonsuz = '${tip.name}|${metinSade(ad)}|';
    // Aynı adla iki satır: telefonla ayırt edilemiyorsa hangisinin bakiyesi olduğu bilinemez
    if (!gorulen.add(anahtar) || (rakam.isEmpty && gorulen.any((g) => g != telefonsuz && g.startsWith(telefonsuz))) || (rakam.isNotEmpty && gorulen.contains(telefonsuz))) {
      hata('aynı ad birden çok satırda var; ayırt etmek için adı değiştirin veya hepsine telefon yazın');
      continue;
    }

    kayitlar.add({
      'tip': tip.name,
      'ad': ad,
      if (telefon.isNotEmpty) 'telefon': telefon,
      if (al(Alan.vergiNo).isNotEmpty) 'vergi_no': al(Alan.vergiNo),
      if (al(Alan.adres).isNotEmpty) 'adres': al(Alan.adres),
      'vade_gun': vade,
      // Dosyada artı tutar "borç" demektir: müşteri bize, biz tedarikçiye borçluyuz
      'bakiye': tip == CariTip.musteri ? bakiye : -bakiye,
    });
  }
  return AktarimSonucu(kayitlar, hatalar);
}

/// "31.12.2027", "31/12/27", "2027-12-31", "12.2027" (ayın son günü) ve Excel'in gün sayısı
DateTime? tarihOku(String metin) {
  final s = metin.trim().split(' ').first;
  DateTime? kur(int y, int a, int g) {
    if (y < 100) y += 2000;
    final t = DateTime(y, a, g);
    return y >= 2000 && y < 2100 && t.month == a && t.day == g ? t : null;
  }

  var m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(s);
  if (m != null) return kur(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  m = RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4}|\d{2})$').firstMatch(s);
  if (m != null) return kur(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
  m = RegExp(r'^(\d{1,2})[./-](\d{4})$').firstMatch(s);
  if (m != null) {
    final ay = int.parse(m[1]!);
    return ay < 1 || ay > 12 ? null : DateTime(int.parse(m[2]!), ay + 1, 0);
  }
  final gun = int.tryParse(s);
  if (gun != null && gun > 36525 && gun < 73050) return DateTime(1899, 12, 30 + gun);
  return null;
}

/// Veritabanı tarihi: 2027-12-31
String tarihYaz(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
