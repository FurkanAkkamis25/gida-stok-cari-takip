-- Şemayı tamamen kaldırır (yarım kalan kurulumu temizlemek için).
-- ⚠️ TÜM VERİLER SİLİNİR. Sadece geliştirme aşamasında kullanın.
-- Ardından migrations/ altındaki dosyaları sırasıyla yeniden çalıştırın.

drop table if exists
  denetim_kaydi, urun_eslestirme, sayim_kalemi, sayim, kasa_hareket, gider_kategori,
  stok_hareket, islem_kalemi, islem, cari, lot, urun_barkod, urun, kategori,
  cihaz_token, kullanici, firma
cascade;

drop function if exists
  aktif_firma_id, aktif_rol, metin_normalize, _stok_cikis, islem_kaydet, islem_iptal,
  fire_kaydet, sayim_tamamla, barkod_bul, urun_eslestir, eslestirme_ogren,
  kullanici_limit_kontrol, denetim_yaz, islem_gorebilir
cascade;

drop type if exists
  kullanici_rol, cari_tip, urun_birim, islem_tip, kayit_durum, odeme_yontemi,
  kasa_tur, hareket_tur, fire_neden, sayim_durum
cascade;
