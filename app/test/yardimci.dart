import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_cari/app.dart';
import 'package:stok_cari/features/ana_sayfa/ozet.dart';
import 'package:stok_cari/features/cari/cari.dart';
import 'package:stok_cari/features/cari/cari_deposu.dart';
import 'package:stok_cari/features/islem/islem_deposu.dart';
import 'package:stok_cari/features/oturum/oturum.dart';
import 'package:stok_cari/features/oturum/profil.dart';
import 'package:stok_cari/features/urun/urun.dart';
import 'package:stok_cari/features/urun/urun_deposu.dart';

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
  Cari(id: 'c1', tip: CariTip.musteri, ad: 'Ahmet Yılmaz', bakiye: 965, enYakinVade: DateTime(2020, 1, 1)),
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

  @override
  Future<String> kaydet(Map<String, dynamic> islem) async {
    kaydedilenler.add(islem);
    return 'i1';
  }

  @override
  Future<Map<String, (String, double)>> barkodHaritasi() async => ornekBarkodlar;

  @override
  Future<void> barkodBagla(String firmaId, String urunId, String barkod) async {}
}

/// Uygulamayı Supabase'e bağlanmadan, sahte verilerle ve
/// tipik bir Android telefon ekranında (dikey, 412×915) açar.
Future<void> uygulamayiAc(WidgetTester tester, {Rol? rol, SahteIslemDeposu? islemDeposu}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      oturumAcikProvider.overrideWithValue(rol != null),
      profilProvider.overrideWith((ref) async => rol == null ? null : profil(rol)),
      anaSayfaOzetiProvider.overrideWith((ref) async => ornekOzet),
      urunListesiProvider.overrideWith((ref) async => ornekUrunler),
      kategorilerProvider.overrideWith((ref) async => const <Kategori>[]),
      cariListesiProvider.overrideWith((ref) async => ornekCariler),
      barkodHaritasiProvider.overrideWith((ref) async => ornekBarkodlar),
      islemDeposuProvider.overrideWithValue(islemDeposu ?? SahteIslemDeposu()),
    ],
    child: const StokCariApp(),
  ));
  await tester.pumpAndSettle();
}
