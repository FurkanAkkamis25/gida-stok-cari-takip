-- =====================================================================
-- Rol bazlı gizlilik (5. hafta)
--
-- İlk şemada fiyatlar yalnızca urun_gorunum görünümünde gizleniyordu;
-- urun tablosunu doğrudan sorgulayan bir kullanıcı fiyatları görebiliyordu.
-- Bu dosya kuralı veritabanı seviyesine taşır:
--
--   Patron        : her şeyi görür
--   Satış elemanı : satış fiyatını ve satış/satış iadesi işlemlerini görür;
--                   alış fiyatını ve alış işlemlerini göremez (kâr hesaplanamaz)
--   Depocu        : alış işlemlerini (irsaliyeden kendisi girdiği için fiyatlarıyla)
--                   görür; satış fiyatını, satış işlemlerini ve kasayı göremez
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Ürün fiyatları: tablo seviyesinde kolon yetkisi
-- ---------------------------------------------------------------------
revoke select on urun from authenticated;
grant select (id, firma_id, kategori_id, ad, birim, kdv_orani, kritik_stok,
              skt_takibi, sik_kullanilan, aktif, olusturma)
  on urun to authenticated;

-- Fiyatlar artık yalnızca bu görünümden, role göre okunur. Görünüm sahibinin
-- yetkisiyle çalışır (security_invoker = false), bu yüzden firma filtresi açıkça yazılır.
drop view urun_gorunum;
create view urun_gorunum with (security_invoker = false) as
select u.id, u.firma_id, u.kategori_id, u.ad, u.birim, u.kdv_orani,
       case when aktif_rol() = 'patron' then u.alis_fiyati end as alis_fiyati,
       case when aktif_rol() in ('patron', 'satis') then u.satis_fiyati end as satis_fiyati,
       u.kritik_stok, u.skt_takibi, u.sik_kullanilan, u.aktif,
       coalesce((select sum(h.miktar) from stok_hareket h where h.urun_id = u.id), 0) as stok
from urun u
where u.firma_id = aktif_firma_id();

revoke all on urun_gorunum from anon, authenticated;
grant select on urun_gorunum to authenticated;

-- ---------------------------------------------------------------------
-- 2) İşlemler: rol yalnızca kendi işlem türlerini görür
-- ---------------------------------------------------------------------
create function islem_gorebilir(p_tip islem_tip) returns boolean
language sql stable security definer set search_path = public as $$
  select case aktif_rol()
           when 'patron' then true
           when 'satis'  then p_tip in ('satis', 'satis_iade')
           when 'depo'   then p_tip in ('alis', 'alis_iade')
           else false
         end
$$;
revoke execute on function islem_gorebilir(islem_tip) from public, anon;
grant execute on function islem_gorebilir(islem_tip) to authenticated;

drop policy islem_oku on islem;
create policy islem_oku on islem for select
  using (firma_id = aktif_firma_id() and islem_gorebilir(tip));

-- Kalem ve kalemlere bağlı stok hareketleri, işlemin kendisi görülebiliyorsa görülür
drop policy islem_kalemi_oku on islem_kalemi;
create policy islem_kalemi_oku on islem_kalemi for select
  using (firma_id = aktif_firma_id()
         and exists (select 1 from islem i where i.id = islem_kalemi.islem_id));

-- ---------------------------------------------------------------------
-- 3) Cari bakiyeye "aktif" bilgisi (pasif cariler listede gizlenebilsin)
-- ---------------------------------------------------------------------
create or replace view cari_bakiye with (security_invoker = true) as
with hareketler as (
  select i.cari_id,
         case i.tip when 'satis' then i.genel_toplam
                    when 'alis_iade' then i.genel_toplam
                    else -i.genel_toplam end as tutar,
         i.vade_tarihi
  from islem i
  where i.durum = 'aktif' and i.cari_id is not null
  union all
  select k.cari_id,
         case k.tur when 'tahsilat' then -k.tutar else k.tutar end,
         null
  from kasa_hareket k
  where k.durum = 'aktif' and k.cari_id is not null
)
select c.id as cari_id, c.firma_id, c.tip, c.ad, c.telefon,
       coalesce(sum(h.tutar), 0) as bakiye,
       min(h.vade_tarihi) filter (where h.vade_tarihi is not null) as en_yakin_vade,
       c.aktif
from cari c
left join hareketler h on h.cari_id = c.id
group by c.id;
