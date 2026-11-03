-- =====================================================================
-- Raporlar (10. hafta)
--
-- rapor_ozet(baslangic, bitis): verilen tarih aralığının özetini tek JSON olarak
-- döndürür. Yalnızca yönetici çağırabilir (alış fiyatı ve kâr içerir).
--
-- Kâr hesabı:
--   * KDV hariç yapılır (KDV işletmenin geliri değildir).
--   * Satış tutarı: kalem tutarı, fişin genel iskontosu kalemlere orantılı dağıtılarak.
--   * Maliyet: satılan miktar × ürünün alış fiyatı (ürün kartındaki güncel fiyat).
--   * İadeler satıştan düşülür; iptal edilen işlemler hesaba katılmaz.
--   * Ürünsüz (sadece tutar) satışların maliyeti bilinmediği için kâra katılmaz,
--     ayrıca gösterilir.
--   * Tahmini net kâr = brüt kâr − giderler.
-- =====================================================================

create function rapor_ozet(p_baslangic date, p_bitis date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_bas timestamptz := p_baslangic::timestamp at time zone 'Europe/Istanbul';
  v_bit timestamptz := (p_bitis + 1)::timestamp at time zone 'Europe/Istanbul';
  v_sonuc jsonb;
begin
  if aktif_rol() is distinct from 'patron' then
    raise exception 'Raporları yalnızca yönetici görebilir';
  end if;

  with islemler as (
    select i.*,
           case when i.ara_toplam > 0 then i.genel_toplam / i.ara_toplam else 1 end as iskonto_orani,
           case when i.tip in ('satis', 'alis') then 1 else -1 end as yon
    from islem i
    where i.firma_id = v_firma and i.durum = 'aktif' and i.tarih >= v_bas and i.tarih < v_bit
  ), satis_kalemleri as (
    select k.urun_id, u.ad, i.yon * k.miktar as miktar,
           i.yon * k.satir_toplam * i.iskonto_orani as tutar,
           i.yon * k.satir_toplam * i.iskonto_orani * 100 / (100 + k.kdv_orani) as net_tutar,
           i.yon * k.miktar * u.alis_fiyati * 100 / (100 + u.kdv_orani) as net_maliyet,
           (i.tarih at time zone 'Europe/Istanbul')::date as gun
    from islemler i
    join islem_kalemi k on k.islem_id = i.id
    join urun u on u.id = k.urun_id
    where i.tip in ('satis', 'satis_iade')
  ), kasa as (
    select k.tur, k.tutar, g.ad as gider_turu
    from kasa_hareket k
    left join gider_kategori g on g.id = k.gider_kategori_id
    where k.firma_id = v_firma and k.durum = 'aktif' and k.tarih >= v_bas and k.tarih < v_bit
  ), fireler as (
    select -h.miktar as miktar, -h.miktar * u.alis_fiyati as tutar
    from stok_hareket h
    join urun u on u.id = h.urun_id
    where h.firma_id = v_firma and h.tur = 'fire' and h.tarih >= v_bas and h.tarih < v_bit
  ), ozet as (
    select
      coalesce((select sum(yon * genel_toplam) from islemler where tip in ('satis', 'satis_iade')), 0) as satis_toplam,
      coalesce((select sum(genel_toplam) from islemler i
                where tip = 'satis' and not exists (select 1 from islem_kalemi k where k.islem_id = i.id)), 0) as urunsuz_satis,
      coalesce((select sum(yon * genel_toplam) from islemler where tip in ('alis', 'alis_iade')), 0) as alis_toplam,
      coalesce((select sum(net_tutar) from satis_kalemleri), 0) as satis_net,
      coalesce((select sum(net_maliyet) from satis_kalemleri), 0) as maliyet,
      coalesce((select sum(tutar) from kasa where tur = 'gider'), 0) as gider,
      coalesce((select sum(tutar) from kasa where tur = 'tahsilat'), 0) as nakit_giris,
      coalesce((select sum(tutar) from kasa where tur in ('odeme', 'gider')), 0) as nakit_cikis,
      coalesce((select sum(miktar) from fireler), 0) as fire_miktar,
      coalesce((select sum(tutar) from fireler), 0) as fire_tutar,
      (select count(*) from islemler where tip = 'satis') as satis_sayisi
  )
  select jsonb_build_object(
    'satis_toplam', round(o.satis_toplam, 2),
    'urunsuz_satis', round(o.urunsuz_satis, 2),
    'alis_toplam', round(o.alis_toplam, 2),
    'satis_net', round(o.satis_net, 2),
    'maliyet', round(o.maliyet, 2),
    'brut_kar', round(o.satis_net - o.maliyet, 2),
    'gider', round(o.gider, 2),
    'tahmini_kar', round(o.satis_net - o.maliyet - o.gider, 2),
    'nakit_giris', round(o.nakit_giris, 2),
    'nakit_cikis', round(o.nakit_cikis, 2),
    'fire_miktar', round(o.fire_miktar, 3),
    'fire_tutar', round(o.fire_tutar, 2),
    'satis_sayisi', o.satis_sayisi,
    'gider_turleri', coalesce((
      select jsonb_agg(jsonb_build_object('ad', ad, 'tutar', round(t, 2)) order by t desc)
      from (select coalesce(gider_turu, 'Diğer') as ad, sum(tutar) as t from kasa where tur = 'gider' group by 1) g
    ), '[]'::jsonb),
    'en_cok_satanlar', coalesce((
      select jsonb_agg(jsonb_build_object('ad', ad, 'miktar', round(m, 3), 'tutar', round(t, 2), 'kar', round(n - c, 2)) order by t desc)
      from (
        select ad, sum(miktar) as m, sum(tutar) as t, sum(net_tutar) as n, sum(net_maliyet) as c
        from satis_kalemleri group by urun_id, ad order by sum(tutar) desc limit 5
      ) s
    ), '[]'::jsonb),
    -- Dönemden bağımsız, şu anki stok değeri (alış fiyatıyla, KDV dahil)
    'stok_degeri', coalesce((
      select round(sum(greatest(s.miktar, 0) * u.alis_fiyati), 2)
      from urun_stok s join urun u on u.id = s.urun_id
      where u.firma_id = v_firma and u.aktif
    ), 0)
  ) into v_sonuc
  from ozet o;

  return v_sonuc;
end $$;

revoke execute on function rapor_ozet(date, date) from public, anon;
grant execute on function rapor_ozet(date, date) to authenticated;
