import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../oturum/profil.dart';

typedef HizliIslem = (String etiket, IconData ikon, String yol);

const HizliIslem _satis = ('Satış', Icons.point_of_sale, '/satis');
const HizliIslem _malGeldi = ('Mal Geldi', Icons.local_shipping_outlined, '/alis');
const HizliIslem _tahsilat = ('Tahsilat', Icons.south_west, '/tahsilat');
const HizliIslem _gider = ('Gider', Icons.receipt_long_outlined, '/gider');
const HizliIslem _sayim = ('Sayım', Icons.fact_check_outlined, '/sayim');
const HizliIslem _fire = ('Fire', Icons.delete_sweep_outlined, '/fire');

const HizliIslem _malzeme = ('Malzeme Çıkışı', Icons.blender_outlined, '/malzeme-cikis');

/// Rolün başlatabileceği işlemler; [uretim] işletme kendi ürettiğini satıyorsa
List<HizliIslem> hizliIslemler(Rol rol, {bool uretim = false}) {
  final depo = rol.yapar(Yetki.depo), kasa = rol.yapar(Yetki.kasa);
  return [
    if (rol.yapar(Yetki.satis)) _satis,
    if (depo) _malGeldi,
    // Yönetici irsaliyeye mal kabul ekranından ulaşır
    if (depo && !rol.yapar(Yetki.satis))
      Config.telefonOzellikleri
          ? ('İrsaliye Okut', Icons.document_scanner_outlined, '/irsaliye')
          : ('İrsaliye Metni', Icons.content_paste, '/irsaliye'),
    if (kasa) _tahsilat,
    if (kasa && depo) ('Ödeme', Icons.north_east, '/odeme'),
    if (kasa) _gider,
    if (depo && uretim) _malzeme,
    if (depo) _fire,
    if (depo) _sayim,
  ];
}
