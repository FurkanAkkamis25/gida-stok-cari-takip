-- =====================================================================
-- Gıda İşletmeleri İçin Stok ve Cari Hesap Takip Sistemi
-- İlk veritabanı şeması (Supabase / PostgreSQL 15+)
--
-- Temel kurallar:
--   * Her tablo firma_id taşır; firmalar satır bazlı güvenlik (RLS) ile ayrılır.
--   * Stok miktarı hiçbir yerde elle tutulmaz; stok_hareket tablosunun toplamıdır.
--   * Cari bakiye de hesaplanır: işlemler (satış/alış/iade) + kasa hareketleri.
--   * Satış, alış, iptal, fire ve sayım yalnızca RPC fonksiyonlarıyla yapılır;
--     böylece stok, cari ve kasa tek bir veritabanı işleminde (transaction) güncellenir.
--   * Fiyatlar KDV DAHİL girilir; KDV tutarı içinden hesaplanır.
-- =====================================================================

create extension if not exists pg_trgm;

-- ---------------------------------------------------------------------
-- Sabit değer listeleri
-- ---------------------------------------------------------------------
create type kullanici_rol   as enum ('patron', 'satis', 'depo');
create type cari_tip        as enum ('musteri', 'tedarikci');
create type urun_birim      as enum ('adet', 'kg', 'lt');
create type islem_tip       as enum ('satis', 'alis', 'satis_iade', 'alis_iade');
create type kayit_durum     as enum ('aktif', 'iptal');
create type odeme_yontemi   as enum ('nakit', 'kart', 'havale');
create type kasa_tur        as enum ('tahsilat', 'odeme', 'gider');
create type hareket_tur     as enum ('satis', 'alis', 'satis_iade', 'alis_iade', 'fire', 'sayim', 'iptal');
create type fire_neden      as enum ('skt_gecti', 'bozuldu', 'hasarli', 'kayip', 'diger');
create type sayim_durum     as enum ('acik', 'tamamlandi');

-- ---------------------------------------------------------------------
-- Firma ve kullanıcılar
-- ---------------------------------------------------------------------
create table firma (
  id                 uuid primary key default gen_random_uuid(),
  ad                 text not null,
  vergi_no           text,
  telefon            text,
  adres              text,
  eksi_stok_izni     boolean not null default false,
  kullanici_limiti   int not null default 3,
  olusturma          timestamptz not null default now()
);

-- Supabase Auth kullanıcısını bir firmaya ve role bağlar
create table kullanici (
  id          uuid primary key references auth.users(id) on delete cascade,
  firma_id    uuid not null references firma(id) on delete cascade,
  ad_soyad    text not null,
  rol         kullanici_rol not null default 'satis',
  aktif       boolean not null default true,
  olusturma   timestamptz not null default now()
);
create index on kullanici (firma_id);

-- Bildirim (FCM) için cihaz anahtarları
create table cihaz_token (
  token         text primary key,
  kullanici_id  uuid not null references kullanici(id) on delete cascade,
  firma_id      uuid not null references firma(id) on delete cascade,
  platform      text not null default 'android',
  guncelleme    timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Ürünler
-- ---------------------------------------------------------------------
create table kategori (
  id        uuid primary key default gen_random_uuid(),
  firma_id  uuid not null references firma(id) on delete cascade,
  ad        text not null,
  unique (firma_id, ad)
);

create table urun (
  id            uuid primary key default gen_random_uuid(),
  firma_id      uuid not null references firma(id) on delete cascade,
  kategori_id   uuid references kategori(id) on delete set null,
  ad            text not null,
  birim         urun_birim not null default 'adet',
  kdv_orani     numeric(5,2) not null default 1 check (kdv_orani >= 0),
  alis_fiyati   numeric(14,2) not null default 0 check (alis_fiyati >= 0),
  satis_fiyati  numeric(14,2) not null default 0 check (satis_fiyati >= 0),
  kritik_stok   numeric(14,3) not null default 0,
  skt_takibi    boolean not null default true,
  sik_kullanilan boolean not null default false,
  aktif         boolean not null default true,
  olusturma     timestamptz not null default now()
);
create index on urun (firma_id);

-- Bir ürünün birden fazla barkodu olabilir (adet barkodu, koli barkodu...)
-- carpan: bu barkod okutulunca kaç temel birim eklenir (koli = 12 adet gibi)
create table urun_barkod (
  id        uuid primary key default gen_random_uuid(),
  firma_id  uuid not null references firma(id) on delete cascade,
  urun_id   uuid not null references urun(id) on delete cascade,
  barkod    text not null,
  carpan    numeric(14,3) not null default 1 check (carpan > 0),
  aciklama  text,
  unique (firma_id, barkod)
);
create index on urun_barkod (urun_id);

-- Parti / lot: son kullanma tarihi bu seviyede tutulur
create table lot (
  id            uuid primary key default gen_random_uuid(),
  firma_id      uuid not null references firma(id) on delete cascade,
  urun_id       uuid not null references urun(id) on delete cascade,
  lot_no        text not null,
  skt           date,
  giris_tarihi  timestamptz not null default now()
);
create index on lot (urun_id, skt);

-- ---------------------------------------------------------------------
-- Cari hesaplar (müşteri ve tedarikçi tek tabloda)
-- ---------------------------------------------------------------------
create table cari (
  id                   uuid primary key default gen_random_uuid(),
  firma_id             uuid not null references firma(id) on delete cascade,
  tip                  cari_tip not null,
  ad                   text not null,
  telefon              text,
  vergi_no             text,
  adres                text,
  varsayilan_vade_gun  int not null default 0 check (varsayilan_vade_gun >= 0),
  notlar               text,
  aktif                boolean not null default true,
  olusturma            timestamptz not null default now()
);
create index on cari (firma_id, tip);
create index cari_ad_trgm on cari using gin (lower(ad) gin_trgm_ops);

-- ---------------------------------------------------------------------
-- İşlemler: satış, alış ve iadeler (fiş başlığı + kalemler)
-- Kalemsiz işlem = "ürünsüz" işlem (ör. Ahmet Bey'e 500 TL veresiye)
-- ---------------------------------------------------------------------
create table islem (
  id             uuid primary key default gen_random_uuid(),
  firma_id       uuid not null references firma(id) on delete cascade,
  tip            islem_tip not null,
  cari_id        uuid references cari(id),            -- null = perakende
  tarih          timestamptz not null default now(),
  vade_tarihi    date,
  ara_toplam     numeric(14,2) not null default 0,
  iskonto_tutar  numeric(14,2) not null default 0,
  kdv_tutar      numeric(14,2) not null default 0,
  genel_toplam   numeric(14,2) not null default 0,
  aciklama       text,
  durum          kayit_durum not null default 'aktif',
  iptal_nedeni   text,
  olusturan      uuid references kullanici(id),
  olusturma      timestamptz not null default now()
);
create index on islem (firma_id, tarih desc);
create index on islem (cari_id);

create table islem_kalemi (
  id             uuid primary key default gen_random_uuid(),
  firma_id       uuid not null references firma(id) on delete cascade,
  islem_id       uuid not null references islem(id) on delete cascade,
  urun_id        uuid not null references urun(id),
  miktar         numeric(14,3) not null check (miktar > 0),  -- temel birim cinsinden
  birim_fiyat    numeric(14,2) not null check (birim_fiyat >= 0),
  iskonto_orani  numeric(5,2) not null default 0 check (iskonto_orani between 0 and 100),
  kdv_orani      numeric(5,2) not null default 0,
  satir_toplam   numeric(14,2) not null
);
create index on islem_kalemi (islem_id);

-- ---------------------------------------------------------------------
-- Stok hareketleri: stoğun tek doğruluk kaynağı
-- miktar: + giriş, - çıkış
-- ---------------------------------------------------------------------
create table stok_hareket (
  id               uuid primary key default gen_random_uuid(),
  firma_id         uuid not null references firma(id) on delete cascade,
  urun_id          uuid not null references urun(id),
  lot_id           uuid references lot(id),
  miktar           numeric(14,3) not null check (miktar <> 0),
  tur              hareket_tur not null,
  islem_kalemi_id  uuid references islem_kalemi(id),
  sayim_id         uuid,
  fire_nedeni      fire_neden,
  aciklama         text,
  tarih            timestamptz not null default now(),
  olusturan        uuid references kullanici(id),
  check ((tur = 'fire') = (fire_nedeni is not null))
);
create index on stok_hareket (urun_id, tarih);
create index on stok_hareket (lot_id);
create index on stok_hareket (islem_kalemi_id);

-- ---------------------------------------------------------------------
-- Kasa: tahsilat, ödeme ve giderler
-- islem_id doluysa bu hareket bir satış/alışın peşin ödenen kısmıdır
-- ---------------------------------------------------------------------
create table gider_kategori (
  id        uuid primary key default gen_random_uuid(),
  firma_id  uuid not null references firma(id) on delete cascade,
  ad        text not null,
  unique (firma_id, ad)
);

create table kasa_hareket (
  id                 uuid primary key default gen_random_uuid(),
  firma_id           uuid not null references firma(id) on delete cascade,
  tur                kasa_tur not null,
  yontem             odeme_yontemi not null default 'nakit',
  tutar              numeric(14,2) not null check (tutar > 0),
  cari_id            uuid references cari(id),
  islem_id           uuid references islem(id),
  gider_kategori_id  uuid references gider_kategori(id),
  aciklama           text,
  tarih              timestamptz not null default now(),
  durum              kayit_durum not null default 'aktif',
  olusturan          uuid references kullanici(id) default auth.uid(),
  check (tur <> 'gider' or cari_id is null),
  check (tur = 'gider' or cari_id is not null or islem_id is not null)
);
create index on kasa_hareket (firma_id, tarih desc);
create index on kasa_hareket (cari_id);

-- ---------------------------------------------------------------------
-- Sayım
-- ---------------------------------------------------------------------
create table sayim (
  id         uuid primary key default gen_random_uuid(),
  firma_id   uuid not null references firma(id) on delete cascade,
  aciklama   text,
  durum      sayim_durum not null default 'acik',
  tarih      timestamptz not null default now(),
  olusturan  uuid references kullanici(id) default auth.uid()
);

create table sayim_kalemi (
  id              uuid primary key default gen_random_uuid(),
  firma_id        uuid not null references firma(id) on delete cascade,
  sayim_id        uuid not null references sayim(id) on delete cascade,
  urun_id         uuid not null references urun(id),
  lot_id          uuid references lot(id),
  sayilan_miktar  numeric(14,3) not null check (sayilan_miktar >= 0),
  unique nulls not distinct (sayim_id, urun_id, lot_id)
);

alter table stok_hareket
  add constraint stok_hareket_sayim_fk foreign key (sayim_id) references sayim(id);

-- ---------------------------------------------------------------------
-- Yapay zeka: irsaliye satırı -> ürün eşleştirme hafızası
-- Kullanıcı OCR sonucunu düzelttikçe burası dolar, sistem "öğrenir"
-- ---------------------------------------------------------------------
create table urun_eslestirme (
  id               uuid primary key default gen_random_uuid(),
  firma_id         uuid not null references firma(id) on delete cascade,
  tedarikci_id     uuid references cari(id) on delete cascade,
  okunan_metin     text not null,   -- normalize edilmiş hali
  urun_id          uuid not null references urun(id) on delete cascade,
  kullanim_sayisi  int not null default 1,
  son_kullanim     timestamptz not null default now(),
  unique nulls not distinct (firma_id, tedarikci_id, okunan_metin)
);

-- ---------------------------------------------------------------------
-- Denetim kaydı: işlem, kasa ve ürün değişikliklerinin geçmişi
-- ---------------------------------------------------------------------
create table denetim_kaydi (
  id         bigint generated always as identity primary key,
  firma_id   uuid not null,
  tablo      text not null,
  kayit_id   uuid not null,
  eylem      text not null,
  eski       jsonb,
  yeni       jsonb,
  kullanici  uuid default auth.uid(),
  tarih      timestamptz not null default now()
);
create index on denetim_kaydi (firma_id, tablo, kayit_id);

-- =====================================================================
-- Yardımcı fonksiyonlar
-- =====================================================================

-- Oturumdaki kullanıcının firması ve rolü
create function aktif_firma_id() returns uuid
language sql stable security definer set search_path = public as $$
  select firma_id from kullanici where id = auth.uid() and aktif
$$;

create function aktif_rol() returns kullanici_rol
language sql stable security definer set search_path = public as $$
  select rol from kullanici where id = auth.uid() and aktif
$$;

-- Karşılaştırma için metni sadeleştirir: küçük harf, Türkçe karakterler ASCII'ye,
-- fazla boşluklar teke. OCR çoğu zaman "ü" yerine "u" okuduğu için gerekli.
create function metin_normalize(p text) returns text
language sql immutable as $$
  select trim(regexp_replace(
           lower(translate(coalesce(p, ''), 'ÇĞİÖŞÜçğıöşüâîû', 'CGIOSUcgiosuaiu')),
           '\s+', ' ', 'g'))
$$;

create index urun_ad_trgm on urun using gin (metin_normalize(ad) gin_trgm_ops);

-- =====================================================================
-- Görünümler (security_invoker: çağıranın RLS kuralları geçerli olur)
-- =====================================================================

-- Ürün bazında anlık stok
create view urun_stok with (security_invoker = true) as
select u.id as urun_id, u.firma_id, u.ad, u.birim, u.kritik_stok,
       coalesce(sum(h.miktar), 0) as miktar
from urun u
left join stok_hareket h on h.urun_id = u.id
group by u.id;

-- Lot bazında kalan miktar
create view lot_stok with (security_invoker = true) as
select l.id as lot_id, l.firma_id, l.urun_id, l.lot_no, l.skt, l.giris_tarihi,
       coalesce(sum(h.miktar), 0) as kalan
from lot l
left join stok_hareket h on h.lot_id = l.id
group by l.id;

-- Rolüne göre fiyatları gizleyen ürün listesi (depocu fiyat görmez,
-- satış elemanı alış fiyatını görmez)
create view urun_gorunum with (security_invoker = true) as
select u.id, u.firma_id, u.kategori_id, u.ad, u.birim, u.kdv_orani,
       case when aktif_rol() = 'patron' then u.alis_fiyati end as alis_fiyati,
       case when aktif_rol() in ('patron', 'satis') then u.satis_fiyati end as satis_fiyati,
       u.kritik_stok, u.skt_takibi, u.sik_kullanilan, u.aktif,
       s.miktar as stok
from urun u
join urun_stok s on s.urun_id = u.id;

-- Cari bakiye: pozitif = cari bize borçlu (alacağımız), negatif = biz borçluyuz
create view cari_bakiye with (security_invoker = true) as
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
       min(h.vade_tarihi) filter (where h.vade_tarihi is not null) as en_yakin_vade
from cari c
left join hareketler h on h.cari_id = c.id
group by c.id;

-- Kasa durumu (ödeme yöntemine göre)
create view kasa_durum with (security_invoker = true) as
select firma_id, yontem,
       sum(case when tur = 'tahsilat' then tutar else -tutar end) as bakiye
from kasa_hareket
where durum = 'aktif'
group by firma_id, yontem;

-- Ürün başına günlük satış hızı: son 30 günün üstel ağırlıklı ortalaması
-- (yakın günler daha etkili, ağırlık katsayısı 0,9)
create view urun_satis_hizi with (security_invoker = true) as
with gunluk as (
  select h.urun_id, (h.tarih at time zone 'Europe/Istanbul')::date as gun,
         -sum(h.miktar) as satilan
  from stok_hareket h
  join islem_kalemi k on k.id = h.islem_kalemi_id
  join islem i on i.id = k.islem_id and i.durum = 'aktif'
  where h.tur = 'satis' and h.tarih >= now() - interval '30 days'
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
group by u.id;

-- SKT risk analizi: FEFO'ya göre önce SKT'si yakın lotlar satılır varsayımıyla
-- her lotun SKT'ye kadar satılıp satılamayacağını tahmin eder
create view skt_risk with (security_invoker = true) as
with lotlar as (
  select ls.*, coalesce(hz.gunluk_hiz, 0) as gunluk_hiz,
         ls.skt - current_date as kalan_gun,
         sum(ls.kalan) over (partition by ls.urun_id
                             order by ls.skt, ls.giris_tarihi
                             rows unbounded preceding) as kumulatif
  from lot_stok ls
  left join urun_satis_hizi hz on hz.urun_id = ls.urun_id
  where ls.kalan > 0 and ls.skt is not null
)
select l.lot_id, l.firma_id, l.urun_id, u.ad as urun_ad, l.lot_no, l.skt,
       l.kalan, l.kalan_gun, l.gunluk_hiz,
       case when l.gunluk_hiz > 0 then round(l.kumulatif / l.gunluk_hiz, 1) end as tahmini_tukenme_gun,
       case when l.gunluk_hiz > 0
            then round((l.kumulatif / l.gunluk_hiz) / greatest(l.kalan_gun, 1), 2) end as risk_orani,
       -- SKT'ye kadar satılamayacak tahmini miktar
       round(l.kalan - greatest(0, least(l.kalan,
             l.gunluk_hiz * greatest(l.kalan_gun, 0) - (l.kumulatif - l.kalan))), 3) as tahmini_fire,
       case
         when l.kalan_gun < 0 then 'suresi_gecti'
         when l.gunluk_hiz = 0 then case when l.kalan_gun <= 7 then 'yuksek' else 'dusuk' end
         when (l.kumulatif / l.gunluk_hiz) / greatest(l.kalan_gun, 1) > 1 then 'yuksek'
         when (l.kumulatif / l.gunluk_hiz) / greatest(l.kalan_gun, 1) >= 0.7 then 'orta'
         else 'dusuk'
       end as risk_seviye
from lotlar l
join urun u on u.id = l.urun_id;

-- Sipariş önerisi: 7 gün içinde bitecek veya kritik seviyenin altındaki ürünler
create view siparis_onerisi with (security_invoker = true) as
select s.urun_id, s.firma_id, s.ad, s.miktar as stok, s.kritik_stok, hz.gunluk_hiz,
       case when hz.gunluk_hiz > 0 then round(s.miktar / hz.gunluk_hiz, 1) end as kac_gun_yeter,
       -- 14 günlük ihtiyaç kadar öner
       greatest(ceil(hz.gunluk_hiz * 14 - s.miktar), 0) as onerilen_miktar
from urun_stok s
join urun u on u.id = s.urun_id and u.aktif
join urun_satis_hizi hz on hz.urun_id = s.urun_id
where s.miktar <= s.kritik_stok
   or (hz.gunluk_hiz > 0 and s.miktar / hz.gunluk_hiz <= 7);

-- =====================================================================
-- İş kuralı fonksiyonları (RPC)
-- =====================================================================

-- Bir ürünün stoğundan çıkış yapar. Lot verilmemişse ve ürün SKT takipliyse
-- FEFO (ilk SKT'si dolan ilk çıkar) kuralıyla lotlara dağıtır.
create function _stok_cikis(
  p_firma uuid, p_urun uuid, p_lot uuid, p_miktar numeric,
  p_tur hareket_tur, p_kalem uuid, p_fire fire_neden default null, p_aciklama text default null
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_eksi_izin boolean;
  v_skt_takip boolean;
  v_kalan numeric := p_miktar;
  v_mevcut numeric;
  r record;
begin
  -- Aynı ürüne aynı anda yapılan çıkışları sıraya sok (eş zamanlı satış koruması)
  perform pg_advisory_xact_lock(hashtext(p_urun::text));

  select eksi_stok_izni into v_eksi_izin from firma where id = p_firma;
  select skt_takibi into v_skt_takip from urun where id = p_urun and firma_id = p_firma;
  if v_skt_takip is null then
    raise exception 'Ürün bulunamadı';
  end if;

  if p_lot is not null then
    select kalan into v_mevcut from lot_stok where lot_id = p_lot and urun_id = p_urun;
    if v_mevcut is null then raise exception 'Lot bulunamadı'; end if;
    if v_mevcut < p_miktar and not v_eksi_izin then
      raise exception 'Seçilen lotta yeterli stok yok (mevcut: %)', v_mevcut;
    end if;
    insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, islem_kalemi_id, fire_nedeni, aciklama, olusturan)
    values (p_firma, p_urun, p_lot, -p_miktar, p_tur, p_kalem, p_fire, p_aciklama, auth.uid());
    return;
  end if;

  select coalesce(sum(miktar), 0) into v_mevcut from stok_hareket where urun_id = p_urun;
  if v_mevcut < p_miktar and not v_eksi_izin then
    raise exception 'Yetersiz stok (mevcut: %, istenen: %)', v_mevcut, p_miktar;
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

-- Satış, alış ve iade kaydı. Tek çağrıda: fiş + kalemler + stok + kasa.
--
-- Örnek parametre:
-- {
--   "tip": "satis", "cari_id": "...", "vade_tarihi": "2026-11-20",
--   "iskonto_tutar": 0, "odenen_tutar": 400, "odeme_yontemi": "nakit",
--   "aciklama": "...",
--   "tutar": 500,                         -- sadece ürünsüz işlemde
--   "kalemler": [
--     {"urun_id": "...", "miktar": 2, "birim_fiyat": 185, "iskonto_orani": 0,
--      "lot_id": null, "lot_no": "L123", "skt": "2026-12-01"}   -- lot_no/skt alışta
--   ]
-- }
create function islem_kaydet(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_firma   uuid := aktif_firma_id();
  v_rol     kullanici_rol := aktif_rol();
  v_tip     islem_tip := (p->>'tip')::islem_tip;
  v_cari    uuid := nullif(p->>'cari_id', '')::uuid;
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

  insert into islem (firma_id, tip, cari_id, aciklama, olusturan)
  values (v_firma, v_tip, v_cari, p->>'aciklama', auth.uid())
  returning id into v_islem;

  for k in select * from jsonb_array_elements(coalesce(p->'kalemler', '[]'::jsonb))
  loop
    select * into v_urun from urun where id = (k->>'urun_id')::uuid and firma_id = v_firma;
    if not found then raise exception 'Ürün bulunamadı'; end if;

    v_miktar   := (k->>'miktar')::numeric;
    v_fiyat    := coalesce((k->>'birim_fiyat')::numeric,
                           case when v_tip in ('satis', 'satis_iade') then v_urun.satis_fiyati else v_urun.alis_fiyati end);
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
    else
      perform _stok_cikis(v_firma, v_urun.id, v_lot, v_miktar, v_tip::text::hareket_tur, v_kalem);
    end if;
  end loop;

  -- Ürünsüz işlem: tutar doğrudan girilir
  if v_ara = 0 then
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

-- İşlem iptali: kayıt silinmez, ters stok hareketi yazılır ve kasa kaydı iptal edilir
create function islem_iptal(p_islem uuid, p_neden text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
begin
  if aktif_rol() is distinct from 'patron' then
    raise exception 'İşlem iptali sadece yönetici tarafından yapılabilir';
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

-- Fire / zayi kaydı
create function fire_kaydet(p_urun uuid, p_miktar numeric, p_neden fire_neden,
                            p_lot uuid default null, p_aciklama text default null)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if aktif_firma_id() is null then raise exception 'Oturum bulunamadı'; end if;
  if p_miktar <= 0 then raise exception 'Miktar sıfırdan büyük olmalı'; end if;
  perform _stok_cikis(aktif_firma_id(), p_urun, p_lot, p_miktar, 'fire', null, p_neden, p_aciklama);
end $$;

-- Sayımı tamamlar: sayılan ile sistemdeki miktar farkı kadar düzeltme hareketi yazar
create function sayim_tamamla(p_sayim uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid := aktif_firma_id();
  r record;
  v_sistem numeric;
begin
  if aktif_rol() not in ('patron', 'depo') then raise exception 'Bu işlem için yetkiniz yok'; end if;
  update sayim set durum = 'tamamlandi'
   where id = p_sayim and firma_id = v_firma and durum = 'acik';
  if not found then raise exception 'Açık sayım bulunamadı'; end if;

  for r in select * from sayim_kalemi where sayim_id = p_sayim loop
    if r.lot_id is null then
      select coalesce(sum(miktar), 0) into v_sistem from stok_hareket where urun_id = r.urun_id;
    else
      select coalesce(sum(miktar), 0) into v_sistem from stok_hareket where lot_id = r.lot_id;
    end if;
    if r.sayilan_miktar <> v_sistem then
      insert into stok_hareket (firma_id, urun_id, lot_id, miktar, tur, sayim_id, olusturan)
      values (v_firma, r.urun_id, r.lot_id, r.sayilan_miktar - v_sistem, 'sayim', p_sayim, auth.uid());
    end if;
  end loop;
end $$;

-- Barkoddan ürün bulma (çarpan ile birlikte: koli barkodu okutulunca 12 adet gibi)
create function barkod_bul(p_barkod text)
returns table (urun_id uuid, ad text, carpan numeric)
language sql stable security invoker set search_path = public as $$
  select u.id, u.ad, b.carpan
  from urun_barkod b join urun u on u.id = b.urun_id
  where b.barkod = trim(p_barkod) and u.aktif
$$;

-- Yapay zeka: irsaliyeden okunan bir satır için en olası ürünleri döndürür.
-- Önce öğrenilmiş eşleştirmelere, sonra isim benzerliğine (trigram) bakar.
create function urun_eslestir(p_metin text, p_tedarikci uuid default null)
returns table (urun_id uuid, ad text, skor real, kaynak text)
language sql stable security invoker set search_path = public as $$
  (select e.urun_id, u.ad, 1.0::real, 'ogrenilmis'
     from urun_eslestirme e join urun u on u.id = e.urun_id
    where e.okunan_metin = metin_normalize(p_metin)
      and e.tedarikci_id is not distinct from p_tedarikci
    limit 1)
  union all
  (select u.id, u.ad, similarity(metin_normalize(u.ad), metin_normalize(p_metin)), 'benzerlik'
     from urun u
    where u.aktif and metin_normalize(u.ad) % metin_normalize(p_metin)
    order by 3 desc
    limit 5)
  order by 3 desc
$$;

-- Yapay zeka: kullanıcının onayladığı/düzelttiği eşleştirmeyi hafızaya yazar
create function eslestirme_ogren(p_metin text, p_urun uuid, p_tedarikci uuid default null)
returns void
language sql security invoker set search_path = public as $$
  insert into urun_eslestirme (firma_id, tedarikci_id, okunan_metin, urun_id)
  values (aktif_firma_id(), p_tedarikci, metin_normalize(p_metin), p_urun)
  on conflict (firma_id, tedarikci_id, okunan_metin)
  do update set urun_id = excluded.urun_id,
                kullanim_sayisi = urun_eslestirme.kullanim_sayisi + 1,
                son_kullanim = now()
$$;

-- =====================================================================
-- Tetikleyiciler
-- =====================================================================

-- Lisans: firmanın kullanıcı limiti aşılamaz
create function kullanici_limit_kontrol() returns trigger
language plpgsql as $$
begin
  if (select count(*) from kullanici where firma_id = new.firma_id and aktif)
     >= (select kullanici_limiti from firma where id = new.firma_id) then
    raise exception 'Lisanstaki kullanıcı limitine ulaşıldı';
  end if;
  return new;
end $$;
create trigger kullanici_limit before insert on kullanici
for each row execute function kullanici_limit_kontrol();

-- Denetim kaydı
create function denetim_yaz() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into denetim_kaydi (firma_id, tablo, kayit_id, eylem, eski, yeni)
  values (coalesce(new.firma_id, old.firma_id), tg_table_name, coalesce(new.id, old.id),
          lower(tg_op),
          case when tg_op <> 'INSERT' then to_jsonb(old) end,
          case when tg_op <> 'DELETE' then to_jsonb(new) end);
  return coalesce(new, old);
end $$;
-- islem_kaydet toplamları aynı transaction içinde yazar; bu ilk güncelleme kayda geçmesin
create trigger denetim after update or delete on islem         for each row
  when (old is null or old.olusturma <> now()) execute function denetim_yaz();
create trigger denetim after update or delete on kasa_hareket  for each row execute function denetim_yaz();
create trigger denetim after update or delete on urun          for each row execute function denetim_yaz();

-- =====================================================================
-- Satır bazlı güvenlik (RLS)
-- Her kullanıcı yalnızca kendi firmasının verisini görür.
-- islem, islem_kalemi ve stok_hareket tablolarına doğrudan yazma izni yoktur;
-- yazma yalnızca yukarıdaki RPC fonksiyonlarıyla yapılır.
-- =====================================================================
alter table firma            enable row level security;
alter table kullanici        enable row level security;
alter table cihaz_token      enable row level security;
alter table kategori         enable row level security;
alter table urun             enable row level security;
alter table urun_barkod      enable row level security;
alter table lot              enable row level security;
alter table cari             enable row level security;
alter table islem            enable row level security;
alter table islem_kalemi     enable row level security;
alter table stok_hareket     enable row level security;
alter table gider_kategori   enable row level security;
alter table kasa_hareket     enable row level security;
alter table sayim            enable row level security;
alter table sayim_kalemi     enable row level security;
alter table urun_eslestirme  enable row level security;
alter table denetim_kaydi    enable row level security;

create policy firma_oku on firma for select using (id = aktif_firma_id());
create policy firma_guncelle on firma for update
  using (id = aktif_firma_id() and aktif_rol() = 'patron');

create policy kullanici_oku on kullanici for select using (firma_id = aktif_firma_id());
create policy kullanici_yonet on kullanici for all
  using (firma_id = aktif_firma_id() and aktif_rol() = 'patron')
  with check (firma_id = aktif_firma_id() and aktif_rol() = 'patron');

create policy cihaz_kendi on cihaz_token for all
  using (kullanici_id = auth.uid())
  with check (kullanici_id = auth.uid() and firma_id = aktif_firma_id());

-- Firma içinde herkesin okuyup yazabildiği tanım tabloları; silme sadece patron
do $$
declare t text;
begin
  foreach t in array array['kategori', 'urun', 'urun_barkod', 'cari', 'gider_kategori',
                           'kasa_hareket', 'sayim', 'sayim_kalemi', 'urun_eslestirme']
  loop
    execute format('create policy %1$s_oku on %1$I for select using (firma_id = aktif_firma_id())', t);
    execute format('create policy %1$s_ekle on %1$I for insert with check (firma_id = aktif_firma_id())', t);
    execute format('create policy %1$s_guncelle on %1$I for update using (firma_id = aktif_firma_id()) with check (firma_id = aktif_firma_id())', t);
    execute format('create policy %1$s_sil on %1$I for delete using (firma_id = aktif_firma_id() and aktif_rol() = ''patron'')', t);
  end loop;
end $$;

-- Ürün fiyatları ve kasa sadece yetkili rollere: depocu ürünü değiştiremez, kasayı göremez
drop policy urun_guncelle on urun;
create policy urun_guncelle on urun for update
  using (firma_id = aktif_firma_id() and aktif_rol() = 'patron')
  with check (firma_id = aktif_firma_id());
drop policy kasa_hareket_oku on kasa_hareket;
create policy kasa_hareket_oku on kasa_hareket for select
  using (firma_id = aktif_firma_id() and aktif_rol() in ('patron', 'satis'));
drop policy kasa_hareket_ekle on kasa_hareket;
create policy kasa_hareket_ekle on kasa_hareket for insert
  with check (firma_id = aktif_firma_id() and aktif_rol() in ('patron', 'satis') and islem_id is null);
drop policy kasa_hareket_guncelle on kasa_hareket;
create policy kasa_hareket_guncelle on kasa_hareket for update
  using (firma_id = aktif_firma_id() and aktif_rol() = 'patron');

-- Yalnızca okunabilen tablolar
create policy lot_oku          on lot          for select using (firma_id = aktif_firma_id());
create policy islem_oku        on islem        for select using (firma_id = aktif_firma_id());
create policy islem_kalemi_oku on islem_kalemi for select using (firma_id = aktif_firma_id());
create policy stok_hareket_oku on stok_hareket for select using (firma_id = aktif_firma_id());
create policy denetim_oku      on denetim_kaydi for select
  using (firma_id = aktif_firma_id() and aktif_rol() = 'patron');

-- =====================================================================
-- Yetkiler (en az yetki ilkesi)
-- Supabase'de "Automatically expose new tables" kapalıyken de açıkken de
-- aynı sonucu verir: giriş yapmamış kullanıcı (anon) hiçbir şeye erişemez,
-- giriş yapmış kullanıcı (authenticated) RLS kurallarının izin verdiği kadarını görür.
-- =====================================================================
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;

grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
grant execute on all functions in schema public to authenticated;

-- Bundan sonra oluşturulacak nesneler de girişsiz kullanıcıya otomatik açılmasın
-- (Supabase panelindeki "Automatically expose new tables" ayarından bağımsız)
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke all on sequences from anon, authenticated;
alter default privileges in schema public revoke execute on functions from anon;

-- İç yardımcı fonksiyon: sadece diğer RPC'ler üzerinden çalışır
revoke execute on function _stok_cikis(uuid, uuid, uuid, numeric, hareket_tur, uuid, fire_neden, text) from authenticated;
