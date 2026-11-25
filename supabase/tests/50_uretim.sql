-- Üretim: ürün türleri, malzeme çıkışı, sayımla kullanım, kâr hesabı ve yetkiler
\pset format unaligned
\pset tuples_only on
\set QUIET on
insert into auth.users values ('00000000-0000-0000-0000-0000000000a1'),('00000000-0000-0000-0000-0000000000a2'),('00000000-0000-0000-0000-0000000000a3'),('00000000-0000-0000-0000-0000000000a4') on conflict do nothing;
insert into firma (id, ad, uretim_yapar) values ('a5000000-0000-0000-0000-000000000000','Pastane',true),('a6000000-0000-0000-0000-000000000000','Başka',false);
insert into auth.users values ('00000000-0000-0000-0000-00000000a501'),('00000000-0000-0000-0000-00000000a502'),('00000000-0000-0000-0000-00000000a503'),('00000000-0000-0000-0000-00000000a601');
insert into kullanici values
 ('00000000-0000-0000-0000-00000000a501','a5000000-0000-0000-0000-000000000000','Patron','patron'),
 ('00000000-0000-0000-0000-00000000a502','a5000000-0000-0000-0000-000000000000','Satış','satis'),
 ('00000000-0000-0000-0000-00000000a503','a5000000-0000-0000-0000-000000000000','Usta','depo'),
 ('00000000-0000-0000-0000-00000000a601','a6000000-0000-0000-0000-000000000000','Başka','patron');
create function pg_temp.esit(ad text, gercek numeric, beklenen numeric) returns text language sql as $$
  select case when gercek = beklenen then 'TAMAM       ' else 'ACIK        ' end || ad || ' (' || coalesce(gercek::text,'yok') || ', beklenen ' || beklenen || ')' $$;
create function pg_temp.red(ad text, komut text) returns text language plpgsql as $$
begin execute komut; return 'ACIK        ' || ad;
exception when others then return 'ENGELLENDI  ' || ad || ': ' || sqlerrm; end $$;
create function pg_temp.u(a text) returns uuid language sql as $$ select id from urun where ad = a and firma_id = aktif_firma_id() $$;
create function pg_temp.c(a text) returns uuid language sql as $$ select id from cari where ad = a and firma_id = aktif_firma_id() $$;
create function pg_temp.stok(a text) returns numeric language sql as $$ select coalesce(sum(miktar),0) from stok_hareket where urun_id = pg_temp.u(a) $$;
create function pg_temp.bak(a text) returns numeric language sql as $$ select bakiye from cari_bakiye where cari_id = pg_temp.c(a) $$;
create function pg_temp.kar(alan text) returns numeric language sql as $$ select (rapor_ozet(current_date, current_date)->>alan)::numeric $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000a501';
set role authenticated;
select 'aktar', urun_aktar('[
 {"ad":"Un","birim":"kg","kdv_orani":0,"tur":"malzeme","alis_fiyati":20,"partiler":[{"miktar":30,"skt":"2030-01-01"},{"miktar":20,"skt":"2031-01-01"}]},
 {"ad":"Krema","birim":"lt","kdv_orani":0,"tur":"malzeme","alis_fiyati":100,"skt_takibi":false,"partiler":[{"miktar":10}]},
 {"ad":"Pasta","kdv_orani":0,"tur":"uretim","satis_fiyati":500},
 {"ad":"Kola","kdv_orani":0,"alis_fiyati":20,"satis_fiyati":40,"skt_takibi":false,"partiler":[{"miktar":10}]}]') is not null;
create function pg_temp.sat(a text, m numeric, t numeric) returns uuid language sql as $$
  select islem_kaydet(jsonb_build_object('tip','satis','odenen_tutar',t,'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u(a),'miktar',m)))) $$;
create temp table s (id uuid);
insert into s select pg_temp.sat('Pasta', 2, 1000);
select pg_temp.esit('Üretilen ürün stoksuz satıldı', (select count(*) from s), 1);
select pg_temp.esit('Üretilen ürün stok hareketi yazmadı', (select count(*) from stok_hareket where urun_id = pg_temp.u('Pasta')), 0);
select 'sat', pg_temp.sat('Kola', 1, 40) is not null;
select pg_temp.esit('Al-sat ürünün stoğu düştü', pg_temp.stok('Kola'), 9);
select pg_temp.red('Al-sat ürün stoksuz satılamaz', $$select pg_temp.sat('Kola', 50, 2000)$$);
select pg_temp.red('Malzeme satılamaz', $$select pg_temp.sat('Un', 1, 20)$$);
select pg_temp.red('Üretilen ürün alınamaz', $$select islem_kaydet(jsonb_build_object('tip','alis','odenen_tutar',5,'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Pasta'),'miktar',1,'birim_fiyat',5))))$$);
select pg_temp.red('Üretilen ürüne fire', $$select fire_kaydet(pg_temp.u('Pasta'), 1, 'bozuldu')$$);
select pg_temp.red('Üretilen ürüne açılış stoku', $$select acilis_stok(pg_temp.u('Pasta'), '[{"miktar":1}]')$$);
select pg_temp.esit('Kâr: malzeme girilmeden', pg_temp.kar('tahmini_kar'), 1020);

select pg_temp.esit('Rapor ilk kayıt tarihini verir', ((rapor_ozet(current_date - 60, current_date - 30)->>'ilk_tarih')::date = current_date)::int, 1);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000a503';
select 'cikis', malzeme_cikis_kaydet('a5900000-0000-0000-0000-000000000001', jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Un'),'miktar',35),jsonb_build_object('urun_id',pg_temp.u('Krema'),'miktar',2)), 'sabah') is null;
select 'cikis', malzeme_cikis_kaydet('a5900000-0000-0000-0000-000000000001', jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Un'),'miktar',35)), 'sabah') is null;
select pg_temp.esit('Usta çıkışı yazdı, yinelenen istek çoğalmadı', pg_temp.stok('Un'), 15);
select pg_temp.esit('Malzeme SKT sırasıyla düştü', (select kalan from lot_stok where urun_id = pg_temp.u('Un') and skt = '2031-01-01'), 15);
select pg_temp.esit('Çıkış satırları çıkışa bağlandı', (select count(*) from stok_hareket where cikis_id = 'a5900000-0000-0000-0000-000000000001'), 3);
select pg_temp.red('Stoktan fazla malzeme çıkışı', $$select malzeme_cikis_kaydet(gen_random_uuid(), jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Un'),'miktar',99)))$$);
select pg_temp.red('Eksi malzeme çıkışı', $$select malzeme_cikis_kaydet(gen_random_uuid(), jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Un'),'miktar',-5)))$$);
select pg_temp.red('Boş malzeme çıkışı', $$select malzeme_cikis_kaydet(gen_random_uuid(), '[]')$$);
select pg_temp.red('Usta çıkışı iptal eder', $$select malzeme_cikis_iptal('a5900000-0000-0000-0000-000000000001', 'x')$$);

set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000a501';
select pg_temp.esit('Kullanılan malzeme tutarı (35x20 + 2x100)', pg_temp.kar('kullanim'), 900);
select pg_temp.esit('Kâr malzeme düşülmüş', pg_temp.kar('tahmini_kar'), 120);
insert into sayim (id, firma_id) values ('a5800000-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000000');
insert into sayim_kalemi (firma_id, sayim_id, urun_id, sayilan_miktar) select 'a5000000-0000-0000-0000-000000000000','a5800000-0000-0000-0000-000000000001', pg_temp.u(a), m from (values ('Un',10),('Krema',9),('Kola',8)) v(a,m);
select 'sayim', sayim_tamamla('a5800000-0000-0000-0000-000000000001') is null;
select pg_temp.esit('Sayımda eksilen malzeme kullanıldı sayıldı', pg_temp.kar('kullanim'), 1000);
select pg_temp.esit('Sayımda fazla çıkan malzeme kullanımı düşürmedi', (select count(*) from stok_hareket where urun_id = pg_temp.u('Krema') and tur = 'sayim'), 1);
select pg_temp.esit('Al-sat sayım farkı kullanım sayılmadı', (select count(*) from stok_hareket where urun_id = pg_temp.u('Kola') and tur = 'kullanim'), 0);
select 'iptal', malzeme_cikis_iptal('a5900000-0000-0000-0000-000000000001', 'yanlış') is null;
select pg_temp.esit('İptal malzemeyi geri koydu', pg_temp.stok('Un'), 45);
select pg_temp.esit('İptal edilen çıkış kâra girmez', pg_temp.kar('kullanim'), 100);
select pg_temp.red('Çıkış ikinci kez iptal', $$select malzeme_cikis_iptal('a5900000-0000-0000-0000-000000000001', 'x')$$);
select 'iptal', islem_iptal((select id from s), 'x') is null;
select pg_temp.esit('Üretilen ürün satış iptali stok yazmadı', pg_temp.stok('Pasta'), 0);
select pg_temp.red('Stoklu ürünü üretim türüne çevir', $$update urun set tur = 'uretim' where id = pg_temp.u('Kola')$$);
select pg_temp.esit('Sipariş önerisinde üretilen ürün yok', (select count(*) from siparis_onerisi where urun_id = pg_temp.u('Pasta')), 0);

set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000a502';
select pg_temp.red('Satışçı malzeme çıkışı yapar', $$select malzeme_cikis_kaydet(gen_random_uuid(), jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Un'),'miktar',1)))$$);
select pg_temp.esit('Satışçı çıkışları göremez', (select count(*) from malzeme_cikis), 0);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000a601';
select pg_temp.esit('Başka firma çıkışları göremez', (select count(*) from malzeme_cikis), 0);
select pg_temp.red('Başka firmanın çıkış kimliğiyle kayıt', $$select malzeme_cikis_kaydet('a5900000-0000-0000-0000-000000000001', '[{"urun_id":"a5900000-0000-0000-0000-000000000001","miktar":1}]')$$);
select pg_temp.red('Başka firmanın çıkışını iptal', $$select malzeme_cikis_iptal('a5900000-0000-0000-0000-000000000001', 'x')$$);
select pg_temp.red('Doğrudan çıkış ekle', $$insert into malzeme_cikis (firma_id) values (aktif_firma_id())$$);
