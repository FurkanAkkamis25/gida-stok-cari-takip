-- =====================================================================
-- Cari listesinde "son işleme göre" sıralama: cari_bakiye'ye son işlem zamanı eklenir
-- (iptal edilen işlemler ve açılış bakiyesi sayılmaz)
-- =====================================================================
create or replace view cari_bakiye with (security_invoker = true) as
with hareketler as (
  select i.cari_id,
         case i.tip when 'satis' then i.genel_toplam
                    when 'alis_iade' then i.genel_toplam
                    else -i.genel_toplam end as tutar,
         i.tarih
  from islem i
  where i.durum = 'aktif' and i.cari_id is not null
  union all
  select k.cari_id, case k.tur when 'tahsilat' then -k.tutar else k.tutar end, k.tarih
  from kasa_hareket k
  where k.durum = 'aktif' and k.cari_id is not null
  union all
  select a.cari_id, a.tutar, null::timestamptz from cari_acilis a
), toplam as (
  select cari_id, sum(tutar) as tutar, max(tarih) as son_islem from hareketler group by cari_id
), acik as (
  select cari_id,
         min(vade_tarihi) as en_yakin_vade,
         coalesce(sum(acik_tutar) filter (where vade_tarihi < current_date), 0) as geciken_tutar
  from cari_fatura_durumu
  where acik_tutar > 0
  group by cari_id
)
select c.id as cari_id, c.firma_id, c.tip, c.ad, c.telefon,
       coalesce(t.tutar, 0) as bakiye,
       a.en_yakin_vade,
       c.aktif,
       coalesce(a.geciken_tutar, 0) as geciken_tutar,
       t.son_islem
from cari c
left join toplam t on t.cari_id = c.id
left join acik a on a.cari_id = c.id;
