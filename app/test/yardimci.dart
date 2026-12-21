import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stok_cari/core/tercihler.dart';
import 'package:stok_cari/features/cari/telefon_eylemleri.dart';
import 'package:stok_cari/shared/pdf_belge.dart';
import 'package:stok_cari/app.dart';
import 'package:stok_cari/features/analiz/analiz.dart';
import 'package:stok_cari/features/ana_sayfa/ozet.dart';
import 'package:stok_cari/features/calisan/calisan.dart';
import 'package:stok_cari/features/cari/cari.dart';
import 'package:stok_cari/features/cari/cari_deposu.dart';
import 'package:stok_cari/features/irsaliye/irsaliye_deposu.dart';
import 'package:stok_cari/features/islem/islem.dart';
import 'package:stok_cari/features/islem/islem_deposu.dart';
import 'package:stok_cari/features/kasa/kasa.dart';
import 'package:stok_cari/features/kasa/kasa_deposu.dart';
import 'package:stok_cari/features/kurulum/aktarim_ekrani.dart';
import 'package:stok_cari/features/kurulum/kurulum_deposu.dart';
import 'package:stok_cari/features/oturum/oturum.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/personel/personel.dart';
import 'package:stok_cari/features/rapor/rapor.dart';
import 'package:stok_cari/features/rapor/rapor_detay.dart';
import 'package:stok_cari/features/stok/stok.dart';
import 'package:stok_cari/features/stok/stok_deposu.dart';
import 'package:stok_cari/features/uretim/uretim.dart';
import 'package:stok_cari/features/urun/urun.dart';
import 'package:stok_cari/features/urun/urun_deposu.dart';
import 'package:stok_cari/shared/tarih_araligi.dart';

Profil profil(Rol rol) => Profil(
      id: 'k1',
      adSoyad: 'Test Kullanıcı',
      rol: rol,
      firmaId: 'f1',
      firmaAd: 'Demo Gıda Market',
    );

const ornekOzet = AnaSayfaOzeti(
  alacak: 12450,
  borc: 8300,
  kasa: 3920,
  bugunSatis: 2140,
  bugunTahsilat: 900,
  sktRiskliLot: 3,
  vadesiGecenCari: 2,
  kritikUrun: 4,
);

final ornekUrunler = [
  const Urun(id: 'u1', ad: 'Günlük Süt 1 L', satisFiyati: 40, alisFiyati: 30, kritikStok: 10, stok: 58),
  const Urun(id: 'u2', ad: 'Beyaz Peynir', birim: Birim.kg, satisFiyati: 260, kritikStok: 2, stok: 6.4),
  const Urun(id: 'u3', ad: 'Pirinç 1 kg', satisFiyati: 65, kritikStok: 10, stok: 4),
];

final ornekCariler = [
  Cari(id: 'c1', tip: CariTip.musteri, ad: 'Ahmet Yılmaz', telefon: '0555 333 33 33', bakiye: 965, enYakinVade: DateTime(2020, 1, 1), gecikenTutar: 500),
  const Cari(id: 'c2', tip: CariTip.musteri, ad: 'Köşe Kafe', bakiye: 0),
  const Cari(id: 'c3', tip: CariTip.tedarikci, ad: 'Anadolu Süt Toptan', bakiye: -1300),
];

const ornekBarkodlar = {
  '8690000000011': ('u1', 1.0),
  '8690000000028': ('u1', 12.0), // koli
  '2700012': ('u2', 1.0), // terazi ürün kodu
};

/// Kaydedilen işlemleri ağa göndermek yerine saklar. Gerçek Supabase istemcisi oluşturmaz
/// (istemci arka planda oturum yenileme zamanlayıcısı başlatır).
class SahteIslemDeposu implements IslemDeposu {
  final kaydedilenler = <Map<String, dynamic>>[];

  /// Doluysa kayıt bu hatayla başarısız olur (ör. internet kesintisi)
  Object? hata;

  @override
  Future<String> kaydet(Map<String, dynamic> islem) async {
    if (hata != null) throw hata!;
    kaydedilenler.add(islem);
    return 'i1';
  }

  @override
  Future<Map<String, (String, double)>> barkodHaritasi() async => ornekBarkodlar;

  @override
  Future<void> barkodBagla(String firmaId, String urunId, String barkod) async {}

  final geriAlinanlar = <String>[];

  @override
  Future<void> iptalGeriAl(String id) async => geriAlinanlar.add(id);

  final iptalEdilenler = <(String, String)>[];
  static final ornekSatis = IslemOzeti(
    id: 'i1', tip: 'satis', tarih: DateTime(2026, 11, 1, 10, 30), genelToplam: 520,
    iptal: false, cariId: 'c1', cariAd: 'Ahmet Yılmaz', kalemSayisi: 1,
  );

  @override
  Future<List<IslemOzeti>> islemler({TarihAraligi? aralik}) async => [
        ornekSatis,
        IslemOzeti(id: 'i2', tip: 'alis', tarih: DateTime(2026, 10, 30), genelToplam: 720, iptal: true, iptalNedeni: 'yanlış giriş'),
      ];

  @override
  Future<(IslemOzeti, List<IslemKalemi>)> islemDetay(String id) async => (
        ornekSatis,
        const [
          IslemKalemi(id: 'k1', iadeEdilen: 3, urunId: 'u1', urunAd: 'Günlük Süt 1 L', birim: Birim.adet, miktar: 13, birimFiyat: 40, iskontoOrani: 0, satirToplam: 520),
        ],
      );

  @override
  Future<void> iptalEt(String id, String neden) async => iptalEdilenler.add((id, neden));

  final iadeler = <(String, List<(String, double)>, bool)>[];

  @override
  Future<String> iadeKaydet(String asilId, List<(String, double)> kalemler, {required bool paraIadesi}) async {
      iadeler.add((asilId, kalemler, paraIadesi));
    return 'iade1';
  }
}

/// Fire ve sayım kayıtlarını saklar; bir SKT'si geçmiş ve bir taze parti döndürür
class SahteStokDeposu implements StokDeposu {
  final geriAlinanFireler = <String>[];
  final geriAlinanSayimlar = <String>[];
  var fireKayitlari = <FireKaydi>[];
  var sayimKayitlari = <GecmisSayim>[];

  @override
  Future<List<FireKaydi>> fireler() async => fireKayitlari;

  @override
  Future<void> fireGeriAl(String hareketId) async => geriAlinanFireler.add(hareketId);

  @override
  Future<List<GecmisSayim>> gecmisSayimlar() async => sayimKayitlari;

  @override
  Future<void> sayimGeriAl(String sayimId) async => geriAlinanSayimlar.add(sayimId);

  final fireGirisleri = <Map<String, Object?>>[];
  String? sayimId;
  final sayilanlar = <String, double>{};
  bool tamamlandi = false;

  @override
  Future<List<Lot>> acikLotlar() async => [
        Lot(id: 'l2', urunId: 'u1', lotNo: 'L-TAZE', kalan: 50, skt: DateTime.now().add(const Duration(days: 10))),
        Lot(id: 'l1', urunId: 'u1', lotNo: 'L-ESKI', kalan: 8, skt: DateTime(2020, 1, 1)),
      ];

  @override
  Future<void> fireKaydet({required String urunId, required double miktar, required FireNeden neden, String? lotId, String? aciklama}) async =>
      fireGirisleri.add({'urun': urunId, 'miktar': miktar, 'neden': neden, 'lot': lotId});

  @override
  Future<(String, List<SayimKalemi>)?> acikSayim() async => (sayimId == null || tamamlandi)
      ? null
      : (sayimId!, [for (final e in sayilanlar.entries) SayimKalemi(urunId: e.key, sayilan: e.value)]);

  @override
  Future<String> sayimBaslat(String firmaId) async => sayimId = 's1';

  @override
  Future<void> sayimKalemiYaz(String firmaId, String sayimId, String urunId, double sayilan) async => sayilanlar[urunId] = sayilan;

  @override
  Future<void> sayimTamamla(String sayimId) async => tamamlandi = true;

  @override
  Future<void> sayimVazgec(String sayimId) async {
    this.sayimId = null;
    sayilanlar.clear();
  }
}

/// Ürün kartı işlemlerini saklar. Geçmişi olan ürünü (u1) silmeyi veritabanı gibi reddeder.
class SahteUrunDeposu implements UrunDeposu {
  final kaydedilenler = <Urun>[];
  final arsivIslemleri = <(String, bool)>[];
  final silinenler = <String>[];
  var arsiv = const <Urun>[Urun(id: 'u9', ad: 'Eski Ürün', aktif: false, stok: 3)];

  @override
  Future<List<Urun>> urunler() async => ornekUrunler;

  @override
  Future<List<Urun>> arsivUrunleri() async => arsiv;

  @override
  Future<Urun> urun(String id) async => [...ornekUrunler, ...arsiv].firstWhere((u) => u.id == id);

  @override
  Future<List<UrunBarkod>> barkodlar(String urunId) async => const [];

  @override
  Future<List<Kategori>> kategoriler() async => const [];

  @override
  Future<Kategori> kategoriEkle(String firmaId, String ad) async => Kategori(id: 'k', ad: ad);

  @override
  Future<String> kaydet({required String firmaId, required Urun urun, required List<UrunBarkod> barkodlar, required List<String> silinenBarkodlar}) async {
    kaydedilenler.add(urun);
    return urun.id ?? 'yeni${kaydedilenler.length}';
  }

  @override
  Future<void> aktifligiDegistir(String id, {required bool aktif}) async => arsivIslemleri.add((id, aktif));

  @override
  Future<void> sil(String id) async {
    if (id == 'u1') throw const PostgrestException(message: 'foreign key', code: '23503');
    silinenler.add(id);
  }
}

class SahteCalisanDeposu implements CalisanDeposu {
  final eklenenler = <(String, String, Rol)>[];
  final rolDegisimleri = <(String, Rol)>[];
  final aktiflikler = <(String, bool)>[];
  final sifreler = <(String, String)>[];
  final silinenler = <String>[];

  @override
  Future<void> sil(String kullaniciId) async => silinenler.add(kullaniciId);

  final ozelRoller = <Rol>[];
  final silinenRoller = <String>[];

  @override
  Future<List<Rol>> roller() async => [...ozelRoller];

  @override
  Future<void> rolKaydet({required String firmaId, String? id, required String ad, required Set<Yetki> yetkiler}) async {
    ozelRoller
      ..removeWhere((r) => r.id == id)
      ..add(Rol.ozel(id: id ?? 'r${ozelRoller.length + 1}', etiket: ad, yetkiler: {...yetkiler}));
  }

  @override
  Future<void> rolSil(String id) async => silinenRoller.add(id);

  @override
  Future<List<Calisan>> calisanlar() async => const [
        Calisan(id: 'k1', adSoyad: 'Test Kullanıcı', rol: Rol.patron, aktif: true),
        Calisan(id: 'k2', adSoyad: 'Ali Satış', rol: Rol.satis, aktif: true),
        Calisan(id: 'k3', adSoyad: 'Veli Depo', rol: Rol.depo, aktif: false),
      ];

  @override
  Future<void> ekle({required String adSoyad, required String eposta, required String sifre, required Rol rol}) async =>
      eklenenler.add((adSoyad, eposta, rol));

  @override
  Future<void> sifreSifirla(String kullaniciId, String sifre) async => sifreler.add((kullaniciId, sifre));

  @override
  Future<void> rolDegistir(String id, Rol rol) async => rolDegisimleri.add((id, rol));

  @override
  Future<void> aktifligiDegistir(String id, {required bool aktif}) async => aktiflikler.add((id, aktif));
}

class SahteOturumServisi implements OturumServisi {
  final yeniSifreler = <String>[];

  @override
  Future<void> girisYap(String eposta, String sifre) async {}

  @override
  Future<void> cikisYap() async {}

  @override
  Future<void> sifreDegistir(String yeniSifre) async => yeniSifreler.add(yeniSifre);
}

class SahteCariDeposu implements CariDeposu {
  @override
  Future<List<Cari>> cariler() async => ornekCariler;

  @override
  Future<Cari> cari(String id) async => ornekCariler.firstWhere((c) => c.id == id);

  @override
  Future<String> kaydet(String firmaId, Cari cari) async => cari.id ?? 'yeni';

  final arsivlenenler = <String>[];
  final silinenler = <String>[];

  @override
  Future<List<Cari>> arsivCariler() async => const [Cari(id: 'c9', tip: CariTip.musteri, ad: 'Eski Bakkal', aktif: false)];

  @override
  Future<void> aktifligiDegistir(String id, {required bool aktif}) async => aktif ? arsivlenenler.remove(id) : arsivlenenler.add(id);

  @override
  Future<void> sil(String id) async => silinenler.add(id);
}

/// Kasa kayıtlarını saklar; Ahmet Yılmaz için örnek hareket geçmişi döndürür
class SahteKasaDeposu implements KasaDeposu {
  final kaydedilenler = <Map<String, Object?>>[];

  @override
  Future<void> kaydet({
    required String firmaId,
    required KasaTur tur,
    required double tutar,
    required KasaYontemi yontem,
    String? kayitId,
    String? cariId,
    String? giderKategoriId,
    String? aciklama,
  }) async {
    kaydedilenler.add({'tur': tur, 'tutar': tutar, 'yontem': yontem, 'cari': cariId, 'kategori': giderKategoriId});
    kayitKimlikleri.add(kayitId);
  }

  final geriAlinanlar = <String>[];

  @override
  Future<void> iptalGeriAl(String id) async => geriAlinanlar.add(id);

  final kayitKimlikleri = <String?>[];
  final iptalEdilenler = <(String, String)>[];

  @override
  Future<void> iptalEt(String id, String neden) async => iptalEdilenler.add((id, neden));

  @override
  Future<List<KasaKaydi>> kasaHareketleri({TarihAraligi? aralik}) async => aralik != null ? const [] : [
        KasaKaydi(id: 'k1', tarih: DateTime(2026, 10, 20, 14, 5), tur: KasaTur.tahsilat, tutar: 200, yontem: KasaYontemi.nakit, cariAd: 'Ahmet Yılmaz'),
        KasaKaydi(id: 'k2', tarih: DateTime(2026, 10, 19, 9), tur: KasaTur.gider, tutar: 750, yontem: KasaYontemi.havale, kategoriAd: 'Kira'),
        KasaKaydi(id: 'k3', tarih: DateTime(2026, 10, 18, 9), tur: KasaTur.tahsilat, tutar: 90, yontem: KasaYontemi.kart, islemli: true),
      ];

  @override
  Future<List<GiderKategori>> giderKategorileri() async =>
      const [GiderKategori(id: 'g1', ad: 'Kira'), GiderKategori(id: 'g2', ad: 'Elektrik / Su')];

  @override
  Future<GiderKategori> giderKategorisiEkle(String firmaId, String ad) async => GiderKategori(id: 'g9', ad: ad);

  @override
  Future<List<CariHareketi>> cariHareketleri(String cariId) async => [
        CariHareketi(tarih: DateTime(2026, 10, 20), baslik: 'Tahsilat · nakit', etki: -200, kasaId: 'k1'),
        CariHareketi(tarih: DateTime(2026, 10, 18), baslik: 'Satış · ürünsüz', etki: 500),
      ];
}

class SahteRaporDetayDeposu implements RaporDetayDeposu {
  @override
  Future<KdvOzeti> kdv(TarihAraligi a) async => const KdvOzeti(
        satirlar: [KdvSatiri(oran: 10, satisMatrah: 200, satisKdv: 20, alisMatrah: 500, alisKdv: 50)],
        urunsuzSatis: 100,
      );

  @override
  Future<NakitAkisi> nakitAkisi(TarihAraligi a) async => NakitAkisi(
        gunler: [(DateTime(2026, 11, 2), 100, 250)],
        yontemler: const [('nakit', 100, 250)],
        turler: const [('Tahsilat', 100, 0), ('Kira', 0, 250)],
      );

  @override
  Future<List<StokSatiri>> stokDegeri() async => const [StokSatiri(ad: 'Süt', birim: 'adet', miktar: 8, alis: 55, deger: 440)];

  @override
  Future<List<VadeSatiri>> vadeler() async => [
        VadeSatiri(cariId: 'c1', cariAd: 'Ahmet Yılmaz', alacak: true, vade: DateTime(2020), tutar: 500),
        VadeSatiri(cariId: 'c3', cariAd: 'Anadolu Süt Toptan', alacak: false, vade: DateTime(2090), tutar: 1300),
      ];
}

class SahtePersonelDeposu implements PersonelDeposu {
  final kaydedilen = <Personel>[];
  final maaslar = <(String, DateTime, double)>[];
  final silinenMaaslar = <DateTime>[];
  final odemeler = <(OdemeTuru, double)>[];
  var liste = [
    Personel(id: 'p1', ad: 'Ali Usta', gorev: 'Usta', maaslar: [MaasKaydi(DateTime(2020), 30000)]),
  ];

  @override
  Future<List<Personel>> personeller() async => liste;

  @override
  Future<String> kaydet(String firmaId, Personel p) async {
    kaydedilen.add(p);
    return p.id ?? 'yeni';
  }

  @override
  Future<void> aktifligiDegistir(String id, {required bool aktif}) async {}

  @override
  Future<void> maasYaz(String firmaId, String personelId, DateTime gecerli, double tutar) async =>
      maaslar.add((personelId, gecerli, tutar));

  @override
  Future<void> maasSil(String personelId, DateTime gecerli) async => silinenMaaslar.add(gecerli);

  @override
  Future<void> odemeYap({
    required String id,
    required String firmaId,
    required String personelId,
    required OdemeTuru tur,
    required DateTime donem,
    required double tutar,
    required KasaYontemi yontem,
    required String aciklama,
  }) async =>
      odemeler.add((tur, tutar));
}

class SahteUretimDeposu implements UretimDeposu {
  SahteUretimDeposu({this.yapar = false});
  bool yapar;
  final cikisListesi = <(String, List<(String, double)>)>[];
  final iptaller = <String>[];

  /// Doluysa kayıt bu hatayla başarısız olur
  Object? hata;
  final denenenKimlikler = <String>[];

  @override
  Future<bool> uretimYapar() async => yapar;

  @override
  Future<void> uretimAyarla(String firmaId, {required bool yapar}) async => this.yapar = yapar;

  @override
  Future<void> cikisKaydet(String id, List<(String, double)> kalemler, {String? aciklama}) async {
    denenenKimlikler.add(id);
    if (hata != null) throw hata!;
    cikisListesi.add((id, kalemler));
  }

  final geriAlinanlar = <String>[];

  @override
  Future<void> iptalGeriAl(String id) async => geriAlinanlar.add(id);

  @override
  Future<void> cikisIptal(String id, String neden) async => iptaller.add(id);

  @override
  Future<List<MalzemeCikisi>> cikislar({TarihAraligi? aralik}) async => [
        MalzemeCikisi(id: 'm1', tarih: DateTime(2026, 11, 20, 8), kalemler: const [('Un', 25.0, 'kg')]),
      ];
}

/// İlk kurulumda gönderilenleri saklar
class SahteKurulumDeposu implements KurulumDeposu {
  SahteKurulumDeposu({this.durumu = const KurulumDurumu(tamam: true)});
  KurulumDurumu durumu;
  final urunler = <Map<String, Object?>>[];
  final cariler = <Map<String, Object?>>[];
  final parcalar = <int>[];
  final stoklar = <(String, List<Map<String, Object?>>)>[];
  final bakiyeler = <(String, double)>[];
  (double, double)? kasa;
  bool? eksiStok;

  @override
  Future<KurulumDurumu> durum() async => durumu;

  @override
  Future<void> bitir({required bool tamam}) async => durumu = KurulumDurumu(tamam: tamam);

  final geriAlinanAktarim = <String>[];

  @override
  Future<(int, int)> aktarimGeriAl({List<String> urunler = const [], List<String> cariler = const []}) async {
    geriAlinanAktarim.addAll([...urunler, ...cariler]);
    return (geriAlinanAktarim.length, 0);
  }

  @override
  Future<AktarimOzeti> urunAktar(List<Map<String, Object?>> kayitlar) async {
    urunler.addAll(kayitlar);
    parcalar.add(kayitlar.length);
    return AktarimOzeti(yeni: kayitlar.length, acilis: kayitlar.length, idler: [for (final k in kayitlar) 'id-${k['ad']}']);
  }

  @override
  Future<AktarimOzeti> cariAktar(List<Map<String, Object?>> kayitlar) async {
    cariler.addAll(kayitlar);
    return AktarimOzeti(yeni: kayitlar.length);
  }

  @override
  Future<void> acilisStok(String urunId, List<Map<String, Object?>> partiler) async => stoklar.add((urunId, partiler));

  @override
  Future<void> acilisBakiye(String cariId, double tutar) async => bakiyeler.add((cariId, tutar));

  @override
  Future<void> acilisKasa({required double nakit, required double havale}) async => kasa = (nakit, havale);

  @override
  Future<void> eksiStokIzni(String firmaId, {required bool izin}) async => eksiStok = izin;
}

/// Süt satırını %71 benzerlikle, Pirinç'i öğrenilmiş eşleşmeyle bulur; diğerlerinde aday yok
class SahteIrsaliyeDeposu implements IrsaliyeDeposu {
  final ogrenilenler = <(String, String, String?)>[];

  @override
  Future<List<EslesmeAdayi>> adaylar(String metin, String? tedarikciId) async {
    if (metin.contains('SUT')) return const [EslesmeAdayi(urunId: 'u1', ad: 'Günlük Süt 1 L', skor: .71, ogrenilmis: false)];
    if (metin.contains('PIRINC')) return const [EslesmeAdayi(urunId: 'u3', ad: 'Pirinç 1 kg', skor: 1, ogrenilmis: true)];
    if (metin.contains('PEYNIR')) return const [EslesmeAdayi(urunId: 'u2', ad: 'Beyaz Peynir', skor: .3, ogrenilmis: false)];
    return const [];
  }

  @override
  Future<void> ogren(String metin, String urunId, String? tedarikciId) async => ogrenilenler.add((metin, urunId, tedarikciId));
}

/// Uygulamayı Supabase'e bağlanmadan, sahte verilerle ve
/// tipik bir Android telefon ekranında (dikey, 412×915) açar.
Future<void> uygulamayiAc(
  WidgetTester tester, {
  Rol? rol,
  List<SktRiski> sktRiskleri = const [],
  List<SiparisOnerisi> siparisOnerileri = const [],
  SahteIslemDeposu? islemDeposu,
  SahteKasaDeposu? kasaDeposu,
  SahteCariDeposu? cariDeposu,
  SahteStokDeposu? stokDeposu,
  SahteIrsaliyeDeposu? irsaliyeDeposu,
  SahteUrunDeposu? urunDeposu,
  SahteCalisanDeposu? calisanDeposu,
  SahteOturumServisi? oturumServisi,
  Future<void> Function(Uint8List, String)? pdfPaylas,
  TelefonEylemleri? telefonEylemleri,
  Size ekran = const Size(412, 915),
  List<Urun>? urunler,
  Future<Profil?> Function()? profilOku,
  SahteKurulumDeposu? kurulumDeposu,
  SahteUretimDeposu? uretimDeposu,
  SahtePersonelDeposu? personelDeposu,
  SharedPreferences? tercihler,
  Future<(String, Uint8List)?> Function()? dosyaSec,
}) async {
  tester.view.physicalSize = ekran;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      oturumAcikProvider.overrideWithValue(rol != null),
      if (pdfPaylas != null) pdfPaylasProvider.overrideWithValue(pdfPaylas),
      if (telefonEylemleri != null) telefonEylemleriProvider.overrideWithValue(telefonEylemleri),
      profilProvider.overrideWith((ref) async => profilOku != null ? await profilOku() : (rol == null ? null : profil(rol))),
      anaSayfaOzetiProvider.overrideWith((ref) async => ornekOzet),
      urunListesiProvider.overrideWith((ref) async => urunler ?? ornekUrunler),
      kategorilerProvider.overrideWith((ref) async => const <Kategori>[]),
      cariListesiProvider.overrideWith((ref) async => ornekCariler),
      sktRiskleriProvider.overrideWith((ref) async => sktRiskleri),
      siparisOnerileriProvider.overrideWith((ref) async => siparisOnerileri),
      barkodHaritasiProvider.overrideWith((ref) async => ornekBarkodlar),
      islemDeposuProvider.overrideWithValue(islemDeposu ?? SahteIslemDeposu()),
      kasaDeposuProvider.overrideWithValue(kasaDeposu ?? SahteKasaDeposu()),
      cariDeposuProvider.overrideWithValue(cariDeposu ?? SahteCariDeposu()),
      calisanDeposuProvider.overrideWithValue(calisanDeposu ?? SahteCalisanDeposu()),
      oturumServisiProvider.overrideWithValue(oturumServisi ?? SahteOturumServisi()),
      urunDeposuProvider.overrideWithValue(urunDeposu ?? SahteUrunDeposu()),
      stokDeposuProvider.overrideWithValue(stokDeposu ?? SahteStokDeposu()),
      kurulumDeposuProvider.overrideWithValue(kurulumDeposu ?? SahteKurulumDeposu()),
      if (tercihler != null) tercihDeposuProvider.overrideWithValue(tercihler),
      raporDetayDeposuProvider.overrideWithValue(SahteRaporDetayDeposu()),
      personelDeposuProvider.overrideWithValue(personelDeposu ?? SahtePersonelDeposu()),
      raporProvider.overrideWith((ref, aralik) async => RaporOzeti.json(const {
            'satis_toplam': 48650, 'satis_net': 45120, 'maliyet': 31240, 'brut_kar': 13880, 'gider': 6750, 'tahmini_kar': 7130,
            'nakit_giris': 100, 'nakit_cikis': 250, 'fire_miktar': 12, 'fire_tutar': 420, 'stok_degeri': 440, 'satis_sayisi': 186,
            'gider_turleri': [{'ad': 'Kira', 'tutar': 5000}, {'ad': 'Elektrik / Su', 'tutar': 1750}],
            'en_cok_satanlar': [{'ad': 'Günlük Süt 1 L', 'miktar': 420, 'tutar': 16800, 'kar': 3818}, {'ad': 'Beyaz Peynir', 'miktar': 38.5, 'tutar': 10010, 'kar': 2730}],
          })),
      uretimDeposuProvider.overrideWithValue(uretimDeposu ?? SahteUretimDeposu()),
      if (dosyaSec != null) dosyaSeciciProvider.overrideWithValue(dosyaSec),
      irsaliyeDeposuProvider.overrideWithValue(irsaliyeDeposu ?? SahteIrsaliyeDeposu()),
    ],
    child: const StokCariApp(),
  ));
  await tester.pumpAndSettle();
}
