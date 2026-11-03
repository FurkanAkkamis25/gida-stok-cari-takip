-- =====================================================================
-- Vade takibi: FIFO mahsup (7. hafta)
--
-- Önceki cari_bakiye görünümü carinin "en yakın vadesini" tüm satışlardan
-- alıyordu; ödenmiş eski satışların vadesi de "geciken" sayılabiliyordu.
--
-- Yeni kural (FIFO mahsup): yapılan ödemeler önce EN ESKİ borçtan düşülür.
-- Bu yüzden carinin kalan borcu, en yeni faturalarının açık kısmıdır.
--
--   Örnek: 100 ₺ (vadesi geçmiş) + 200 ₺ (vadesi gelmemiş) satış, 120 ₺ tahsilat
--          -> 100 ₺'lik fatura kapanır, 200 ₺'liğin 180 ₺'si açık kalır
--          -> geciken tutar 0, en yakın açık vade = ikinci faturanın vadesi
--
-- Peşin ödenen kısım (satışla birlikte alınan para) zaten o faturaya aittir;
-- faturanın açık tutarı "genel toplam - peşin" ile başlar.
-- =====================================================================

-- Faturaların (satış/alış) açık kalan kısmı
create view cari_fatura_durumu with (security_invoker = true) as
with pesin as (
  select islem_id, sum(tutar) as tutar
  from kasa_hareket
  where durum = 'aktif' and islem_id is not null
  group by islem_id
), fatura as (
  select i.id as islem_id, i.firma_id, i.cari_id, i.tip, i.tarih, i.vade_tarihi,
         i.genel_toplam - coalesce(p.tutar, 0) as borc_tutari
  from islem i
  left join pesin p on p.islem_id = i.id
  where i.durum = 'aktif' and i.cari_id is not null and i.tip in ('satis', 'alis')
), hareketler as (
  select i.cari_id,
         case i.tip when 'satis' then i.genel_toplam
                    when 'alis_iade' then i.genel_toplam
                    else -i.genel_toplam end as tutar
  from islem i
  where i.durum = 'aktif' and i.cari_id is not null
  union all
  select k.cari_id, case k.tur when 'tahsilat' then -k.tutar else k.tutar end
  from kasa_hareket k
  where k.durum = 'aktif' and k.cari_id is not null
), bakiye as (
  select cari_id, sum(tutar) as bakiye from hareketler group by cari_id
), sirali as (
  select f.*,
         -- Satışlar pozitif (alacak), alışlar negatif (borç) bakiye oluşturur
         case f.tip when 'satis' then greatest(b.bakiye, 0) else greatest(-b.bakiye, 0) end as kalan_borc,
         -- En yeniden eskiye birikimli toplam: kalan borç en yeni faturalardan oluşur
         sum(f.borc_tutari) over (partition by f.cari_id, f.tip
                                  order by f.tarih desc, f.islem_id
                                  rows unbounded preceding) as birikimli
  from fatura f
  join bakiye b on b.cari_id = f.cari_id
)
select islem_id, firma_id, cari_id, tip, tarih, vade_tarihi, borc_tutari,
       round(greatest(0, least(borc_tutari, kalan_borc - (birikimli - borc_tutari))), 2) as acik_tutar
from sirali;

-- Cari bakiye: en_yakin_vade artık yalnızca AÇIK faturalardan; geciken_tutar eklendi
create or replace view cari_bakiye with (security_invoker = true) as
with hareketler as (
  select i.cari_id,
         case i.tip when 'satis' then i.genel_toplam
                    when 'alis_iade' then i.genel_toplam
                    else -i.genel_toplam end as tutar
  from islem i
  where i.durum = 'aktif' and i.cari_id is not null
  union all
  select k.cari_id, case k.tur when 'tahsilat' then -k.tutar else k.tutar end
  from kasa_hareket k
  where k.durum = 'aktif' and k.cari_id is not null
), acik as (
  select cari_id,
         min(vade_tarihi) as en_yakin_vade,
         coalesce(sum(acik_tutar) filter (where vade_tarihi < current_date), 0) as geciken_tutar
  from cari_fatura_durumu
  where acik_tutar > 0
  group by cari_id
)
select c.id as cari_id, c.firma_id, c.tip, c.ad, c.telefon,
       coalesce((select sum(h.tutar) from hareketler h where h.cari_id = c.id), 0) as bakiye,
       a.en_yakin_vade,
       c.aktif,
       coalesce(a.geciken_tutar, 0) as geciken_tutar
from cari c
left join acik a on a.cari_id = c.id;

grant select on cari_fatura_durumu, cari_bakiye to authenticated;
revoke all on cari_fatura_durumu, cari_bakiye from anon;
