-- Şemayı tamamen kaldırır (yarım kalan kurulumu temizlemek için).
-- ⚠️ TÜM VERİLER SİLİNİR. Sadece geliştirme aşamasında kullanın.
-- Ardından migrations/ altındaki dosyaları sırasıyla yeniden çalıştırın.

drop table if exists
  personel_maas, personel, malzeme_cikis, cari_acilis, kasa_acilis, denetim_kaydi, urun_eslestirme, sayim_kalemi, sayim, kasa_hareket, gider_kategori,
  stok_hareket, islem_kalemi, islem, cari, lot, urun_barkod, urun, kategori,
  cihaz_token, kullanici, calisan_rolu, firma
cascade;

drop function if exists
  aktif_firma_id, aktif_rol, metin_normalize, _stok_cikis, islem_kaydet, islem_iptal,
  fire_kaydet, sayim_tamamla, barkod_bul, urun_eslestir, eslestirme_ogren,
  kullanici_limit_kontrol, denetim_yaz, islem_gorebilir, _acilis_stok, acilis_stok, acilis_bakiye,
  acilis_kasa, urun_aktar, cari_aktar, kurulum_durumu, kurulum_bitir,
  malzeme_cikis_kaydet, malzeme_cikis_iptal, urun_tur_kontrol, yetki, kullanici_rol_bagi, personel_gider_turu, kdv_ozet, nakit_akisi, stok_degeri,
  _eksi_kontrol, _kilitle, fire_geri_al, sayim_geri_al, islem_iptal_geri_al, kasa_iptal_geri_al,
  malzeme_iptal_geri_al, aktarim_geri_al, kasa_iptal, sayim_vazgec, rapor_ozet, iade_kaydet
cascade;

drop type if exists
  kullanici_rol, cari_tip, urun_birim, islem_tip, kayit_durum, odeme_yontemi,
  kasa_tur, hareket_tur, fire_neden, sayim_durum, urun_tur, personel_odeme_turu
cascade;
