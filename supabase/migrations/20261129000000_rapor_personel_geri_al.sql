-- =====================================================================
-- Personel ve maaş, ayrıntılı raporlar, geri alma
--
--   1) Personel kartı, tarihli maaş, maaş / avans / prim ödemesi (kasadan çıkar)
--   2) Raporlar: KDV özeti, nakit akışı, stok değeri
--   3) Geri alma: fire, sayım, iptal edilmiş işlem / kasa kaydı / malzeme çıkışı, dosya aktarımı
-- =====================================================================

-- 1) Personel ---------------------------------------------------------
create table personel (
  id         uuid primary key default gen_random_uuid(),
  firma_id   uuid not null references firma(id) on delete cascade,
  ad         text not null check (trim(ad) <> ''),
  gorev      text,
  telefon    text,
  ise_giris  date,
  aktif      boolean not null default true,
  olusturma  timestamptz not null default now()
);
create index on personel (firma_id);

-- Maaş geçmişi: yeni maaş eskisini silmez, geçerli olduğu aydan itibaren uygulanır
create table personel_maas (
  id           uuid primary key default gen_random_uuid(),
  firma_id     uuid not null references firma(id) on delete cascade,
  personel_id  uuid not null references personel(id) on delete cascade,
  tutar        numeric(14,2) not null check (tutar >= 0),
  gecerli      date not null check (extract(day from gecerli) = 1),
  unique (personel_id, gecerli)
);
create index on personel_maas (firma_id);

create type personel_odeme_turu as enum ('maas', 'avans', 'prim');
alter table kasa_hareket add column personel_id uuid references personel(id);
alter table kasa_hareket add column personel_tur personel_odeme_turu;
alter table kasa_hareket add column personel_donem date;
alter table kasa_hareket add constraint personel_odemesi check (
  (personel_id is null and personel_tur is null and personel_donem is null)
  or (personel_id is not null and personel_tur is not null and personel_donem is not null
      and extract(day from personel_donem) = 1 and tur = 'gider' and islem_id is null));
create index on kasa_hareket (personel_id);

alter table personel enable row level security;
alter table personel_maas enable row level security;
create policy personel_yonet on personel for all
  using (firma_id = aktif_firma_id() and yetki('personel'))
  with check (firma_id = aktif_firma_id() and yetki('personel'));
create policy personel_maas_yonet on personel_maas for all
  using (firma_id = aktif_firma_id() and yetki('personel'))
  with check (firma_id = aktif_firma_id() and yetki('personel'));
revoke all on personel, personel_maas from anon, authenticated;
grant select, insert, update, delete on personel, personel_maas to authenticated;
create trigger firma_tutarliligi before insert or update on personel_maas
  for each row execute function firma_tutarliligi('personel_id:personel');
create trigger firma_tutarliligi_personel before insert or update on kasa_hareket
  for each row execute function firma_tutarliligi('personel_id:personel');
create trigger denetim after update or delete on personel_maas for each row execute function denetim_yaz();

-- Maaş ödemeleri kasada gider görünür ama tutarını yalnızca personel yetkisi olan görür
drop policy kasa_hareket_oku on kasa_hareket;
create policy kasa_hareket_oku on kasa_hareket for select using (
  firma_id = aktif_firma_id()
  and case when personel_id is null then yetki('kasa') else yetki('personel') end);
drop policy kasa_hareket_ekle on kasa_hareket;
create policy kasa_hareket_ekle on kasa_hareket for insert with check (
  firma_id = aktif_firma_id() and islem_id is null
  and case when personel_id is null then yetki('kasa') else yetki('personel') end);

-- Türü seçilmeyen personel ödemesi "Personel" giderine yazılır
create function personel_gider_turu() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.personel_id is not null and new.gider_kategori_id is null then
    insert into gider_kategori (firma_id, ad) values (new.firma_id, 'Personel') on conflict (firma_id, ad) do nothing;
    select id into new.gider_kategori_id from gider_kategori where firma_id = new.firma_id and ad = 'Personel';
  end if;
  return new;
end $$;
revoke execute on function personel_gider_turu() from public, anon, authenticated;
create trigger a_personel_gider_turu before insert on kasa_hareket
  for each row execute function personel_gider_turu();

-- 2) Raporlar ---------------------------------------------------------
create function kdv_ozet(p_baslangic date, p_bitis date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_bas timestamptz := p_baslangic::timestamp at time zone 'Europe/Istanbul';
  v_bit timestamptz := (p_bitis + 1)::timestamp at time zone 'Europe/Istanbul';
begin
  if not yetki('rapor') then raise exception 'Raporları görme yetkiniz yok'; end if;
  return (
    with islemler as (
      select i.*, case when i.ara_toplam > 0 then i.genel_toplam / i.ara_toplam else 1 end as oran,
             case when i.tip in ('satis', 'alis') then 1 else -1 end as yon,
             i.tip in ('satis', 'satis_iade') as satis_mi
      from islem i
      where i.firma_id = v_firma and i.durum = 'aktif' and i.tarih >= v_bas and i.tarih < v_bit
    ), kalem as (
      select k.kdv_orani, i.satis_mi, i.yon * k.satir_toplam * i.oran as brut
      from islemler i join islem_kalemi k on k.islem_id = i.id
    ), satir as (
      select kdv_orani as oran,
             round(coalesce(sum(brut * 100 / (100 + kdv_orani)) filter (where satis_mi), 0), 2) as satis_matrah,
             round(coalesce(sum(brut * kdv_orani / (100 + kdv_orani)) filter (where satis_mi), 0), 2) as satis_kdv,
             round(coalesce(sum(brut * 100 / (100 + kdv_orani)) filter (where not satis_mi), 0), 2) as alis_matrah,
             round(coalesce(sum(brut * kdv_orani / (100 + kdv_orani)) filter (where not satis_mi), 0), 2) as alis_kdv
      from kalem group by kdv_orani
    )
    select jsonb_build_object(
      'satirlar', coalesce((select jsonb_agg(to_jsonb(s) order by s.oran) from satir s), '[]'::jsonb),
      'urunsuz_satis', coalesce((select sum(yon * genel_toplam) from islemler i where satis_mi
        and not exists (select 1 from islem_kalemi k where k.islem_id = i.id)), 0),
      'urunsuz_alis', coalesce((select sum(yon * genel_toplam) from islemler i where not satis_mi
        and not exists (select 1 from islem_kalemi k where k.islem_id = i.id)), 0)));
end $$;

create function nakit_akisi(p_baslangic date, p_bitis date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_bas timestamptz := p_baslangic::timestamp at time zone 'Europe/Istanbul';
  v_bit timestamptz := (p_bitis + 1)::timestamp at time zone 'Europe/Istanbul';
begin
  if not yetki('rapor') then raise exception 'Raporları görme yetkiniz yok'; end if;
  return (
    with h as (
      select (k.tarih at time zone 'Europe/Istanbul')::date as gun, k.yontem, k.tutar, k.tur = 'tahsilat' as giris,
             case when k.tur = 'tahsilat' then 'Tahsilat'
                  when k.tur = 'odeme' then 'Ödeme'
                  else coalesce(g.ad, 'Diğer gider') end as ad
      from kasa_hareket k
      left join gider_kategori g on g.id = k.gider_kategori_id
      where k.firma_id = v_firma and k.durum = 'aktif' and k.tarih >= v_bas and k.tarih < v_bit
    )
    select jsonb_build_object(
      'gunler', coalesce((select jsonb_agg(to_jsonb(x) order by x.gun desc) from (
        select gun, coalesce(sum(tutar) filter (where giris), 0) as giris,
               coalesce(sum(tutar) filter (where not giris), 0) as cikis
        from h group by gun) x), '[]'::jsonb),
      'turler', coalesce((select jsonb_agg(to_jsonb(x) order by x.giris desc, x.tutar desc) from (
        select ad, giris, sum(tutar) as tutar from h group by ad, giris) x), '[]'::jsonb),
      'yontemler', coalesce((select jsonb_agg(to_jsonb(x) order by x.yontem) from (
        select yontem, coalesce(sum(tutar) filter (where giris), 0) as giris,
               coalesce(sum(tutar) filter (where not giris), 0) as cikis
        from h group by yontem) x), '[]'::jsonb)));
end $$;

create function stok_degeri() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not yetki('rapor') then raise exception 'Raporları görme yetkiniz yok'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.deger desc, x.ad) from (
      select u.ad, u.birim, s.miktar, u.alis_fiyati as alis, u.satis_fiyati as satis,
             round(greatest(s.miktar, 0) * u.alis_fiyati, 2) as deger
      from urun u
      join lateral (select coalesce(sum(miktar), 0) as miktar from stok_hareket h where h.urun_id = u.id) s on true
      where u.firma_id = aktif_firma_id() and u.aktif and u.tur <> 'uretim' and s.miktar <> 0) x), '[]'::jsonb);
end $$;

-- 3) Geri alma --------------------------------------------------------
alter table stok_hareket add column geri_alindi timestamptz;
alter type sayim_durum add value if not exists 'geri_alindi';

-- Stok girişinin geri alınması stoğu ya da partiyi eksiye düşürmesin
create function _eksi_kontrol(p_firma uuid, p_urunler uuid[]) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_ad text;
begin
  if (select eksi_stok_izni from firma where id = p_firma) then return; end if;
  select u.ad into v_ad from urun u
   where u.id = any (p_urunler)
     and ((select coalesce(sum(miktar), 0) from stok_hareket where urun_id = u.id) < 0
       or exists (select 1 from stok_hareket where urun_id = u.id and lot_id is not null
                  group by lot_id having sum(miktar) < 0))
   limit 1;
  if v_ad is not null then
    raise exception '%: stok bu arada değiştiği için geri alınamaz, stok eksiye düşer.', v_ad;
  end if;
end $$;
revoke execute on function _eksi_kontrol(uuid, uuid[]) from public, anon, authenticated;

create function _kilitle(p_urunler uuid[]) returns void
language sql security definer set search_path = public as $$
  select pg_advisory_xact_lock(hashtext(u::text)) from (select distinct unnest(p_urunler) as u order by 1) x
$$;
revoke execute on function _kilitle(uuid[]) from public, anon, authenticated;

-- Fire bir çağrıda birden çok partiden düşmüş olabilir; aynı andaki satırlar birlikte geri alınır
create function fire_geri_al(p_hareket uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  h stok_hareket%rowtype;
begin
  if not yetki('iptal') or not yetki('depo') then raise exception 'Geri alma yetkiniz yok'; end if;
  select * into h from stok_hareket where id = p_hareket and firma_id = v_firma and tur = 'fire';
  if not found then raise exception 'Kayıt bulunamadı'; end if;
  perform _kilitle(array[h.urun_id]);
  insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, aciklama, olusturan)
  select firma_id, urun_id, lot_id, -miktar, 'iptal', 'Fire geri alındı', auth.uid()
  from stok_hareket
  where firma_id = v_firma and urun_id = h.urun_id and tur = 'fire' and tarih = h.tarih
    and olusturan is not distinct from h.olusturan and geri_alindi is null;
  if not found then raise exception 'Bu fire zaten geri alınmış'; end if;
  update stok_hareket set geri_alindi = now()
  where firma_id = v_firma and urun_id = h.urun_id and tur = 'fire' and tarih = h.tarih
    and olusturan is not distinct from h.olusturan and geri_alindi is null;
end $$;

create function sayim_geri_al(p_sayim uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_urunler uuid[];
begin
  if not yetki('iptal') or not yetki('depo') then raise exception 'Geri alma yetkiniz yok'; end if;
  update sayim set durum = 'geri_alindi' where id = p_sayim and firma_id = v_firma and durum = 'tamamlandi';
  if not found then raise exception 'Tamamlanmış sayım bulunamadı'; end if;
  select array_agg(distinct urun_id) into v_urunler from stok_hareket where sayim_id = p_sayim;
  perform _kilitle(v_urunler);
  insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, sayim_id, aciklama, olusturan)
  select firma_id, urun_id, lot_id, -miktar, 'iptal', p_sayim, 'Sayım geri alındı', auth.uid()
  from stok_hareket where sayim_id = p_sayim and tur::text in ('sayim', 'kullanim');
  update stok_hareket set geri_alindi = now() where sayim_id = p_sayim and tur::text in ('sayim', 'kullanim');
  perform _eksi_kontrol(v_firma, v_urunler);
end $$;

-- Yanlışlıkla iptal edilen satış / alış yeniden geçerli olur
create function islem_iptal_geri_al(p_islem uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_urunler uuid[];
  v_asil uuid;
begin
  if not yetki('iptal') then raise exception 'Geri alma yetkiniz yok'; end if;
  select asil_islem_id into v_asil from islem
   where id = p_islem and firma_id = v_firma and durum = 'iptal' and islem_gorebilir(tip);
  if not found then raise exception 'İptal edilmiş işlem bulunamadı'; end if;
  -- Aradan geçen sürede aynı ürün yeniden iade edilmiş olabilir
  if v_asil is not null then raise exception 'İade iptali geri alınamaz. Asıl işlemden yeniden iade girin.'; end if;
  select array_agg(distinct urun_id) into v_urunler from islem_kalemi where islem_id = p_islem;
  perform _kilitle(v_urunler);
  update islem set durum = 'aktif', iptal_nedeni = null where id = p_islem and durum = 'iptal';
  if not found then raise exception 'İptal edilmiş işlem bulunamadı'; end if;
  delete from stok_hareket h using islem_kalemi k
   where k.islem_id = p_islem and h.islem_kalemi_id = k.id and h.tur = 'iptal';
  update kasa_hareket set durum = 'aktif', iptal_nedeni = null where islem_id = p_islem;
  perform _eksi_kontrol(v_firma, v_urunler);
end $$;

create or replace function kasa_iptal(p_hareket uuid, p_neden text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_islem uuid;
  v_personel uuid;
begin
  if not yetki('iptal') then
    raise exception 'Kasa kaydı iptali sadece yönetici tarafından yapılabilir';
  end if;
  select islem_id, personel_id into v_islem, v_personel from kasa_hareket
   where id = p_hareket and firma_id = aktif_firma_id() and durum = 'aktif';
  if not found or not yetki(case when v_personel is null then 'kasa' else 'personel' end) then
    raise exception 'Kayıt bulunamadı veya zaten iptal';
  end if;
  if v_islem is not null then
    raise exception 'Bu ödeme bir satış / alış ile birlikte kaydedildi. İşlemin kendisini iptal edin.';
  end if;
  update kasa_hareket set durum = 'iptal', iptal_nedeni = nullif(trim(p_neden), '') where id = p_hareket;
end $$;

create function kasa_iptal_geri_al(p_hareket uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not yetki('iptal') then raise exception 'Geri alma yetkiniz yok'; end if;
  update kasa_hareket set durum = 'aktif', iptal_nedeni = null
   where id = p_hareket and firma_id = aktif_firma_id() and durum = 'iptal' and islem_id is null
     and yetki(case when personel_id is null then 'kasa' else 'personel' end);
  if not found then raise exception 'İptal edilmiş kayıt bulunamadı'; end if;
end $$;

create function malzeme_iptal_geri_al(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_urunler uuid[];
begin
  if not yetki('iptal') or not yetki('depo') then raise exception 'Geri alma yetkiniz yok'; end if;
  update malzeme_cikis set durum = 'aktif', iptal_nedeni = null
   where id = p_id and firma_id = v_firma and durum = 'iptal';
  if not found then raise exception 'İptal edilmiş çıkış bulunamadı'; end if;
  select array_agg(distinct urun_id) into v_urunler from stok_hareket where cikis_id = p_id;
  perform _kilitle(v_urunler);
  delete from stok_hareket where cikis_id = p_id and tur = 'iptal';
  perform _eksi_kontrol(v_firma, v_urunler);
end $$;

-- Dosyadan yeni eklenen kayıtları siler; bu arada işlem görenlere dokunmaz
create function aktarim_geri_al(p_urunler uuid[], p_cariler uuid[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_silinecek uuid[];
  v_cari uuid[];
begin
  if aktif_rol() is distinct from 'patron' then raise exception 'Bu işlem için yetkiniz yok'; end if;
  perform _kilitle(p_urunler);
  select coalesce(array_agg(u.id), '{}') into v_silinecek from urun u
   where u.firma_id = v_firma and u.id = any (p_urunler)
     and not exists (select 1 from stok_hareket h where h.urun_id = u.id and h.tur::text <> 'acilis')
     and not exists (select 1 from islem_kalemi k where k.urun_id = u.id)
     and not exists (select 1 from sayim_kalemi k where k.urun_id = u.id);
  delete from stok_hareket where urun_id = any (v_silinecek);
  delete from urun where id = any (v_silinecek);

  select coalesce(array_agg(c.id), '{}') into v_cari from cari c
   where c.firma_id = v_firma and c.id = any (p_cariler)
     and not exists (select 1 from islem i where i.cari_id = c.id)
     and not exists (select 1 from kasa_hareket k where k.cari_id = c.id);
  delete from cari_acilis where cari_id = any (v_cari);
  delete from cari where id = any (v_cari);
  return jsonb_build_object('silinen', cardinality(v_silinecek) + cardinality(v_cari),
    'kalan', coalesce(cardinality(p_urunler), 0) + coalesce(cardinality(p_cariler), 0) - cardinality(v_silinecek) - cardinality(v_cari));
end $$;

create or replace function pg_temp.degistir(p_fn text, p_eski text, p_yeni text) returns void
language plpgsql as $$
declare
  v_oid oid;
  v_tanim text;
begin
  select p.oid into strict v_oid from pg_proc p
   where p.proname = p_fn and p.pronamespace = 'public'::regnamespace;
  v_tanim := pg_get_functiondef(v_oid);
  if position(p_eski in v_tanim) = 0 then raise exception '%: beklenen metin bulunamadı', p_fn; end if;
  execute replace(v_tanim, p_eski, p_yeni);
end $$;
select pg_temp.degistir('rapor_ozet', 'h.tur = ''fire'' and', 'h.tur = ''fire'' and h.geri_alindi is null and');
select pg_temp.degistir('rapor_ozet', 'h.tur = ''kullanim'' and', 'h.tur = ''kullanim'' and h.geri_alindi is null and');
select pg_temp.degistir('urun_aktar', 'v_atlanan text[] := ''{}'';', 'v_atlanan text[] := ''{}''; v_idler uuid[] := ''{}'';');
select pg_temp.degistir('urun_aktar', 'v_yeni := v_yeni + 1;', 'v_yeni := v_yeni + 1; v_idler := v_idler || v_urun;');
select pg_temp.degistir('urun_aktar', '''atlanan'', to_jsonb(v_atlanan)', '''atlanan'', to_jsonb(v_atlanan), ''idler'', to_jsonb(v_idler)');
select pg_temp.degistir('cari_aktar', 'v_atlanan text[] := ''{}'';', 'v_atlanan text[] := ''{}''; v_idler uuid[] := ''{}'';');
select pg_temp.degistir('cari_aktar', 'v_yeni := v_yeni + 1;', 'v_yeni := v_yeni + 1; v_idler := v_idler || v_cari;');
select pg_temp.degistir('cari_aktar', '''atlanan'', to_jsonb(v_atlanan)', '''atlanan'', to_jsonb(v_atlanan), ''idler'', to_jsonb(v_idler)');

revoke execute on function kdv_ozet(date, date), nakit_akisi(date, date), stok_degeri(), fire_geri_al(uuid),
  sayim_geri_al(uuid), islem_iptal_geri_al(uuid), kasa_iptal_geri_al(uuid), malzeme_iptal_geri_al(uuid),
  aktarim_geri_al(uuid[], uuid[]) from public, anon;
grant execute on function kdv_ozet(date, date), nakit_akisi(date, date), stok_degeri(), fire_geri_al(uuid),
  sayim_geri_al(uuid), islem_iptal_geri_al(uuid), kasa_iptal_geri_al(uuid), malzeme_iptal_geri_al(uuid),
  aktarim_geri_al(uuid[], uuid[]) to authenticated;
