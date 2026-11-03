-- =====================================================================
-- Güvenlik sıkılaştırma ve güvenli iade (11. hafta)
-- supabase/tests/10_guvenlik.sql denetiminde bulunan açıkları kapatır.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Firma tutarlılığı: bir kayıt yalnızca kendi firmasının kayıtlarına bağlanabilir.
--    RLS yeni satırın firma_id'sini denetler ama yabancı anahtarların gösterdiği
--    kaydın firmasını denetlemez; bu tetikleyici o boşluğu kapatır.
--    Argümanlar: 'kolon:tablo'
-- ---------------------------------------------------------------------
create function firma_tutarliligi() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  i int;
  v_kolon text;
  v_tablo text;
  v_deger uuid;
  v_var boolean;
begin
  for i in 0 .. tg_nargs - 1 loop
    v_kolon := split_part(tg_argv[i], ':', 1);
    v_tablo := split_part(tg_argv[i], ':', 2);
    v_deger := (to_jsonb(new) ->> v_kolon)::uuid;
    if v_deger is not null then
      execute format('select exists (select 1 from %I where id = $1 and firma_id = $2)', v_tablo)
        into v_var using v_deger, new.firma_id;
      if not v_var then
        raise exception 'Bu kayıt işletmenize ait değil' using errcode = '42501';
      end if;
    end if;
  end loop;
  return new;
end $$;

create trigger firma_tutarliligi before insert or update on kasa_hareket
  for each row execute function firma_tutarliligi('cari_id:cari', 'gider_kategori_id:gider_kategori', 'islem_id:islem');
create trigger firma_tutarliligi before insert or update on urun
  for each row execute function firma_tutarliligi('kategori_id:kategori');
create trigger firma_tutarliligi before insert or update on urun_barkod
  for each row execute function firma_tutarliligi('urun_id:urun');
create trigger firma_tutarliligi before insert or update on lot
  for each row execute function firma_tutarliligi('urun_id:urun');
create trigger firma_tutarliligi before insert or update on sayim_kalemi
  for each row execute function firma_tutarliligi('sayim_id:sayim', 'urun_id:urun', 'lot_id:lot');
create trigger firma_tutarliligi before insert or update on urun_eslestirme
  for each row execute function firma_tutarliligi('urun_id:urun', 'tedarikci_id:cari');
create trigger firma_tutarliligi before insert or update on islem
  for each row execute function firma_tutarliligi('cari_id:cari');
create trigger firma_tutarliligi before insert or update on islem_kalemi
  for each row execute function firma_tutarliligi('islem_id:islem', 'urun_id:urun');
create trigger firma_tutarliligi before insert or update on stok_hareket
  for each row execute function firma_tutarliligi('urun_id:urun', 'lot_id:lot', 'sayim_id:sayim');

-- Stok hareketi ve sayım kalemindeki parti, aynı ürünün partisi olmalı
create function lot_urun_tutarliligi() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.lot_id is not null
     and not exists (select 1 from lot where id = new.lot_id and urun_id = new.urun_id) then
    raise exception 'Seçilen parti bu ürüne ait değil';
  end if;
  return new;
end $$;
create trigger lot_urun_tutarliligi before insert or update on stok_hareket
  for each row execute function lot_urun_tutarliligi();
create trigger lot_urun_tutarliligi before insert or update on sayim_kalemi
  for each row execute function lot_urun_tutarliligi();

revoke execute on function firma_tutarliligi() from public, anon, authenticated;
revoke execute on function lot_urun_tutarliligi() from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 2) Lisans: patron kullanıcı limitini değiştiremez; pasif kullanıcıyı yeniden
--    açmak da limite tabidir.
-- ---------------------------------------------------------------------
revoke update on firma from authenticated;
grant update (ad, vergi_no, telefon, adres, eksi_stok_izni) on firma to authenticated;

drop trigger kullanici_limit on kullanici;
create or replace function kullanici_limit_kontrol() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.aktif
     and (tg_op = 'INSERT' or not old.aktif or old.firma_id <> new.firma_id)
     and (select count(*) from kullanici where firma_id = new.firma_id and aktif and id <> new.id)
         >= (select kullanici_limiti from firma where id = new.firma_id) then
    raise exception 'Lisanstaki kullanıcı limitine ulaşıldı';
  end if;
  return new;
end $$;
create trigger kullanici_limit before insert or update on kullanici
  for each row execute function kullanici_limit_kontrol();

-- ---------------------------------------------------------------------
-- 3) Güvenli iade: iade, asıl işleme bağlanır. Fiyat ve iskonto istemciden değil
--    asıl işlemden alınır; satılandan fazlası iade edilemez.
-- ---------------------------------------------------------------------
alter table islem add column asil_islem_id uuid references islem(id);
create index on islem (asil_islem_id);

-- p_kalemler: [{"kalem_id": "...", "miktar": 2}]
-- p_para_iadesi: true ise tutar kasadan ödenir / kasaya alınır, false ise cari bakiyeden düşülür
create function iade_kaydet(p_asil uuid, p_kalemler jsonb, p_para_iadesi boolean) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  a islem%rowtype;
  v_kalemler jsonb := '[]'::jsonb;
  v_ara numeric := 0;
  v_iskonto numeric;
  v_genel numeric;
  v_id uuid;
  r record;
begin
  select * into a from islem where id = p_asil and firma_id = v_firma;
  if not found then raise exception 'İşlem bulunamadı'; end if;
  if a.durum <> 'aktif' then raise exception 'İptal edilmiş işlem iade edilemez'; end if;
  if a.tip not in ('satis', 'alis') then raise exception 'Bu işlem iade edilemez'; end if;

  for r in
    select k.urun_id, k.birim_fiyat, k.iskonto_orani, k.kdv_orani, (g.e ->> 'miktar')::numeric as miktar
    from jsonb_array_elements(p_kalemler) g(e)
    join islem_kalemi k on k.id = (g.e ->> 'kalem_id')::uuid and k.islem_id = p_asil
    where (g.e ->> 'miktar')::numeric > 0
  loop
    v_ara := v_ara + round(r.miktar * r.birim_fiyat * (1 - r.iskonto_orani / 100), 2);
    v_kalemler := v_kalemler || jsonb_build_object(
      'urun_id', r.urun_id, 'miktar', r.miktar, 'birim_fiyat', r.birim_fiyat,
      'iskonto_orani', r.iskonto_orani, 'kdv_orani', r.kdv_orani);
  end loop;
  if jsonb_array_length(v_kalemler) = 0 then raise exception 'İade edilecek ürün seçin'; end if;
  if jsonb_array_length(v_kalemler) <> (select count(*) from jsonb_array_elements(p_kalemler) g(e) where (g.e ->> 'miktar')::numeric > 0) then
    raise exception 'İade kalemleri asıl işlemle eşleşmiyor';
  end if;

  -- Eş zamanlı iki iade aynı miktarı geçemesin
  perform pg_advisory_xact_lock(hashtext(p_asil::text));

  -- Ürün başına: asıl miktar >= önceki iadeler + bu iade
  for r in
    select u.urun_id, u.istenen,
           (select coalesce(sum(k.miktar), 0) from islem_kalemi k where k.islem_id = p_asil and k.urun_id = u.urun_id) as asil,
           (select coalesce(sum(k.miktar), 0) from islem_kalemi k join islem i on i.id = k.islem_id
             where i.asil_islem_id = p_asil and i.durum = 'aktif' and k.urun_id = u.urun_id) as onceki
    from (select (e ->> 'urun_id')::uuid as urun_id, sum((e ->> 'miktar')::numeric) as istenen
          from jsonb_array_elements(v_kalemler) e group by 1) u
  loop
    if r.istenen + r.onceki > r.asil then
      raise exception 'Satılandan fazlası iade edilemez (kalan: %)', r.asil - r.onceki;
    end if;
  end loop;

  -- Fişin genel iskontosu iadeye orantılı yansır: ödenenden fazlası iade edilmez
  v_iskonto := case when a.ara_toplam > 0 then round(v_ara * a.iskonto_tutar / a.ara_toplam, 2) else 0 end;
  v_genel := v_ara - v_iskonto;

  v_id := islem_kaydet(jsonb_build_object(
    'tip', case a.tip when 'satis' then 'satis_iade' else 'alis_iade' end,
    'cari_id', a.cari_id,
    'kalemler', v_kalemler,
    'iskonto_tutar', v_iskonto,
    -- Carisiz (perakende) işlemde iade her zaman para iadesidir
    'odenen_tutar', case when p_para_iadesi or a.cari_id is null then v_genel else 0 end,
    'odeme_yontemi', 'nakit',
    'aciklama', 'İade'
  ));
  update islem set asil_islem_id = p_asil where id = v_id;
  return v_id;
end $$;

revoke execute on function iade_kaydet(uuid, jsonb, boolean) from public, anon;
grant execute on function iade_kaydet(uuid, jsonb, boolean) to authenticated;

-- Aktif iadesi olan işlem iptal edilemez (stok ve para iki kez geri dönerdi)
create or replace function islem_iptal(p_islem uuid, p_neden text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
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

  insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, islem_kalemi_id, aciklama, olusturan)
  select h.firma_id, h.urun_id, h.lot_id, -h.miktar, 'iptal', h.islem_kalemi_id, p_neden, auth.uid()
  from stok_hareket h
  join islem_kalemi k on k.id = h.islem_kalemi_id
  where k.islem_id = p_islem and h.tur <> 'iptal';

  update kasa_hareket set durum = 'iptal' where islem_id = p_islem;
end $$;
