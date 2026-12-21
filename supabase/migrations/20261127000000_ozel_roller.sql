-- =====================================================================
-- Özel çalışan rolleri (garson, usta, şube müdürü, muhasebeci...)
--
-- Yönetici kendi rolünü adlandırır ve yetkilerini seçer. Hazır roller
-- (patron, satis, depo) aynen çalışır. Tüm denetim yetki() üzerinden sunucudadır;
-- tanınmayan rol hiçbir yetki almaz.
--
--   satis        satış ve satış iadesi; satış fiyatlarını görür
--   kasa         tahsilat, ödeme, gider; kasa defteri ve cari bakiyeler
--   depo         mal kabul, fire, sayım, malzeme çıkışı
--   alis_fiyati  alış fiyatları
--   rapor        kâr ve dönem raporları
--   urun         ürün kartı ve fiyat değiştirme, arşivleme
--   iptal        işlem, kasa ve malzeme çıkışı iptali, iptali geri alma
--   personel     personel kartları, maaş ve avans
-- Çalışan yönetimi, ilk kurulum ve silme yalnızca yöneticidedir; devredilemez.
-- =====================================================================

alter type kullanici_rol add value if not exists 'ozel';

create table calisan_rolu (
  id        uuid primary key default gen_random_uuid(),
  firma_id  uuid not null references firma(id) on delete cascade,
  ad        text not null check (trim(ad) <> ''),
  yetkiler  text[] not null default '{}'
            check (yetkiler <@ array['satis', 'kasa', 'depo', 'alis_fiyati', 'rapor', 'urun', 'iptal', 'personel'])
);
create unique index calisan_rolu_ad on calisan_rolu (firma_id, metin_normalize(ad));

alter table kullanici add column rol_id uuid references calisan_rolu(id);
alter table kullanici add constraint ozel_rol_secili check ((rol::text = 'ozel') = (rol_id is not null));

-- Hazır role dönünce özel rol bağı kalkar; başka firmanın rolü bağlanamaz
create function kullanici_rol_bagi() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.rol::text <> 'ozel' then
    new.rol_id := null;
  elsif not exists (select 1 from calisan_rolu where id = new.rol_id and firma_id = new.firma_id) then
    raise exception 'Rol bulunamadı';
  end if;
  return new;
end $$;
revoke execute on function kullanici_rol_bagi() from public, anon, authenticated;
create trigger kullanici_rol_bagi before insert or update on kullanici
  for each row execute function kullanici_rol_bagi();

alter table calisan_rolu enable row level security;
create policy calisan_rolu_oku on calisan_rolu for select using (firma_id = aktif_firma_id());
create policy calisan_rolu_yonet on calisan_rolu for all
  using (firma_id = aktif_firma_id() and aktif_rol() = 'patron')
  with check (firma_id = aktif_firma_id() and aktif_rol() = 'patron');
revoke all on calisan_rolu from anon, authenticated;
grant select, insert, update, delete on calisan_rolu to authenticated;

create function yetki(p text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((
    select case k.rol::text
             when 'patron' then true
             when 'satis'  then p in ('satis', 'kasa')
             when 'depo'   then p = 'depo'
             when 'ozel'   then p = any (r.yetkiler)
             else false
           end
    from kullanici k
    left join calisan_rolu r on r.id = k.rol_id
    where k.id = auth.uid() and k.aktif
  ), false)
$$;
revoke execute on function yetki(text) from public, anon;
grant execute on function yetki(text) to authenticated;

-- ---------------------------------------------------------------------
-- Kurallar rol yerine yetkiye bağlanır
-- ---------------------------------------------------------------------
create or replace function islem_gorebilir(p_tip islem_tip) returns boolean
language sql stable security definer set search_path = public as $$
  select case when p_tip in ('satis', 'satis_iade') then yetki('satis') else yetki('depo') end
$$;

create or replace view urun_gorunum with (security_invoker = false) as
select u.id, u.firma_id, u.kategori_id, u.ad, u.birim, u.kdv_orani,
       case when yetki('alis_fiyati') then u.alis_fiyati end as alis_fiyati,
       case when yetki('satis') or yetki('urun') then u.satis_fiyati end as satis_fiyati,
       u.kritik_stok, u.skt_takibi, u.sik_kullanilan, u.aktif,
       coalesce((select sum(h.miktar) from stok_hareket h where h.urun_id = u.id), 0) as stok,
       u.tur
from urun u
where u.firma_id = aktif_firma_id();

drop policy urun_guncelle on urun;
create policy urun_guncelle on urun for update
  using (firma_id = aktif_firma_id() and yetki('urun'))
  with check (firma_id = aktif_firma_id());
drop policy kasa_hareket_oku on kasa_hareket;
create policy kasa_hareket_oku on kasa_hareket for select
  using (firma_id = aktif_firma_id() and yetki('kasa'));
drop policy kasa_hareket_ekle on kasa_hareket;
create policy kasa_hareket_ekle on kasa_hareket for insert
  with check (firma_id = aktif_firma_id() and yetki('kasa') and islem_id is null);
drop policy kasa_acilis_oku on kasa_acilis;
create policy kasa_acilis_oku on kasa_acilis for select
  using (firma_id = aktif_firma_id() and yetki('kasa'));
drop policy cari_acilis_oku on cari_acilis;
create policy cari_acilis_oku on cari_acilis for select using (
  firma_id = aktif_firma_id() and yetki('kasa')
  and (aktif_rol() = 'patron'
       or exists (select 1 from cari c where c.id = cari_id
                  and case c.tip when 'musteri' then yetki('satis') else yetki('depo') end)));
drop policy malzeme_cikis_oku on malzeme_cikis;
create policy malzeme_cikis_oku on malzeme_cikis for select
  using (firma_id = aktif_firma_id() and yetki('depo'));

-- Fonksiyonlardaki rol denetimi yerinde değiştirilir; beklenen metin bulunamazsa göç durur
create or replace function pg_temp.degistir(p_fn text, p_eski text, p_yeni text) returns void
language plpgsql as $$
declare
  v_oid oid;
  v_tanim text;
begin
  select p.oid into strict v_oid from pg_proc p
   where p.proname = p_fn and p.pronamespace = 'public'::regnamespace;
  v_tanim := pg_get_functiondef(v_oid);
  if position(p_eski in v_tanim) = 0 then
    raise exception '%: beklenen denetim bulunamadı', p_fn;
  end if;
  execute replace(v_tanim, p_eski, p_yeni);
end $$;

select pg_temp.degistir('islem_kaydet', 'v_rol not in (''patron'', ''satis'')', 'not yetki(''satis'')');
select pg_temp.degistir('islem_kaydet', 'v_rol not in (''patron'', ''depo'')', 'not yetki(''depo'')');
select pg_temp.degistir('fire_kaydet', 'aktif_rol() not in (''patron'', ''depo'')', 'not yetki(''depo'')');
select pg_temp.degistir('sayim_tamamla', 'aktif_rol() not in (''patron'', ''depo'')', 'not yetki(''depo'')');
select pg_temp.degistir('sayim_vazgec', 'aktif_rol() not in (''patron'', ''depo'')', 'not yetki(''depo'')');
select pg_temp.degistir('malzeme_cikis_kaydet', 'aktif_rol() is null or aktif_rol() not in (''patron'', ''depo'')', 'not yetki(''depo'')');
select pg_temp.degistir('islem_iptal', 'aktif_rol() is distinct from ''patron''', 'not yetki(''iptal'')');
select pg_temp.degistir('kasa_iptal', 'aktif_rol() is distinct from ''patron''', 'not yetki(''iptal'') or not yetki(''kasa'')');
select pg_temp.degistir('malzeme_cikis_iptal', 'aktif_rol() is distinct from ''patron''', 'not yetki(''iptal'') or not yetki(''depo'')');
select pg_temp.degistir('rapor_ozet', 'aktif_rol() is distinct from ''patron''', 'not yetki(''rapor'')');
-- Göremediği türdeki işlemi kimliğini bilerek de iptal edemez
select pg_temp.degistir('islem_iptal', 'where id = p_islem and firma_id = v_firma and durum = ''aktif'';',
                        'where id = p_islem and firma_id = v_firma and durum = ''aktif'' and islem_gorebilir(tip);');
