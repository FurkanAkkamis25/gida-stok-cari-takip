-- =====================================================================
-- İlk kurulum: var olan işletmenin ürün, stok, veresiye ve kasa durumunu içeri alma
--
-- Açılış kayıtları satış / alış / tahsilat SAYILMAZ; raporlara girmez, yalnızca
-- stoğun, bakiyelerin ve kasanın başlangıç değerini verir.
--   1) Açılış bakiyeleri (cari_acilis) ve açılış kasası (kasa_acilis)
--   2) Bakiye / kasa görünümleri açılışı da toplar
--   3) Açılış stoku: hareket türü 'acilis', parti ve SKT ile
--   4) Toplu aktarım: urun_aktar, cari_aktar (aynı dosya ikinci kez yüklenirse çoğalmaz)
--   5) Kurulum durumu (ana sayfadaki yapılacaklar kartı)
-- Yazma işlemlerinin tümü yalnızca yöneticiye açıktır.
-- =====================================================================

-- 1 -------------------------------------------------------------------
alter type hareket_tur add value if not exists 'acilis';

alter table firma add column kurulum_tamam boolean not null default false;
-- Kullanılmakta olan işletmelere kurulum kartı gösterilmez
update firma f set kurulum_tamam = true where exists (select 1 from islem i where i.firma_id = f.id);

create table cari_acilis (
  id         uuid primary key default gen_random_uuid(),
  firma_id   uuid not null references firma(id) on delete cascade,
  cari_id    uuid not null unique references cari(id),
  -- cari_bakiye ile aynı yön: + cari bize borçlu, - biz borçluyuz
  tutar      numeric(14,2) not null check (tutar <> 0),
  tarih      timestamptz not null default now(),
  olusturan  uuid references kullanici(id)
);
create index on cari_acilis (firma_id);

create table kasa_acilis (
  id         uuid primary key default gen_random_uuid(),
  firma_id   uuid not null references firma(id) on delete cascade,
  yontem     odeme_yontemi not null,
  tutar      numeric(14,2) not null check (tutar > 0),
  tarih      timestamptz not null default now(),
  olusturan  uuid references kullanici(id),
  unique (firma_id, yontem)
);

alter table cari_acilis enable row level security;
alter table kasa_acilis enable row level security;
-- Satış elemanı yalnızca müşterilerin açılışını görür (tedarikçi hesabını göremez)
create policy cari_acilis_oku on cari_acilis for select using (
  firma_id = aktif_firma_id()
  and (aktif_rol() = 'patron'
       or (aktif_rol() = 'satis' and exists (select 1 from cari c where c.id = cari_id and c.tip = 'musteri'))));
create policy kasa_acilis_oku on kasa_acilis for select
  using (firma_id = aktif_firma_id() and aktif_rol() in ('patron', 'satis'));
revoke all on cari_acilis, kasa_acilis from anon, authenticated;
grant select on cari_acilis, kasa_acilis to authenticated;

create trigger denetim after update or delete on cari_acilis for each row execute function denetim_yaz();
create trigger denetim after update or delete on kasa_acilis for each row execute function denetim_yaz();

-- 2 -------------------------------------------------------------------
-- Açılış bakiyesi en eski borçtur: ödemeler önce ondan düşer, vadesi yoktur
create or replace view cari_fatura_durumu with (security_invoker = true) as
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
  union all
  select a.cari_id, a.tutar from cari_acilis a
), bakiye as (
  select cari_id, sum(tutar) as bakiye from hareketler group by cari_id
), sirali as (
  select f.*,
         case f.tip when 'satis' then greatest(b.bakiye, 0) else greatest(-b.bakiye, 0) end as kalan_borc,
         sum(f.borc_tutari) over (partition by f.cari_id, f.tip
                                  order by f.tarih desc, f.islem_id
                                  rows unbounded preceding) as birikimli
  from fatura f
  join bakiye b on b.cari_id = f.cari_id
)
select islem_id, firma_id, cari_id, tip, tarih, vade_tarihi, borc_tutari,
       round(greatest(0, least(borc_tutari, kalan_borc - (birikimli - borc_tutari))), 2) as acik_tutar
from sirali;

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
  union all
  select a.cari_id, a.tutar from cari_acilis a
), toplam as (
  select cari_id, sum(tutar) as tutar from hareketler group by cari_id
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
       coalesce(a.geciken_tutar, 0) as geciken_tutar
from cari c
left join toplam t on t.cari_id = c.id
left join acik a on a.cari_id = c.id;

create or replace view kasa_durum with (security_invoker = true) as
select firma_id, yontem, sum(tutar) as bakiye
from (
  select firma_id, yontem, case when tur = 'tahsilat' then tutar else -tutar end as tutar
  from kasa_hareket where durum = 'aktif'
  union all
  select firma_id, yontem, tutar from kasa_acilis
) h
group by firma_id, yontem;

-- 3 -------------------------------------------------------------------
create index urun_ad_esit on urun (firma_id, metin_normalize(ad));
create index cari_ad_esit on cari (firma_id, tip, metin_normalize(ad));

-- Ürünün açılış stokunu verilen partilerle DEĞİŞTİRİR. Ürün satılmış, alınmış ya da
-- sayılmışsa false döner (artık stok sayımla düzeltilir).
create function _acilis_stok(p_firma uuid, p_urun uuid, p_partiler jsonb) returns boolean
language plpgsql security definer set search_path = public as $$
declare
  v_skt_takip boolean;
  v_lotlar uuid[];
  v_lot uuid;
  v_miktar numeric;
  v_sira int := 0;
  k jsonb;
begin
  perform pg_advisory_xact_lock(hashtext(p_urun::text));
  select skt_takibi into v_skt_takip from urun where id = p_urun and firma_id = p_firma;
  if not found then raise exception 'Ürün bulunamadı'; end if;
  if exists (select 1 from stok_hareket where urun_id = p_urun and tur::text <> 'acilis') then
    return false;
  end if;

  select array_agg(lot_id) into v_lotlar from stok_hareket where urun_id = p_urun and lot_id is not null;
  delete from stok_hareket where urun_id = p_urun;
  delete from lot where id = any(v_lotlar);

  for k in select * from jsonb_array_elements(coalesce(p_partiler, '[]'::jsonb)) loop
    v_miktar := (k->>'miktar')::numeric;
    if v_miktar is null or v_miktar < 0 then raise exception 'Stok miktarı eksi olamaz'; end if;
    continue when v_miktar = 0;
    v_lot := null;
    v_sira := v_sira + 1;
    if v_skt_takip or nullif(k->>'skt', '') is not null or nullif(k->>'lot_no', '') is not null then
      insert into lot (firma_id, urun_id, lot_no, skt)
      values (p_firma, p_urun, coalesce(nullif(k->>'lot_no', ''), 'ACILIS-' || v_sira), nullif(k->>'skt', '')::date)
      returning id into v_lot;
    end if;
    insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, aciklama, olusturan)
    values (p_firma, p_urun, v_lot, v_miktar, 'acilis', 'Açılış stoku', auth.uid());
  end loop;
  return true;
end $$;
revoke execute on function _acilis_stok(uuid, uuid, jsonb) from public, anon, authenticated;

create function acilis_stok(p_urun uuid, p_partiler jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if aktif_rol() is distinct from 'patron' then raise exception 'Bu işlem için yetkiniz yok'; end if;
  if not _acilis_stok(aktif_firma_id(), p_urun, p_partiler) then
    raise exception 'Bu ürünün stok hareketi var. Stok farkını Sayım ekranından düzeltin.';
  end if;
end $$;

-- Açılış bakiyesi; 0 verilirse kaldırılır
create function acilis_bakiye(p_cari uuid, p_tutar numeric) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
begin
  if aktif_rol() is distinct from 'patron' then raise exception 'Bu işlem için yetkiniz yok'; end if;
  if not exists (select 1 from cari where id = p_cari and firma_id = v_firma) then
    raise exception 'Cari bulunamadı';
  end if;
  if coalesce(p_tutar, 0) = 0 then
    delete from cari_acilis where cari_id = p_cari;
  else
    insert into cari_acilis (firma_id, cari_id, tutar, olusturan) values (v_firma, p_cari, p_tutar, auth.uid())
    on conflict (cari_id) do update set tutar = excluded.tutar, olusturan = excluded.olusturan;
  end if;
end $$;

create function acilis_kasa(p_nakit numeric, p_havale numeric) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  r record;
begin
  if aktif_rol() is distinct from 'patron' then raise exception 'Bu işlem için yetkiniz yok'; end if;
  if coalesce(p_nakit, 0) < 0 or coalesce(p_havale, 0) < 0 then raise exception 'Tutar eksi olamaz'; end if;
  for r in select * from (values ('nakit'::odeme_yontemi, coalesce(p_nakit, 0)), ('havale', coalesce(p_havale, 0))) v(yontem, tutar) loop
    if r.tutar = 0 then
      delete from kasa_acilis where firma_id = v_firma and yontem = r.yontem;
    else
      insert into kasa_acilis (firma_id, yontem, tutar, olusturan) values (v_firma, r.yontem, r.tutar, auth.uid())
      on conflict (firma_id, yontem) do update set tutar = excluded.tutar, olusturan = excluded.olusturan;
    end if;
  end loop;
end $$;

-- 4 -------------------------------------------------------------------
-- p: [{ad, barkod, kategori, birim, kdv_orani, alis_fiyati, satis_fiyati, kritik_stok,
--      skt_takibi, partiler: [{miktar, skt, lot_no}]}]
-- Ürün önce barkoduyla, yoksa adıyla aranır. Var olan ürünün kartına dokunulmaz;
-- "partiler" doluysa ve ürün henüz hareket görmemişse açılış stoku yazılır.
create function urun_aktar(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_urun uuid;
  v_kategori uuid;
  v_barkod text;
  v_ad text;
  v_yeni int := 0;
  v_mevcut int := 0;
  v_stok int := 0;
  v_atlanan text[] := '{}';
  k jsonb;
begin
  if aktif_rol() is distinct from 'patron' then raise exception 'Bu işlem için yetkiniz yok'; end if;
  if jsonb_array_length(p) > 1000 then raise exception 'Tek seferde en çok 1000 ürün aktarılabilir'; end if;

  for k in select * from jsonb_array_elements(p) loop
    v_ad := trim(coalesce(k->>'ad', ''));
    v_barkod := nullif(trim(coalesce(k->>'barkod', '')), '');
    if v_ad = '' then raise exception 'Ürün adı boş olamaz'; end if;

    v_urun := null;
    if v_barkod is not null then
      select urun_id into v_urun from urun_barkod where firma_id = v_firma and barkod = v_barkod;
    end if;
    if v_urun is null then
      select id into v_urun from urun
       where firma_id = v_firma and metin_normalize(ad) = metin_normalize(v_ad)
       order by aktif desc, olusturma limit 1;
      -- Aynı adlı ama başka barkodlu ürün farklı üründür
      if v_urun is not null and v_barkod is not null
         and exists (select 1 from urun_barkod where urun_id = v_urun) then
        v_urun := null;
      end if;
    end if;

    if v_urun is not null then
      v_mevcut := v_mevcut + 1;
    else
      v_kategori := null;
      if nullif(trim(coalesce(k->>'kategori', '')), '') is not null then
        select id into v_kategori from kategori
         where firma_id = v_firma and metin_normalize(ad) = metin_normalize(k->>'kategori') limit 1;
        if v_kategori is null then
          insert into kategori (firma_id, ad) values (v_firma, trim(k->>'kategori')) returning id into v_kategori;
        end if;
      end if;
      insert into urun (firma_id, kategori_id, ad, birim, kdv_orani, alis_fiyati, satis_fiyati, kritik_stok, skt_takibi)
      values (v_firma, v_kategori, v_ad, coalesce((k->>'birim')::urun_birim, 'adet'),
              coalesce((k->>'kdv_orani')::numeric, 1), coalesce((k->>'alis_fiyati')::numeric, 0),
              coalesce((k->>'satis_fiyati')::numeric, 0), coalesce((k->>'kritik_stok')::numeric, 0),
              coalesce((k->>'skt_takibi')::boolean, true))
      returning id into v_urun;
      v_yeni := v_yeni + 1;
    end if;

    if v_barkod is not null then
      insert into urun_barkod (firma_id, urun_id, barkod) values (v_firma, v_urun, v_barkod)
      on conflict (firma_id, barkod) do nothing;
    end if;

    if jsonb_array_length(coalesce(k->'partiler', '[]'::jsonb)) > 0 then
      if _acilis_stok(v_firma, v_urun, k->'partiler') then
        v_stok := v_stok + 1;
      else
        v_atlanan := v_atlanan || v_ad;
      end if;
    end if;
  end loop;

  return jsonb_build_object('yeni', v_yeni, 'mevcut', v_mevcut, 'acilis', v_stok, 'atlanan', to_jsonb(v_atlanan));
end $$;

-- p: [{tip, ad, telefon, vergi_no, adres, vade_gun, bakiye}]  (bakiye: + cari bize borçlu)
-- Cari türü ve adıyla aranır; telefonları farklıysa ayrı cari sayılır.
create function cari_aktar(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_cari uuid;
  v_ad text;
  v_tel text;
  v_bakiye numeric;
  v_yeni int := 0;
  v_mevcut int := 0;
  v_acilis int := 0;
  v_atlanan text[] := '{}';
  k jsonb;
begin
  if aktif_rol() is distinct from 'patron' then raise exception 'Bu işlem için yetkiniz yok'; end if;
  if jsonb_array_length(p) > 1000 then raise exception 'Tek seferde en çok 1000 cari aktarılabilir'; end if;

  for k in select * from jsonb_array_elements(p) loop
    v_ad := trim(coalesce(k->>'ad', ''));
    if v_ad = '' then raise exception 'Cari adı boş olamaz'; end if;
    v_tel := right(regexp_replace(coalesce(k->>'telefon', ''), '\D', '', 'g'), 10);
    v_bakiye := (k->>'bakiye')::numeric;

    select id into v_cari from cari
     where firma_id = v_firma and tip = (k->>'tip')::cari_tip and metin_normalize(ad) = metin_normalize(v_ad)
       and (v_tel = '' or coalesce(telefon, '') = ''
            or right(regexp_replace(telefon, '\D', '', 'g'), 10) = v_tel)
     order by aktif desc, olusturma limit 1;

    if v_cari is not null then
      v_mevcut := v_mevcut + 1;
    else
      insert into cari (firma_id, tip, ad, telefon, vergi_no, adres, varsayilan_vade_gun)
      values (v_firma, (k->>'tip')::cari_tip, v_ad, nullif(trim(k->>'telefon'), ''), nullif(trim(k->>'vergi_no'), ''),
              nullif(trim(k->>'adres'), ''), coalesce((k->>'vade_gun')::int, 0))
      returning id into v_cari;
      v_yeni := v_yeni + 1;
    end if;

    if v_bakiye is not null and v_bakiye <> 0 then
      -- İşlem görmüş carinin bakiyesi zaten oluşmuştur; dosyadaki tutar iki kez sayılırdı
      if exists (select 1 from islem where cari_id = v_cari) or exists (select 1 from kasa_hareket where cari_id = v_cari) then
        v_atlanan := v_atlanan || v_ad;
      else
        perform acilis_bakiye(v_cari, v_bakiye);
        v_acilis := v_acilis + 1;
      end if;
    end if;
  end loop;

  return jsonb_build_object('yeni', v_yeni, 'mevcut', v_mevcut, 'acilis', v_acilis, 'atlanan', to_jsonb(v_atlanan));
end $$;

-- 5 -------------------------------------------------------------------
create function kurulum_durumu() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  f uuid := aktif_firma_id();
begin
  if aktif_rol() is distinct from 'patron' then raise exception 'Bu işlem için yetkiniz yok'; end if;
  return (select jsonb_build_object(
    'tamam', kurulum_tamam,
    'eksi_stok', eksi_stok_izni,
    'urun', (select count(*) from urun where firma_id = f and aktif),
    'stoklu', (select count(distinct urun_id) from stok_hareket where firma_id = f),
    'musteri', (select count(*) from cari where firma_id = f and aktif and tip = 'musteri'),
    'tedarikci', (select count(*) from cari where firma_id = f and aktif and tip = 'tedarikci'),
    'calisan', (select count(*) from kullanici where firma_id = f and aktif),
    'nakit', coalesce((select tutar from kasa_acilis where firma_id = f and yontem = 'nakit'), 0),
    'havale', coalesce((select tutar from kasa_acilis where firma_id = f and yontem = 'havale'), 0)
  ) from firma where id = f);
end $$;

create function kurulum_bitir(p_tamam boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if aktif_rol() is distinct from 'patron' then raise exception 'Bu işlem için yetkiniz yok'; end if;
  update firma set kurulum_tamam = p_tamam where id = aktif_firma_id();
end $$;

revoke execute on function acilis_stok(uuid, jsonb), acilis_bakiye(uuid, numeric), acilis_kasa(numeric, numeric),
  urun_aktar(jsonb), cari_aktar(jsonb), kurulum_durumu(), kurulum_bitir(boolean) from public, anon;
grant execute on function acilis_stok(uuid, jsonb), acilis_bakiye(uuid, numeric), acilis_kasa(numeric, numeric),
  urun_aktar(jsonb), cari_aktar(jsonb), kurulum_durumu(), kurulum_bitir(boolean) to authenticated;
