-- Personel, raporlar ve geri alma
\pset format unaligned
\pset tuples_only on
\set QUIET on
insert into auth.users select ('00000000-0000-0000-0000-00000000f5' || lpad(i::text, 2, '0'))::uuid from generate_series(1, 5) i;
insert into firma (id, ad, kullanici_limiti, uretim_yapar) values ('f5000000-0000-0000-0000-000000000000','Rapor',20,true),('f5900000-0000-0000-0000-000000000000','Baska5',5,false);
insert into calisan_rolu (id, firma_id, ad, yetkiler) values ('f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000000','İK','{personel}');
insert into kullanici (id, firma_id, ad_soyad, rol, rol_id) values
 ('00000000-0000-0000-0000-00000000f501','f5000000-0000-0000-0000-000000000000','Patron','patron',null),('00000000-0000-0000-0000-00000000f502','f5000000-0000-0000-0000-000000000000','Satış','satis',null),('00000000-0000-0000-0000-00000000f503','f5000000-0000-0000-0000-000000000000','Depo','depo',null),
 ('00000000-0000-0000-0000-00000000f504','f5000000-0000-0000-0000-000000000000','İK','ozel','f5100000-0000-0000-0000-000000000001'),('00000000-0000-0000-0000-00000000f505','f5900000-0000-0000-0000-000000000000','Başka','patron',null);
create function pg_temp.esit(ad text, gercek numeric, beklenen numeric) returns text language sql as $$
  select case when gercek = beklenen then 'TAMAM       ' else 'ACIK        ' end || ad || ' (' || coalesce(gercek::text,'yok') || ', beklenen ' || beklenen || ')' $$;
create function pg_temp.red(ad text, komut text) returns text language plpgsql as $$
begin execute komut; return 'ACIK        ' || ad;
exception when others then return 'ENGELLENDI  ' || ad || ': ' || sqlerrm; end $$;
create function pg_temp.u(a text) returns uuid language sql as $$ select id from urun where ad = a and firma_id = aktif_firma_id() $$;
create function pg_temp.c(a text) returns uuid language sql as $$ select id from cari where ad = a and firma_id = aktif_firma_id() $$;
create function pg_temp.stok(a text) returns numeric language sql as $$ select coalesce(sum(miktar),0) from stok_hareket where urun_id = pg_temp.u(a) $$;
create function pg_temp.bak(a text) returns numeric language sql as $$ select bakiye from cari_bakiye where cari_id = pg_temp.c(a) $$;
create function pg_temp.kasa() returns numeric language sql as $$ select coalesce(sum(bakiye),0) from kasa_durum $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f501';
set role authenticated;
create temp table ak as select urun_aktar('[{"ad":"Süt","kdv_orani":10,"alis_fiyati":55,"satis_fiyati":110,"partiler":[{"miktar":10,"skt":"2030-01-01"}]},{"ad":"Un","kdv_orani":0,"tur":"malzeme","alis_fiyati":20,"skt_takibi":false,"partiler":[{"miktar":50}]},{"ad":"Yanlış","partiler":[{"miktar":3}]}]') as j;

-- Personel
insert into personel (id, firma_id, ad) values ('f5200000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000000','Ali Usta');
insert into personel_maas (firma_id, personel_id, tutar, gecerli) values ('f5000000-0000-0000-0000-000000000000','f5200000-0000-0000-0000-000000000001',30000,'2026-01-01');
select pg_temp.red('Eksi maaş', $$insert into personel_maas (firma_id, personel_id, tutar, gecerli) values ('f5000000-0000-0000-0000-000000000000','f5200000-0000-0000-0000-000000000001',-1,'2026-02-01')$$);
select pg_temp.red('Ay ortasından maaş', $$insert into personel_maas (firma_id, personel_id, tutar, gecerli) values ('f5000000-0000-0000-0000-000000000000','f5200000-0000-0000-0000-000000000001',1,'2026-02-15')$$);
insert into kasa_hareket (id, firma_id, tur, tutar, personel_id, personel_tur, personel_donem) values ('f5300000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000000','gider',5000,'f5200000-0000-0000-0000-000000000001','avans','2026-11-01');
select pg_temp.esit('Avans Personel giderine yazıldı', (select count(*) from kasa_hareket k join gider_kategori g on g.id = k.gider_kategori_id where g.ad = 'Personel'), 1);
select pg_temp.esit('Avans kasadan çıktı', pg_temp.kasa(), -5000);
select pg_temp.red('Türsüz personel ödemesi', $$insert into kasa_hareket (firma_id, tur, tutar, personel_id) values ('f5000000-0000-0000-0000-000000000000','gider',1,'f5200000-0000-0000-0000-000000000001')$$);
select pg_temp.red('Ödemesi olan personeli sil', $$delete from personel where ad = 'Ali Usta'$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f502';
select pg_temp.esit('Satışçı maaş ödemesini göremez', (select count(*) from kasa_hareket), 0);
select pg_temp.esit('Satışçı personeli göremez', (select count(*) from personel), 0);
select pg_temp.esit('Satışçı maaşı göremez', (select count(*) from personel_maas), 0);
select pg_temp.red('Satışçı maaş öder', $$insert into kasa_hareket (firma_id, tur, tutar, personel_id, personel_tur, personel_donem) values ('f5000000-0000-0000-0000-000000000000','gider',1,'f5200000-0000-0000-0000-000000000001','maas','2026-11-01')$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f504';
select pg_temp.esit('İK maaşı görür', (select count(*) from personel_maas), 1);
insert into kasa_hareket (firma_id, tur, tutar, personel_id, personel_tur, personel_donem) values ('f5000000-0000-0000-0000-000000000000','gider',100,'f5200000-0000-0000-0000-000000000001','prim','2026-11-01');
select pg_temp.red('İK gider yazar', $$insert into kasa_hareket (firma_id, tur, tutar) values ('f5000000-0000-0000-0000-000000000000','gider',1)$$);
select pg_temp.red('İK maaş ödemesini iptal eder', $$select kasa_iptal('f5300000-0000-0000-0000-000000000001', 'x')$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f505';
select pg_temp.red('Başka firma personele öder', $$insert into kasa_hareket (firma_id, tur, tutar, personel_id, personel_tur, personel_donem) values ('f5900000-0000-0000-0000-000000000000','gider',1,'f5200000-0000-0000-0000-000000000001','maas','2026-11-01')$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f501';
select 'i', kasa_iptal('f5300000-0000-0000-0000-000000000001', 'yanlış') is null;
select pg_temp.esit('Avans iptali kasaya döndü', pg_temp.kasa(), -100);
select 'g', kasa_iptal_geri_al('f5300000-0000-0000-0000-000000000001') is null;
select pg_temp.esit('Kasa iptali geri alındı', pg_temp.kasa(), -5100);
select pg_temp.red('Aktif kaydın iptalini geri al', $$select kasa_iptal_geri_al('f5300000-0000-0000-0000-000000000001')$$);

-- Raporlar
create temp table s as select islem_kaydet(jsonb_build_object('tip','satis','odenen_tutar',220,'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Süt'),'miktar',2)))) as id;
select pg_temp.esit('KDV: satış matrahı', (kdv_ozet(current_date, current_date)->'satirlar'->0->>'satis_matrah')::numeric, 200);
select pg_temp.esit('KDV: satış KDV', (kdv_ozet(current_date, current_date)->'satirlar'->0->>'satis_kdv')::numeric, 20);
select pg_temp.esit('Nakit akışı günü', (nakit_akisi(current_date, current_date)->'gunler'->0->>'giris')::numeric, 220);
select pg_temp.esit('Stok değeri (8x55 + 50x20)', (select sum((x->>'deger')::numeric) from jsonb_array_elements(stok_degeri()) x), 1440);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f502';
select pg_temp.red('Satışçı KDV özeti', $$select kdv_ozet(current_date, current_date)$$);
select pg_temp.red('Satışçı nakit akışı', $$select nakit_akisi(current_date, current_date)$$);
select pg_temp.red('Satışçı stok değeri', $$select stok_degeri()$$);

-- İşlem iptalini geri alma
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f501';
select 'i', islem_iptal((select id from s), 'yanlış') is null;
select pg_temp.esit('İptal stoğu geri koydu', pg_temp.stok('Süt'), 10);
select 'g', islem_iptal_geri_al((select id from s)) is null;
select pg_temp.esit('İptali geri alınan satış stoğu yeniden düştü', pg_temp.stok('Süt'), 8);
select pg_temp.esit('Kasa tahsilatı geri geldi', pg_temp.kasa(), -4880);
select 'i', islem_iptal((select id from s), 'yanlış') is null;
create temp table s2 as select islem_kaydet(jsonb_build_object('tip','satis','odenen_tutar',990,'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Süt'),'miktar',9)))) as id;
select pg_temp.red('Stok yetmiyorsa iptal geri alınamaz', $$select islem_iptal_geri_al((select id from s))$$);
select pg_temp.esit('Reddedilen geri alma iz bırakmadı', (select count(*) from islem where id = (select id from s) and durum = 'iptal'), 1);
select pg_temp.esit('Reddedilen geri alma stoğu bozmadı', pg_temp.stok('Süt'), 1);
select 'i', islem_iptal((select id from s2), 'x') is null;
select 'g', islem_iptal_geri_al((select id from s)) is null;
create temp table ia as select iade_kaydet((select id from s), jsonb_build_array(jsonb_build_object('kalem_id',(select id from islem_kalemi where islem_id=(select id from s)),'miktar',1)), true) as id;
select 'i', islem_iptal((select id from ia), 'x') is null;
select pg_temp.red('İade iptali geri alınamaz', $$select islem_iptal_geri_al((select id from ia))$$);

-- Fire
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f503';
select 'f', fire_kaydet(pg_temp.u('Süt'), 3, 'bozuldu') is null;
select pg_temp.red('Depocu fireyi geri alır', $$select fire_geri_al((select id from stok_hareket where tur = 'fire' limit 1))$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f501';
select pg_temp.esit('Fire raporda', (rapor_ozet(current_date, current_date)->>'fire_miktar')::numeric, 3);
select 'g', fire_geri_al((select id from stok_hareket where tur = 'fire' limit 1)) is null;
select pg_temp.esit('Fire geri alındı', pg_temp.stok('Süt'), 8);
select pg_temp.esit('Geri alınan fire raporda yok', (rapor_ozet(current_date, current_date)->>'fire_miktar')::numeric, 0);
select pg_temp.red('Fire ikinci kez geri alınır', $$select fire_geri_al((select id from stok_hareket where tur = 'fire' limit 1))$$);

-- Sayım
insert into sayim (id, firma_id) values ('f5400000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000000');
insert into sayim_kalemi (firma_id, sayim_id, urun_id, sayilan_miktar) select 'f5000000-0000-0000-0000-000000000000','f5400000-0000-0000-0000-000000000001', pg_temp.u(a), m from (values ('Süt',12),('Un',40)) v(a,m);
select 't', sayim_tamamla('f5400000-0000-0000-0000-000000000001') is null;
select pg_temp.esit('Sayım kullanımı (10x20)', (rapor_ozet(current_date, current_date)->>'kullanim')::numeric, 200);
select 'g', sayim_geri_al('f5400000-0000-0000-0000-000000000001') is null;
select pg_temp.esit('Sayım geri alındı: Süt', pg_temp.stok('Süt'), 8);
select pg_temp.esit('Sayım geri alındı: Un', pg_temp.stok('Un'), 50);
select pg_temp.esit('Geri alınan sayım kullanımı raporda yok', (rapor_ozet(current_date, current_date)->>'kullanim')::numeric, 0);
select pg_temp.red('Sayım ikinci kez geri alınır', $$select sayim_geri_al('f5400000-0000-0000-0000-000000000001')$$);

-- Malzeme çıkışı
select 'c', malzeme_cikis_kaydet('f5500000-0000-0000-0000-000000000001', jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Un'),'miktar',30))) is null;
select 'i', malzeme_cikis_iptal('f5500000-0000-0000-0000-000000000001', 'x') is null;
select 'g', malzeme_iptal_geri_al('f5500000-0000-0000-0000-000000000001') is null;
select pg_temp.esit('Çıkış iptali geri alındı', pg_temp.stok('Un'), 20);

-- Aktarım
select pg_temp.esit('Aktarım geri alma yalnızca hareketsizi sildi', (aktarim_geri_al(array(select jsonb_array_elements_text(j->'idler')::uuid from ak), '{}')->>'silinen')::numeric, 1);
select pg_temp.esit('Yanlış ürün silindi', (select count(*) from urun where ad = 'Yanlış'), 0);
select pg_temp.esit('Satılan ürün duruyor', (select count(*) from urun where ad = 'Süt'), 1);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000f503';
select pg_temp.red('Depocu aktarımı geri alır', $$select aktarim_geri_al('{}', '{}')$$);
select pg_temp.red('İç fonksiyon çağrılamaz', $$select _eksi_kontrol(aktif_firma_id(), '{}')$$);
