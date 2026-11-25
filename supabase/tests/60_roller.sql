-- Özel roller: her yetki yalnızca kendi kapısını açar; rol yönetimi yalnızca patronda
\pset format unaligned
\pset tuples_only on
\set QUIET on
insert into auth.users select ('00000000-0000-0000-0000-00000000f7' || lpad(i::text, 2, '0'))::uuid from generate_series(1, 9) i;
insert into firma (id, ad, kullanici_limiti) values ('f7000000-0000-0000-0000-000000000000','Roller',20),('f8000000-0000-0000-0000-000000000000','Başka',5);
insert into calisan_rolu (id, firma_id, ad, yetkiler) values
 ('f7100000-0000-0000-0000-000000000001','f7000000-0000-0000-0000-000000000000','Garson','{satis}'),
 ('f7100000-0000-0000-0000-000000000002','f7000000-0000-0000-0000-000000000000','Müdür','{satis,kasa,depo,urun,iptal}'),
 ('f7100000-0000-0000-0000-000000000003','f7000000-0000-0000-0000-000000000000','Muhasebe','{rapor,kasa}'),
 ('f7100000-0000-0000-0000-000000000004','f7000000-0000-0000-0000-000000000000','Stajyer','{}'),
 ('f7100000-0000-0000-0000-000000000009','f8000000-0000-0000-0000-000000000000','Yabancı','{rapor}');
insert into kullanici (id, firma_id, ad_soyad, rol, rol_id) values
 ('00000000-0000-0000-0000-00000000f701','f7000000-0000-0000-0000-000000000000','Patron','patron',null),
 ('00000000-0000-0000-0000-00000000f702','f7000000-0000-0000-0000-000000000000','Garson','ozel','f7100000-0000-0000-0000-000000000001'),
 ('00000000-0000-0000-0000-00000000f703','f7000000-0000-0000-0000-000000000000','Müdür','ozel','f7100000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-00000000f704','f7000000-0000-0000-0000-000000000000','Muhasebe','ozel','f7100000-0000-0000-0000-000000000003'),
 ('00000000-0000-0000-0000-00000000f705','f7000000-0000-0000-0000-000000000000','Stajyer','ozel','f7100000-0000-0000-0000-000000000004'),
 ('00000000-0000-0000-0000-00000000f706','f8000000-0000-0000-0000-000000000000','G Patron','patron',null);
create function pg_temp.esit(ad text, gercek numeric, beklenen numeric) returns text language sql as $$
  select case when gercek = beklenen then 'TAMAM       ' else 'ACIK        ' end || ad || ' (' || coalesce(gercek::text,'yok') || ', beklenen ' || beklenen || ')' $$;
create function pg_temp.red(ad text, komut text) returns text language plpgsql as $$
begin execute komut; return 'ACIK        ' || ad;
exception when others then return 'ENGELLENDI  ' || ad || ': ' || sqlerrm; end $$;
create function pg_temp.u(a text) returns uuid language sql as $$ select id from urun where ad = a and firma_id = aktif_firma_id() $$;
create function pg_temp.c(a text) returns uuid language sql as $$ select id from cari where ad = a and firma_id = aktif_firma_id() $$;
create function pg_temp.stok(a text) returns numeric language sql as $$ select coalesce(sum(miktar),0) from stok_hareket where urun_id = pg_temp.u(a) $$;
create function pg_temp.bak(a text) returns numeric language sql as $$ select bakiye from cari_bakiye where cari_id = pg_temp.c(a) $$;
grant usage on schema public to authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f701';
set role authenticated;
select 'aktar', urun_aktar('[{"ad":"Süt","kdv_orani":0,"alis_fiyati":30,"satis_fiyati":40,"skt_takibi":false,"partiler":[{"miktar":100}]}]') is not null;
select 'alis', islem_kaydet(jsonb_build_object('tip','alis','odenen_tutar',30,'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Süt'),'miktar',1,'birim_fiyat',30)))) is not null;
create temp table a as select id from islem where tip = 'alis' and firma_id = 'f7000000-0000-0000-0000-000000000000';
grant select on a to authenticated;

set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f702';
create temp table s as select islem_kaydet(jsonb_build_object('tip','satis','odenen_tutar',40,'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Süt'),'miktar',1)))) as id;
select pg_temp.esit('Garson satış yapar', (select count(*) from s), 1);
select pg_temp.red('Garson mal kabul yapar', $$select islem_kaydet(jsonb_build_object('tip','alis','odenen_tutar',30,'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Süt'),'miktar',1,'birim_fiyat',30))))$$);
select pg_temp.red('Garson fire yazar', $$select fire_kaydet(pg_temp.u('Süt'), 1, 'bozuldu')$$);
select pg_temp.red('Garson satış iptal eder', $$select islem_iptal((select id from s), 'x')$$);
select pg_temp.red('Garson rapor görür', $$select rapor_ozet(current_date, current_date)$$);
select pg_temp.red('Garson gider yazar', $$insert into kasa_hareket (firma_id, tur, tutar) values ('f7000000-0000-0000-0000-000000000000','gider',1)$$);
select pg_temp.esit('Garson kasayı göremez', (select count(*) from kasa_hareket), 0);
select pg_temp.esit('Garson alışları göremez', (select count(*) from islem where tip = 'alis'), 0);
select pg_temp.esit('Garson alış fiyatını göremez', (select count(*) from urun_gorunum where alis_fiyati is not null), 0);
select pg_temp.esit('Garson satış fiyatını görür', (select satis_fiyati from urun_gorunum where ad = 'Süt'), 40);
with g as (update urun set ad = 'x' where true returning 1) select pg_temp.esit('Garson ürün değiştiremez', (select count(*) from g), 0);
with g as (update kullanici set rol = 'patron' where id = '00000000-0000-0000-0000-00000000f702' returning 1) select pg_temp.esit('Garson kendini patron yapamaz', (select count(*) from g), 0);
with g as (update calisan_rolu set yetkiler = '{rapor}' returning 1) select pg_temp.esit('Garson rol yetkisini değiştiremez', (select count(*) from g), 0);
select pg_temp.red('Garson rol açar', $$insert into calisan_rolu (firma_id, ad) values ('f7000000-0000-0000-0000-000000000000','X')$$);
select pg_temp.red('Garson kurulum yapar', $$select kurulum_durumu()$$);

set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f703';
select 'alis', islem_kaydet(jsonb_build_object('tip','alis','odenen_tutar',30,'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Süt'),'miktar',1,'birim_fiyat',30)))) is not null;
select 'fire', fire_kaydet(pg_temp.u('Süt'), 1, 'bozuldu') is null;
with g as (update urun set satis_fiyati = 45 where ad = 'Süt' returning 1) select pg_temp.esit('Müdür fiyat değiştirir', (select count(*) from g), 1);
insert into kasa_hareket (id, firma_id, tur, tutar) values ('f7300000-0000-0000-0000-000000000001','f7000000-0000-0000-0000-000000000000','gider',10);
select 'kasa iptal', kasa_iptal('f7300000-0000-0000-0000-000000000001', 'x') is null;
select pg_temp.esit('Müdür giderini iptal etti', (select count(*) from kasa_hareket where id = 'f7300000-0000-0000-0000-000000000001' and durum = 'iptal'), 1);
select 'iptal', islem_iptal((select id from islem where tip = 'satis'), 'x') is null;
select pg_temp.esit('Müdür satış iptal etti', (select count(*) from islem where tip = 'satis' and durum = 'iptal'), 1);
select pg_temp.esit('Müdür alış fiyatını göremez', (select count(*) from urun_gorunum where alis_fiyati is not null), 0);
select pg_temp.red('Müdür rapor görür', $$select rapor_ozet(current_date, current_date)$$);
select pg_temp.red('Müdür çalışan ekler', $$insert into kullanici (id, firma_id, ad_soyad, rol) values ('00000000-0000-0000-0000-00000000f708','f7000000-0000-0000-0000-000000000000','Y','patron')$$);

set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f704';
select pg_temp.esit('Muhasebe raporu görür', (rapor_ozet(current_date, current_date)->>'alis_toplam')::numeric, 60);
select pg_temp.red('Muhasebe satış yapar', $$select islem_kaydet(jsonb_build_object('tip','satis','odenen_tutar',40,'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Süt'),'miktar',1))))$$);
select pg_temp.esit('Muhasebe satışları tek tek göremez', (select count(*) from islem), 0);

set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f705';
select pg_temp.red('Yetkisiz rol satış yapar', $$select islem_kaydet(jsonb_build_object('tip','satis','odenen_tutar',40,'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Süt'),'miktar',1))))$$);
select pg_temp.red('Yetkisiz rol sayım kapatır', $$select sayim_vazgec(gen_random_uuid())$$);
select pg_temp.esit('Yetkisiz rol fiyat göremez', (select count(*) from urun_gorunum where satis_fiyati is not null or alis_fiyati is not null), 0);
select pg_temp.esit('Yetkisiz rol işlem göremez', (select count(*) from islem), 0);

set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f701';
update calisan_rolu set yetkiler = '{satis,iptal}' where ad = 'Garson';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f702';
select pg_temp.esit('Yetki değişikliği anında geçerli', (yetki('iptal'))::int, 1);
select pg_temp.red('Satış yetkilisi alışı kimliğiyle iptal edemez', $$select islem_iptal((select id from a), 'x')$$);
select pg_temp.red('Kasasız iptal yetkisi kasa kaydına yetmez', $$select kasa_iptal(gen_random_uuid(), 'x')$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f701';
select pg_temp.red('Tanımsız yetki', $$insert into calisan_rolu (firma_id, ad, yetkiler) values ('f7000000-0000-0000-0000-000000000000','X','{patron}')$$);
select pg_temp.red('Aynı adlı rol', $$insert into calisan_rolu (firma_id, ad) values ('f7000000-0000-0000-0000-000000000000','GARSON')$$);
select pg_temp.red('Başka firmanın rolünü bağlar', $$update kullanici set rol_id = 'f7100000-0000-0000-0000-000000000009' where id = '00000000-0000-0000-0000-00000000f702'$$);
select pg_temp.red('Kullanılan rolü siler', $$delete from calisan_rolu where ad = 'Garson'$$);
select pg_temp.red('Rolsüz özel çalışan', $$update kullanici set rol = 'ozel', rol_id = null where id = '00000000-0000-0000-0000-00000000f702'$$);
select pg_temp.red('Tek patron kendini özel role düşürür', $$update kullanici set rol = 'ozel', rol_id = 'f7100000-0000-0000-0000-000000000001' where id = '00000000-0000-0000-0000-00000000f701'$$);
update kullanici set rol = 'depo' where id = '00000000-0000-0000-0000-00000000f702';
select pg_temp.esit('Hazır role dönünce özel rol kalkar', (select count(*) from kullanici where id = '00000000-0000-0000-0000-00000000f702' and rol_id is null), 1);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f702';
select pg_temp.esit('Eski yetkisi bitti', (yetki('satis'))::int, 0);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f706';
select pg_temp.esit('Başka firma rolleri göremez', (select count(*) from calisan_rolu where firma_id = 'f7000000-0000-0000-0000-000000000000'), 0);
