-- =====================================================================
-- Üretim yapan işletmeler (pastane, fırın, kafe): reçetesiz malzeme takibi
--
--   Ürün türü: alsat (aldığını satar), malzeme (un, krema; satılmaz),
--              uretim (pasta; satılır, stoğu tutulmaz)
--   Malzeme iki yoldan düşer: malzeme çıkışı veya sayımda eksilen miktar.
--   Kâr = satış − satılan malın maliyeti − kullanılan malzeme − giderler
-- Üretim yapmayan işletmede hiçbir davranış değişmez (tüm ürünler alsat).
-- =====================================================================

create type urun_tur as enum ('alsat', 'malzeme', 'uretim');
alter table urun add column tur urun_tur not null default 'alsat';
grant select (tur) on urun to authenticated;
alter table firma add column uretim_yapar boolean not null default false;
grant update (uretim_yapar) on firma to authenticated;
alter type hareket_tur add value if not exists 'kullanim';

-- Stoğu olan ürün "kendi ürettiğim" yapılırsa stok görünmez kalırdı
create function urun_tur_kontrol() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.tur = 'uretim' and old.tur <> 'uretim'
     and (select coalesce(sum(miktar), 0) from stok_hareket where urun_id = new.id) <> 0 then
    raise exception '%: stokta miktar görünüyor. Önce sayımla sıfırlayın, sonra türünü değiştirin.', new.ad;
  end if;
  return new;
end $$;
revoke execute on function urun_tur_kontrol() from public, anon, authenticated;
create trigger urun_tur_kontrol before update of tur on urun for each row execute function urun_tur_kontrol();

create or replace view urun_gorunum with (security_invoker = false) as
select u.id, u.firma_id, u.kategori_id, u.ad, u.birim, u.kdv_orani,
       case when aktif_rol() = 'patron' then u.alis_fiyati end as alis_fiyati,
       case when aktif_rol() in ('patron', 'satis') then u.satis_fiyati end as satis_fiyati,
       u.kritik_stok, u.skt_takibi, u.sik_kullanilan, u.aktif,
       coalesce((select sum(h.miktar) from stok_hareket h where h.urun_id = u.id), 0) as stok,
       u.tur
from urun u
where u.firma_id = aktif_firma_id();

-- ---------------------------------------------------------------------
-- Malzeme çıkışı
-- ---------------------------------------------------------------------
create table malzeme_cikis (
  id            uuid primary key default gen_random_uuid(),
  firma_id      uuid not null references firma(id) on delete cascade,
  aciklama      text,
  durum         kayit_durum not null default 'aktif',
  iptal_nedeni  text,
  tarih         timestamptz not null default now(),
  olusturan     uuid references kullanici(id)
);
create index on malzeme_cikis (firma_id, tarih desc);
alter table stok_hareket add column cikis_id uuid references malzeme_cikis(id);
create index on stok_hareket (cikis_id);

alter table malzeme_cikis enable row level security;
create policy malzeme_cikis_oku on malzeme_cikis for select
  using (firma_id = aktif_firma_id() and aktif_rol() in ('patron', 'depo'));
revoke all on malzeme_cikis from anon, authenticated;
grant select on malzeme_cikis to authenticated;
create trigger denetim after update or delete on malzeme_cikis for each row execute function denetim_yaz();

-- p_kalemler: [{"urun_id": "...", "miktar": 5}]. p_id istemcide bir kez üretilir:
-- bağlantı kopup yeniden denenirse aynı çıkış ikinci kez yazılmaz.
create function malzeme_cikis_kaydet(p_id uuid, p_kalemler jsonb, p_aciklama text default null) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_ad text;
  v_tur urun_tur;
  k record;
begin
  if aktif_rol() is null or aktif_rol() not in ('patron', 'depo') then raise exception 'Bu işlem için yetkiniz yok'; end if;
  if jsonb_array_length(coalesce(p_kalemler, '[]'::jsonb)) = 0 then raise exception 'Malzeme seçin'; end if;

  insert into malzeme_cikis (id, firma_id, aciklama, olusturan)
  values (p_id, v_firma, nullif(trim(p_aciklama), ''), auth.uid())
  on conflict (id) do nothing;
  if not found then
    if exists (select 1 from malzeme_cikis where id = p_id and firma_id = v_firma) then return; end if;
    raise exception 'Kayıt yapılamadı';
  end if;

  for k in
    select (e->>'urun_id')::uuid as urun_id, sum((e->>'miktar')::numeric) as miktar, min((e->>'miktar')::numeric) as en_az
    from jsonb_array_elements(p_kalemler) e group by 1 order by 1
  loop
    select ad, tur into v_ad, v_tur from urun where id = k.urun_id and firma_id = v_firma;
    if not found then raise exception 'Ürün bulunamadı'; end if;
    if v_tur = 'uretim' then raise exception '%: kendi üretilen ürünün stoğu tutulmaz', v_ad; end if;
    if k.en_az is null or k.en_az <= 0 then raise exception '%: miktar sıfırdan büyük olmalı', v_ad; end if;
    perform _stok_cikis(v_firma, k.urun_id, null, k.miktar, 'kullanim', null, null, p_aciklama);
    -- Bu çağrının yazdığı satırlar (aynı ürünün kilidi bu işlemdedir)
    update stok_hareket set cikis_id = p_id
     where urun_id = k.urun_id and tur = 'kullanim' and cikis_id is null and sayim_id is null and tarih = now();
  end loop;
end $$;

create function malzeme_cikis_iptal(p_id uuid, p_neden text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if aktif_rol() is distinct from 'patron' then
    raise exception 'Malzeme çıkışı iptali sadece yönetici tarafından yapılabilir';
  end if;
  update malzeme_cikis set durum = 'iptal', iptal_nedeni = nullif(trim(p_neden), '')
   where id = p_id and firma_id = aktif_firma_id() and durum = 'aktif';
  if not found then raise exception 'Kayıt bulunamadı veya zaten iptal'; end if;
  insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, cikis_id, aciklama, olusturan)
  select firma_id, urun_id, lot_id, -miktar, 'iptal', p_id, p_neden, auth.uid()
  from stok_hareket where cikis_id = p_id and tur = 'kullanim';
end $$;

revoke execute on function malzeme_cikis_kaydet(uuid, jsonb, text), malzeme_cikis_iptal(uuid, text) from public, anon;
grant execute on function malzeme_cikis_kaydet(uuid, jsonb, text), malzeme_cikis_iptal(uuid, text) to authenticated;

-- Sipariş önerisi ve SKT riski: malzemenin hızı çıkışlardan hesaplanır
create or replace view urun_satis_hizi with (security_invoker = false) as
with gunluk as (
  select h.urun_id, (h.tarih at time zone 'Europe/Istanbul')::date as gun,
         -sum(h.miktar) as satilan
  from stok_hareket h
  left join islem_kalemi k on k.id = h.islem_kalemi_id
  left join islem i on i.id = k.islem_id
  left join malzeme_cikis c on c.id = h.cikis_id
  where ((h.tur = 'satis' and i.durum = 'aktif') or (h.tur::text = 'kullanim' and c.durum = 'aktif')) and h.tarih >= now() - interval '30 days'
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

create or replace view siparis_onerisi with (security_invoker = true) as
select s.urun_id, s.firma_id, s.ad, s.miktar as stok, s.kritik_stok, hz.gunluk_hiz,
       case when hz.gunluk_hiz > 0 then round(s.miktar / hz.gunluk_hiz, 1) end as kac_gun_yeter,
       -- 14 günlük ihtiyaç kadar öner
       greatest(ceil(hz.gunluk_hiz * 14 - s.miktar), 0) as onerilen_miktar
from urun_stok s
join urun u on u.id = s.urun_id and u.aktif
join urun_satis_hizi hz on hz.urun_id = s.urun_id
where u.tur <> 'uretim'
  and (s.miktar <= s.kritik_stok
   or (hz.gunluk_hiz > 0 and s.miktar / hz.gunluk_hiz <= 7));

-- ---------------------------------------------------------------------
-- Var olan kuralların ürün türüne göre güncel hali
-- ---------------------------------------------------------------------
create or replace function islem_kaydet(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_firma   uuid := aktif_firma_id();
  v_rol     kullanici_rol := aktif_rol();
  v_tip     islem_tip := (p->>'tip')::islem_tip;
  v_cari    uuid := nullif(p->>'cari_id', '')::uuid;
  v_istek   uuid := nullif(p->>'istek_id', '')::uuid;
  v_islem   uuid;
  v_kalem   uuid;
  v_lot     uuid;
  v_urun    urun%rowtype;
  v_ara     numeric := 0;
  v_kdv     numeric := 0;
  v_iskonto numeric := coalesce((p->>'iskonto_tutar')::numeric, 0);
  v_genel   numeric;
  v_odenen  numeric := coalesce((p->>'odenen_tutar')::numeric, 0);
  v_vade    date := nullif(p->>'vade_tarihi', '')::date;
  v_vade_gun int;
  k         jsonb;
  v_kalem_sayisi int := 0;
  v_miktar  numeric;
  v_fiyat   numeric;
  v_satir   numeric;
  v_kdv_oran numeric;
begin
  if v_firma is null then raise exception 'Oturum bulunamadı'; end if;
  if v_tip in ('satis', 'satis_iade') and v_rol not in ('patron', 'satis') then
    raise exception 'Bu işlem için yetkiniz yok';
  end if;
  if v_tip in ('alis', 'alis_iade') and v_rol not in ('patron', 'depo') then
    raise exception 'Bu işlem için yetkiniz yok';
  end if;
  if v_cari is not null and not exists (select 1 from cari where id = v_cari and firma_id = v_firma) then
    raise exception 'Cari bulunamadı';
  end if;
  if v_iskonto < 0 then raise exception 'İskonto eksi olamaz'; end if;
  if v_odenen < 0 then raise exception 'Ödenen tutar eksi olamaz'; end if;

  -- Aynı istek ikinci kez geldiyse (bağlantı koptu, kullanıcı yeniden denedi) ilk kayıt döner
  if v_istek is not null then
    select id into v_islem from islem where firma_id = v_firma and istek_id = v_istek;
    if found then return v_islem; end if;
  end if;

  begin
    insert into islem (firma_id, tip, cari_id, aciklama, olusturan, istek_id)
    values (v_firma, v_tip, v_cari, p->>'aciklama', auth.uid(), v_istek)
    returning id into v_islem;
  exception when unique_violation then
    -- Aynı istek aynı anda iki kez geldi; diğeri kaydetti
    select id into v_islem from islem where firma_id = v_firma and istek_id = v_istek;
    return v_islem;
  end;

  for k in select * from jsonb_array_elements(coalesce(p->'kalemler', '[]'::jsonb))
  loop
    select * into v_urun from urun where id = (k->>'urun_id')::uuid and firma_id = v_firma;
    if not found then raise exception 'Ürün bulunamadı'; end if;

    if v_tip = 'alis' and v_urun.tur = 'uretim' then
      raise exception '%: kendi ürettiğiniz ürün olarak kayıtlı, alış yapılamaz', v_urun.ad;
    end if;
    if v_tip = 'satis' and v_urun.tur = 'malzeme' then
      raise exception '%: malzeme olarak kayıtlı, satılamaz', v_urun.ad;
    end if;

    v_kalem_sayisi := v_kalem_sayisi + 1;
    v_miktar   := (k->>'miktar')::numeric;
    if v_miktar is null or v_miktar <= 0 then
      raise exception '%: miktar sıfırdan büyük olmalı', v_urun.ad;
    end if;
    v_fiyat    := coalesce((k->>'birim_fiyat')::numeric,
                           case when v_tip in ('satis', 'satis_iade') then v_urun.satis_fiyati else v_urun.alis_fiyati end);
    if v_fiyat < 0 then raise exception '%: fiyat eksi olamaz', v_urun.ad; end if;
    v_kdv_oran := coalesce((k->>'kdv_orani')::numeric, v_urun.kdv_orani);
    v_satir    := round(v_miktar * v_fiyat * (1 - coalesce((k->>'iskonto_orani')::numeric, 0) / 100), 2);
    v_ara      := v_ara + v_satir;
    v_kdv      := v_kdv + v_satir * v_kdv_oran / (100 + v_kdv_oran);

    insert into islem_kalemi (firma_id, islem_id, urun_id, miktar, birim_fiyat, iskonto_orani, kdv_orani, satir_toplam)
    values (v_firma, v_islem, v_urun.id, v_miktar, v_fiyat,
            coalesce((k->>'iskonto_orani')::numeric, 0), v_kdv_oran, v_satir)
    returning id into v_kalem;

    -- Kendi üretilen ürünün stoğu tutulmaz
    continue when v_urun.tur = 'uretim';

    v_lot := nullif(k->>'lot_id', '')::uuid;

    if v_tip in ('alis', 'satis_iade') then
      -- Stok girişi. Alışta SKT/lot verilmişse ya da ürün SKT takipliyse yeni lot açılır.
      if v_lot is null and v_tip = 'alis'
         and (v_urun.skt_takibi or k ? 'skt' or k ? 'lot_no') then
        insert into lot (firma_id, urun_id, lot_no, skt)
        values (v_firma, v_urun.id,
                coalesce(nullif(k->>'lot_no', ''), 'L' || to_char(now(), 'YYMMDDHH24MISS')),
                nullif(k->>'skt', '')::date)
        returning id into v_lot;
      end if;
      insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, islem_kalemi_id, olusturan)
      values (v_firma, v_urun.id, v_lot, v_miktar, v_tip::text::hareket_tur, v_kalem, auth.uid());

      -- Ürün kartındaki alış fiyatı son alış fiyatını izler (kâr ve stok değeri güncel kalsın)
      if v_tip = 'alis' and k ? 'birim_fiyat' and v_satir > 0 then
        update urun set alis_fiyati = round(v_satir / v_miktar, 2)
         where id = v_urun.id and alis_fiyati is distinct from round(v_satir / v_miktar, 2);
      end if;
    else
      perform _stok_cikis(v_firma, v_urun.id, v_lot, v_miktar, v_tip::text::hareket_tur, v_kalem);
    end if;
  end loop;

  if v_ara = 0 then
    if v_kalem_sayisi > 0 then
      raise exception 'Ürünlerin fiyatı girilmeli';
    end if;
    -- Ürünsüz işlem: tutar doğrudan girilir
    v_ara := coalesce((p->>'tutar')::numeric, 0);
    if v_ara <= 0 then raise exception 'İşlem tutarı girilmeli'; end if;
  end if;

  v_genel := v_ara - v_iskonto;
  if v_genel < 0 then raise exception 'İskonto toplamdan büyük olamaz'; end if;
  if v_odenen > v_genel then raise exception 'Ödenen tutar toplamdan büyük olamaz'; end if;
  if v_cari is null and v_odenen < v_genel then
    raise exception 'Cari seçilmeden yapılan işlemde tutarın tamamı ödenmeli';
  end if;

  -- Vadesi: kalan borç varsa ve vade girilmemişse carinin varsayılan vadesi
  if v_vade is null and v_odenen < v_genel and v_cari is not null then
    select varsayilan_vade_gun into v_vade_gun from cari where id = v_cari;
    if v_vade_gun > 0 then v_vade := current_date + v_vade_gun; end if;
  end if;

  update islem
     set ara_toplam = v_ara, iskonto_tutar = v_iskonto,
         kdv_tutar = round(case when v_ara > 0 then v_kdv * v_genel / v_ara else 0 end, 2),
         genel_toplam = v_genel, vade_tarihi = v_vade
   where id = v_islem;

  -- Peşin ödenen kısım kasaya işlenir (kısmi ödeme desteklenir)
  if v_odenen > 0 then
    insert into kasa_hareket (firma_id, tur, yontem, tutar, cari_id, islem_id, olusturan)
    values (v_firma,
            case when v_tip in ('satis', 'alis_iade') then 'tahsilat'::kasa_tur else 'odeme'::kasa_tur end,
            coalesce((p->>'odeme_yontemi')::odeme_yontemi, 'nakit'),
            v_odenen, v_cari, v_islem, auth.uid());
  end if;

  return v_islem;
end $$;

create or replace function fire_kaydet(p_urun uuid, p_miktar numeric, p_neden fire_neden,
                                       p_lot uuid default null, p_aciklama text default null)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if aktif_firma_id() is null then raise exception 'Oturum bulunamadı'; end if;
  if aktif_rol() not in ('patron', 'depo') then raise exception 'Bu işlem için yetkiniz yok'; end if;
  if p_miktar is null or p_miktar <= 0 then raise exception 'Miktar sıfırdan büyük olmalı'; end if;
  if (select tur from urun where id = p_urun and firma_id = aktif_firma_id()) = 'uretim' then
    raise exception 'Kendi üretilen ürünün stoğu tutulmaz';
  end if;
  perform _stok_cikis(aktif_firma_id(), p_urun, p_lot, p_miktar, 'fire', null, p_neden, p_aciklama);
end $$;

create or replace function sayim_tamamla(p_sayim uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  r record;
  l record;
  v_sistem numeric;
  v_eksik numeric;
  v_urun_tur urun_tur;
  v_tur hareket_tur;
begin
  if aktif_rol() not in ('patron', 'depo') then raise exception 'Bu işlem için yetkiniz yok'; end if;
  update sayim set durum = 'tamamlandi'
   where id = p_sayim and firma_id = v_firma and durum = 'acik';
  if not found then raise exception 'Açık sayım bulunamadı'; end if;

  for r in select * from sayim_kalemi where sayim_id = p_sayim order by urun_id loop
    perform pg_advisory_xact_lock(hashtext(r.urun_id::text));
    select tur into v_urun_tur from urun where id = r.urun_id;
    continue when v_urun_tur = 'uretim';
    -- Malzemede eksilen miktar üretimde kullanılmış sayılır
    v_tur := case when v_urun_tur = 'malzeme' then 'kullanim' else 'sayim' end;
    if r.lot_id is not null then
      select coalesce(sum(miktar), 0) into v_sistem from stok_hareket where lot_id = r.lot_id;
      if r.sayilan_miktar <> v_sistem then
        insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, sayim_id, olusturan)
        values (v_firma, r.urun_id, r.lot_id, r.sayilan_miktar - v_sistem,
                case when r.sayilan_miktar < v_sistem then v_tur else 'sayim'::hareket_tur end, p_sayim, auth.uid());
      end if;
      continue;
    end if;

    select coalesce(sum(miktar), 0) into v_sistem from stok_hareket where urun_id = r.urun_id;
    if r.sayilan_miktar > v_sistem then
      insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, sayim_id, olusturan)
      values (v_firma, r.urun_id, null, r.sayilan_miktar - v_sistem, 'sayim', p_sayim, auth.uid());
    elsif r.sayilan_miktar < v_sistem then
      -- Eksik çıkan miktar önce SKT'si en yakın partilerden düşülür; yoksa partiler
      -- ürün toplamından fazla görünür ve SKT uyarıları olmayan malı gösterirdi
      v_eksik := v_sistem - r.sayilan_miktar;
      for l in
        select lot_id, kalan from lot_stok
        where urun_id = r.urun_id and kalan > 0
        order by skt nulls last, giris_tarihi
      loop
        exit when v_eksik <= 0;
        insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, sayim_id, olusturan)
        values (v_firma, r.urun_id, l.lot_id, -least(l.kalan, v_eksik), v_tur, p_sayim, auth.uid());
        v_eksik := v_eksik - least(l.kalan, v_eksik);
      end loop;
      if v_eksik > 0 then
        insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, sayim_id, olusturan)
        values (v_firma, r.urun_id, null, -v_eksik, v_tur, p_sayim, auth.uid());
      end if;
    end if;
  end loop;
end $$;

create or replace function _acilis_stok(p_firma uuid, p_urun uuid, p_partiler jsonb) returns boolean
language plpgsql security definer set search_path = public as $$
declare
  v_skt_takip boolean;
  v_urun_tur urun_tur;
  v_lotlar uuid[];
  v_lot uuid;
  v_miktar numeric;
  v_sira int := 0;
  k jsonb;
begin
  perform pg_advisory_xact_lock(hashtext(p_urun::text));
  select skt_takibi, tur into v_skt_takip, v_urun_tur from urun where id = p_urun and firma_id = p_firma;
  if not found then raise exception 'Ürün bulunamadı'; end if;
  if v_urun_tur = 'uretim' then raise exception 'Kendi üretilen ürünün stoğu tutulmaz'; end if;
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

create or replace function urun_aktar(p jsonb) returns jsonb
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
      insert into urun (firma_id, kategori_id, ad, birim, kdv_orani, alis_fiyati, satis_fiyati, kritik_stok, skt_takibi, tur)
      values (v_firma, v_kategori, v_ad, coalesce((k->>'birim')::urun_birim, 'adet'),
              coalesce((k->>'kdv_orani')::numeric, 1), coalesce((k->>'alis_fiyati')::numeric, 0),
              coalesce((k->>'satis_fiyati')::numeric, 0), coalesce((k->>'kritik_stok')::numeric, 0),
              coalesce((k->>'skt_takibi')::boolean, true), coalesce((k->>'tur')::urun_tur, 'alsat'))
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

create or replace function kurulum_durumu() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  f uuid := aktif_firma_id();
begin
  if aktif_rol() is distinct from 'patron' then raise exception 'Bu işlem için yetkiniz yok'; end if;
  return (select jsonb_build_object(
    'tamam', kurulum_tamam,
    'eksi_stok', eksi_stok_izni,
    'uretim_yapar', uretim_yapar,
    'urun', (select count(*) from urun where firma_id = f and aktif),
    'stoklu', (select count(distinct urun_id) from stok_hareket where firma_id = f),
    'musteri', (select count(*) from cari where firma_id = f and aktif and tip = 'musteri'),
    'tedarikci', (select count(*) from cari where firma_id = f and aktif and tip = 'tedarikci'),
    'calisan', (select count(*) from kullanici where firma_id = f and aktif),
    'nakit', coalesce((select tutar from kasa_acilis where firma_id = f and yontem = 'nakit'), 0),
    'havale', coalesce((select tutar from kasa_acilis where firma_id = f and yontem = 'havale'), 0)
  ) from firma where id = f);
end $$;

create or replace function rapor_ozet(p_baslangic date, p_bitis date) returns jsonb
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
           case when u.tur = 'uretim' then 0
                else i.yon * k.miktar * u.alis_fiyati * 100 / (100 + u.kdv_orani) end as net_maliyet,
           u.tur as urun_tur,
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
  ), kullanilan as (
    -- Üretimde kullanılan malzeme: iptal edilmemiş çıkışlar ve sayımda eksilen
    select h.urun_id, u.ad, u.birim, -h.miktar as miktar,
           -h.miktar * u.alis_fiyati * 100 / (100 + u.kdv_orani) as net_tutar
    from stok_hareket h
    join urun u on u.id = h.urun_id
    left join malzeme_cikis c on c.id = h.cikis_id
    where h.firma_id = v_firma and h.tur = 'kullanim' and h.tarih >= v_bas and h.tarih < v_bit
      and (c.id is null or c.durum = 'aktif')
  ), ozet as (
    select
      coalesce((select sum(yon * genel_toplam) from islemler where tip in ('satis', 'satis_iade')), 0) as satis_toplam,
      coalesce((select sum(genel_toplam) from islemler i
                where tip = 'satis' and not exists (select 1 from islem_kalemi k where k.islem_id = i.id)), 0) as urunsuz_satis,
      coalesce((select sum(yon * genel_toplam) from islemler where tip in ('alis', 'alis_iade')), 0) as alis_toplam,
      coalesce((select sum(net_tutar) from satis_kalemleri), 0) as satis_net,
      coalesce((select sum(net_maliyet) from satis_kalemleri), 0) as maliyet,
      coalesce((select sum(net_tutar) from kullanilan), 0) as kullanim,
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
    'brut_kar', round(o.satis_net - o.maliyet - o.kullanim, 2),
    'kullanim', round(o.kullanim, 2),
    'kullanilanlar', coalesce((
      select jsonb_agg(jsonb_build_object('ad', ad, 'birim', birim, 'miktar', round(m, 3), 'tutar', round(t, 2)) order by t desc)
      from (select ad, birim, sum(miktar) as m, sum(net_tutar) as t from kullanilan
            group by urun_id, ad, birim order by sum(net_tutar) desc limit 10) x
    ), '[]'::jsonb),
    'gider', round(o.gider, 2),
    'tahmini_kar', round(o.satis_net - o.maliyet - o.kullanim - o.gider, 2),
    'nakit_giris', round(o.nakit_giris, 2),
    'nakit_cikis', round(o.nakit_cikis, 2),
    'fire_miktar', round(o.fire_miktar, 3),
    'fire_tutar', round(o.fire_tutar, 2),
    'satis_sayisi', o.satis_sayisi,
    -- İşletmenin ilk kaydı: önceki dönem bundan eskiyse karşılaştırma yapılmaz
    'ilk_tarih', (select (min(t) at time zone 'Europe/Istanbul')::date from (
        select min(tarih) as t from islem where firma_id = v_firma
        union all select min(tarih) from kasa_hareket where firma_id = v_firma) x),
    'gider_turleri', coalesce((
      select jsonb_agg(jsonb_build_object('ad', ad, 'tutar', round(t, 2)) order by t desc)
      from (select coalesce(gider_turu, 'Diğer') as ad, sum(tutar) as t from kasa where tur = 'gider' group by 1) g
    ), '[]'::jsonb),
    'en_cok_satanlar', coalesce((
      select jsonb_agg(jsonb_build_object('ad', ad, 'miktar', round(m, 3), 'tutar', round(t, 2), 'kar', case when t_ <> 'uretim' then round(n - c, 2) end) order by t desc)
      from (
        select ad, sum(miktar) as m, sum(tutar) as t, sum(net_tutar) as n, sum(net_maliyet) as c, urun_tur as t_
        from satis_kalemleri group by urun_id, ad, urun_tur order by sum(tutar) desc limit 5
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
