-- =====================================================================
-- Çalışan silme
-- Çalışanın giriş hesabı silinir (e-postası başkasına verilebilir), ama
-- yaptığı işlemlerde "kim yaptı" bilgisi kalsın diye kaydı işaretlenerek saklanır.
-- Listelerde görünmez, lisans limitine sayılmaz, yeniden açılamaz.
-- =====================================================================
alter table kullanici add column silinme timestamptz;
alter table kullanici add constraint silinen_aktif_olamaz check (silinme is null or not aktif);
