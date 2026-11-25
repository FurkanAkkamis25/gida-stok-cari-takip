-- =====================================================================
-- Genel gözden geçirme düzeltmeleri
--
-- 1. Gün sınırı Türkiye saatine göre (vade, SKT ve satış hızı gece 00:00-03:00
--    arasında bir önceki günü görüyordu)
-- 2. Çift kayıt koruması: bağlantı koptuğunda yeniden gönderilen satış / alış
--    ikinci kez yazılmaz (istek_id)
-- 3. islem_kaydet: eksi iskonto / ödeme reddedilir, stok hatası ürün adını söyler,
--    alışta ürün kartındaki alış fiyatı son alış fiyatıyla güncellenir
-- 4. islem_iptal: malı satılmış bir alışın iptali stoğu eksiye düşüremez
-- 5. kasa_iptal: yanlış girilen tahsilat / ödeme / gider iptal edilebilir
-- 6. fire_kaydet: satış elemanı fire kaydedemez
-- 7. sayim_tamamla: SKT takipli üründe eksik çıkan miktar partilerden düşülür
-- =====================================================================

-- 1 -------------------------------------------------------------------
do $$
begin
  execute format('alter database %I set timezone to %L', current_database(), 'Europe/Istanbul');
end $$;
set timezone to 'Europe/Istanbul';

-- 2 -------------------------------------------------------------------
alter table islem add column istek_id uuid;
create unique index islem_istek_id on islem (firma_id, istek_id) where istek_id is not null;

alter table kasa_hareket add column iptal_nedeni text;

-- 3 -------------------------------------------------------------------
-- Stok hatası hangi üründe olduğunu söylesin (sepette birden çok ürün olabilir)
create or replace function _stok_cikis(
  p_firma uuid, p_urun uuid, p_lot uuid, p_miktar numeric,
  p_tur hareket_tur, p_kalem uuid, p_fire fire_neden default null, p_aciklama text default null
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_eksi_izin boolean;
  v_skt_takip boolean;
  v_ad text;
  v_kalan numeric := p_miktar;
  v_mevcut numeric;
  r record;
begin
  -- Aynı ürüne aynı anda yapılan çıkışları sıraya sok (eş zamanlı satış koruması)
  perform pg_advisory_xact_lock(hashtext(p_urun::text));

  select eksi_stok_izni into v_eksi_izin from firma where id = p_firma;
  select skt_takibi, ad into v_skt_takip, v_ad from urun where id = p_urun and firma_id = p_firma;
  if v_skt_takip is null then
    raise exception 'Ürün bulunamadı';
  end if;

  if p_lot is not null then
    select kalan into v_mevcut from lot_stok where lot_id = p_lot and urun_id = p_urun;
    if v_mevcut is null then raise exception 'Lot bulunamadı'; end if;
    if v_mevcut < p_miktar and not v_eksi_izin then
      raise exception '%: seçilen partide yeterli stok yok (mevcut: %)', v_ad, trim_scale(v_mevcut);
    end if;
    insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, islem_kalemi_id, fire_nedeni, aciklama, olusturan)
    values (p_firma, p_urun, p_lot, -p_miktar, p_tur, p_kalem, p_fire, p_aciklama, auth.uid());
    return;
  end if;

  select coalesce(sum(miktar), 0) into v_mevcut from stok_hareket where urun_id = p_urun;
  if v_mevcut < p_miktar and not v_eksi_izin then
    raise exception '%: yetersiz stok (mevcut: %, istenen: %)', v_ad, trim_scale(v_mevcut), trim_scale(p_miktar);
  end if;

  if v_skt_takip then
    for r in
      select lot_id, kalan from lot_stok
      where urun_id = p_urun and kalan > 0
      order by skt nulls last, giris_tarihi
    loop
      exit when v_kalan <= 0;
      insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, islem_kalemi_id, fire_nedeni, aciklama, olusturan)
      values (p_firma, p_urun, r.lot_id, -least(r.kalan, v_kalan), p_tur, p_kalem, p_fire, p_aciklama, auth.uid());
      v_kalan := v_kalan - least(r.kalan, v_kalan);
    end loop;
  end if;

  -- Lotlara dağıtılamayan kısım (SKT takipsiz ürün veya eksi stok izni)
  if v_kalan > 0 then
    insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, islem_kalemi_id, fire_nedeni, aciklama, olusturan)
    values (p_firma, p_urun, null, -v_kalan, p_tur, p_kalem, p_fire, p_aciklama, auth.uid());
  end if;
end $$;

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

-- 4 -------------------------------------------------------------------
create or replace function islem_iptal(p_islem uuid, p_neden text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  v_ad text;
begin
  if aktif_rol() is distinct from 'patron' then
    raise exception 'İşlem iptali sadece yönetici tarafından yapılabilir';
  end if;
  if exists (select 1 from islem where asil_islem_id = p_islem and durum = 'aktif') then
    raise exception 'Bu işlemin iadesi var. Önce iadeyi iptal edin.';
  end if;
  update islem set durum = 'iptal', iptal_nedeni = p_neden
   where id = p_islem and firma_id = v_firma and durum = 'aktif';
  if not found then raise exception 'İşlem bulunamadı veya zaten iptal'; end if;

  -- Aynı ürünlerde süren satışlarla yarışmasın
  perform pg_advisory_xact_lock(hashtext(u.urun_id::text))
  from (select distinct urun_id from islem_kalemi where islem_id = p_islem order by urun_id) u;

  insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, islem_kalemi_id, aciklama, olusturan)
  select h.firma_id, h.urun_id, h.lot_id, -h.miktar, 'iptal', h.islem_kalemi_id, p_neden, auth.uid()
  from stok_hareket h
  join islem_kalemi k on k.id = h.islem_kalemi_id
  where k.islem_id = p_islem and h.tur <> 'iptal';

  -- Stok girişinin (alış, satış iadesi) iptali: mal bu arada satıldıysa stok eksiye düşer
  if not (select eksi_stok_izni from firma where id = v_firma) then
    select u.ad into v_ad
    from islem_kalemi k
    join urun u on u.id = k.urun_id
    where k.islem_id = p_islem
      and ((select coalesce(sum(miktar), 0) from stok_hareket where urun_id = k.urun_id) < 0
        or exists (select 1 from stok_hareket h2
                   where h2.lot_id in (select lot_id from stok_hareket where islem_kalemi_id = k.id and lot_id is not null)
                   group by h2.lot_id having sum(h2.miktar) < 0))
    limit 1;
    if v_ad is not null then
      raise exception '%: bu işlemle gelen mal satılmış veya stoktan çıkmış, iptal edilemez. Önce o çıkışları iptal edin ya da farkı sayımla düzeltin.', v_ad;
    end if;
  end if;

  update kasa_hareket set durum = 'iptal', iptal_nedeni = p_neden where islem_id = p_islem;
end $$;

-- 5 -------------------------------------------------------------------
-- Tek başına girilmiş tahsilat / ödeme / gider iptali. Kayıt silinmez.
create function kasa_iptal(p_hareket uuid, p_neden text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_islem uuid;
begin
  if aktif_rol() is distinct from 'patron' then
    raise exception 'Kasa kaydı iptali sadece yönetici tarafından yapılabilir';
  end if;
  select islem_id into v_islem from kasa_hareket
   where id = p_hareket and firma_id = aktif_firma_id() and durum = 'aktif';
  if not found then raise exception 'Kayıt bulunamadı veya zaten iptal'; end if;
  if v_islem is not null then
    raise exception 'Bu ödeme bir satış / alış ile birlikte kaydedildi. İşlemin kendisini iptal edin.';
  end if;
  update kasa_hareket set durum = 'iptal', iptal_nedeni = nullif(trim(p_neden), '') where id = p_hareket;
end $$;

revoke execute on function kasa_iptal(uuid, text) from public, anon;
grant execute on function kasa_iptal(uuid, text) to authenticated;

-- 6 -------------------------------------------------------------------
create or replace function fire_kaydet(p_urun uuid, p_miktar numeric, p_neden fire_neden,
                                       p_lot uuid default null, p_aciklama text default null)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if aktif_firma_id() is null then raise exception 'Oturum bulunamadı'; end if;
  if aktif_rol() not in ('patron', 'depo') then raise exception 'Bu işlem için yetkiniz yok'; end if;
  if p_miktar is null or p_miktar <= 0 then raise exception 'Miktar sıfırdan büyük olmalı'; end if;
  perform _stok_cikis(aktif_firma_id(), p_urun, p_lot, p_miktar, 'fire', null, p_neden, p_aciklama);
end $$;

-- 7 -------------------------------------------------------------------
create or replace function sayim_tamamla(p_sayim uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  r record;
  l record;
  v_sistem numeric;
  v_eksik numeric;
begin
  if aktif_rol() not in ('patron', 'depo') then raise exception 'Bu işlem için yetkiniz yok'; end if;
  update sayim set durum = 'tamamlandi'
   where id = p_sayim and firma_id = v_firma and durum = 'acik';
  if not found then raise exception 'Açık sayım bulunamadı'; end if;

  for r in select * from sayim_kalemi where sayim_id = p_sayim order by urun_id loop
    perform pg_advisory_xact_lock(hashtext(r.urun_id::text));
    if r.lot_id is not null then
      select coalesce(sum(miktar), 0) into v_sistem from stok_hareket where lot_id = r.lot_id;
      if r.sayilan_miktar <> v_sistem then
        insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, sayim_id, olusturan)
        values (v_firma, r.urun_id, r.lot_id, r.sayilan_miktar - v_sistem, 'sayim', p_sayim, auth.uid());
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
        values (v_firma, r.urun_id, l.lot_id, -least(l.kalan, v_eksik), 'sayim', p_sayim, auth.uid());
        v_eksik := v_eksik - least(l.kalan, v_eksik);
      end loop;
      if v_eksik > 0 then
        insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, sayim_id, olusturan)
        values (v_firma, r.urun_id, null, -v_eksik, 'sayim', p_sayim, auth.uid());
      end if;
    end if;
  end loop;
end $$;

-- 8 -------------------------------------------------------------------
-- Yanlışlıkla başlatılan ya da yarıda bırakılan sayım stoka dokunmadan silinir
create function sayim_vazgec(p_sayim uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if aktif_rol() not in ('patron', 'depo') then raise exception 'Bu işlem için yetkiniz yok'; end if;
  delete from sayim where id = p_sayim and firma_id = aktif_firma_id() and durum = 'acik';
  if not found then raise exception 'Açık sayım bulunamadı'; end if;
end $$;

revoke execute on function sayim_vazgec(uuid) from public, anon;
grant execute on function sayim_vazgec(uuid) to authenticated;
