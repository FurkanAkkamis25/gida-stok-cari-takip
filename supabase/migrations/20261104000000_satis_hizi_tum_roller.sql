-- =====================================================================
-- Satış hızı tüm roller için (9. hafta)
--
-- urun_satis_hizi çağıranın yetkileriyle çalışıyordu. Depocu satış işlemlerini
-- göremediği için (rol bazlı gizlilik) onun için satış hızı 0 çıkıyor, SKT risk
-- analizi ve sipariş önerisi yanlış hesaplanıyordu.
--
-- Satış hızı fiyat veya müşteri bilgisi içermeyen, ürün başına günlük ortalama
-- adettir; tüm rollere açılabilir. Görünüm artık sahibinin yetkisiyle çalışır,
-- bu yüzden firma filtresi açıkça yazılır.
-- =====================================================================

create or replace view urun_satis_hizi with (security_invoker = false) as
with gunluk as (
  select h.urun_id, (h.tarih at time zone 'Europe/Istanbul')::date as gun,
         -sum(h.miktar) as satilan
  from stok_hareket h
  join islem_kalemi k on k.id = h.islem_kalemi_id
  join islem i on i.id = k.islem_id and i.durum = 'aktif'
  where h.tur = 'satis' and h.tarih >= now() - interval '30 days'
    and h.firma_id = aktif_firma_id()
  group by 1, 2
), gunler as (
  select d::date as gun
  from generate_series(current_date - 29, current_date, interval '1 day') d
)
select u.id as urun_id, u.firma_id,
       round(sum(coalesce(g.satilan, 0) * power(0.9, current_date - d.gun))
             / sum(power(0.9, current_date - d.gun)), 3) as gunluk_hiz
from urun u
cross join gunler d
left join gunluk g on g.urun_id = u.id and g.gun = d.gun
where u.firma_id = aktif_firma_id()
group by u.id;

revoke all on urun_satis_hizi from anon;
grant select on urun_satis_hizi to authenticated;
