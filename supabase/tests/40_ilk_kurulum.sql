-- İlk kurulum: aktarım, açılış stoku / bakiyesi / kasası, yetki ve çoğalma kontrolleri
\pset format unaligned
\pset tuples_only on
\set QUIET on
insert into auth.users values ('00000000-0000-0000-0000-0000000000f1'),('00000000-0000-0000-0000-0000000000f2'),('00000000-0000-0000-0000-0000000000f3'),('00000000-0000-0000-0000-0000000000f4');
insert into firma (id, ad) values ('f0000000-0000-0000-0000-000000000000','F'),('f9000000-0000-0000-0000-000000000000','G');
insert into kullanici values
 ('00000000-0000-0000-0000-0000000000f1','f0000000-0000-0000-0000-000000000000','Patron','patron'),
 ('00000000-0000-0000-0000-0000000000f2','f0000000-0000-0000-0000-000000000000','Satış','satis'),
 ('00000000-0000-0000-0000-0000000000f3','f0000000-0000-0000-0000-000000000000','Depo','depo'),
 ('00000000-0000-0000-0000-0000000000f4','f9000000-0000-0000-0000-000000000000','G Patron','patron');
create function pg_temp.esit(ad text, gercek numeric, beklenen numeric) returns text language sql as $$
  select case when gercek = beklenen then 'TAMAM       ' else 'ACIK        ' end || ad || ' (' || coalesce(gercek::text,'yok') || ', beklenen ' || beklenen || ')' $$;
create function pg_temp.red(ad text, komut text) returns text language plpgsql as $$
begin execute komut; return 'ACIK        ' || ad;
exception when others then return 'ENGELLENDI  ' || ad || ': ' || sqlerrm; end $$;
create function pg_temp.u(a text) returns uuid language sql as $$ select id from urun where ad = a and firma_id = aktif_firma_id() $$;
create function pg_temp.c(a text) returns uuid language sql as $$ select id from cari where ad = a and firma_id = aktif_firma_id() $$;
create function pg_temp.stok(a text) returns numeric language sql as $$ select coalesce(sum(miktar),0) from stok_hareket where urun_id = pg_temp.u(a) $$;
create function pg_temp.bak(a text) returns numeric language sql as $$ select bakiye from cari_bakiye where cari_id = pg_temp.c(a) $$;
create function pg_temp.dosya() returns jsonb language sql as $$ select '[
 {"ad":"Süt","barkod":"869001","kategori":"Süt Ürünleri","alis_fiyati":30,"satis_fiyati":40,"partiler":[{"miktar":10,"skt":"2030-01-01"},{"miktar":5,"skt":"2031-01-01","lot_no":"B"}]},
 {"ad":"Peynir","kategori":"süt ürünleri","birim":"kg","satis_fiyati":260,"partiler":[{"miktar":2.5}]},
 {"ad":"Deterjan","skt_takibi":false,"satis_fiyati":110}]'::jsonb $$;
create function pg_temp.cariler() returns jsonb language sql as $$ select '[
 {"tip":"musteri","ad":"Ahmet","telefon":"0555 111 22 33","vade_gun":15,"bakiye":500},
 {"tip":"musteri","ad":"Ahmet","telefon":"0555 999 99 99","bakiye":80},
 {"tip":"tedarikci","ad":"Toptancı","bakiye":-1200}]'::jsonb $$;

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f1';
set role authenticated;
select pg_temp.esit('Yeni firmada kurulum açık', ((kurulum_durumu()->>'tamam')::boolean)::int, 0);
select pg_temp.esit('3 ürün eklendi', (urun_aktar(pg_temp.dosya())->>'yeni')::numeric, 3);
select pg_temp.esit('Aynı dosya ikinci kez: yeni ürün yok', (urun_aktar(pg_temp.dosya())->>'yeni')::numeric, 0);
select pg_temp.esit('İkinci yükleme stoku çoğaltmadı', pg_temp.stok('Süt'), 15);
select pg_temp.esit('SKT ile iki parti', (select count(*) from lot_stok where urun_id = pg_temp.u('Süt') and kalan > 0), 2);
select pg_temp.esit('Kategori bir kez açıldı', (select count(*) from kategori), 1);
select pg_temp.esit('Aynı ad, farklı barkod ayrı üründür', (urun_aktar('[{"ad":"Süt","barkod":"869002"}]')->>'yeni')::numeric, 1);
reset role; delete from urun_barkod where barkod = '869002'; delete from urun where firma_id = 'f0000000-0000-0000-0000-000000000000' and ad = 'Süt' and not exists (select 1 from urun_barkod b where b.urun_id = urun.id); set role authenticated;
select 'acilis', acilis_stok(pg_temp.u('Deterjan'), '[{"miktar":4}]') is null;
select 'acilis', acilis_stok(pg_temp.u('Deterjan'), '[{"miktar":6}]') is null;
select pg_temp.esit('Açılış stoku düzeltildi (eklenmedi)', pg_temp.stok('Deterjan'), 6);
select pg_temp.red('Eksi açılış stoku', $$select acilis_stok(pg_temp.u('Deterjan'), '[{"miktar":-1}]')$$);
select pg_temp.esit('3 cari eklendi (aynı ad, farklı telefon)', (cari_aktar(pg_temp.cariler())->>'yeni')::numeric, 3);
select pg_temp.esit('Cariler ikinci kez çoğalmadı', (cari_aktar(pg_temp.cariler())->>'yeni')::numeric, 0);
select pg_temp.esit('Müşteriden açılış alacağı', (select sum(bakiye) from cari_bakiye where bakiye > 0), 580);
select pg_temp.esit('Tedarikçiye açılış borcu', pg_temp.bak('Toptancı'), -1200);
select 'kasa', acilis_kasa(1000, 250) is null;
select 'kasa', acilis_kasa(900, 250) is null;
select pg_temp.esit('Kasa açılışı', (select sum(bakiye) from kasa_durum), 1150);
select pg_temp.red('Eksi kasa açılışı', $$select acilis_kasa(-1, 0)$$);
select pg_temp.esit('Açılış satış sayılmaz', (rapor_ozet(current_date, current_date)->>'satis_toplam')::numeric, 0);
select pg_temp.esit('Açılış alış sayılmaz', (rapor_ozet(current_date, current_date)->>'alis_toplam')::numeric, 0);
select pg_temp.esit('Açılış nakit girişi sayılmaz', (rapor_ozet(current_date, current_date)->>'nakit_giris')::numeric, 0);
select pg_temp.esit('Stok değeri açılışı içerir', (rapor_ozet(current_date, current_date)->>'stok_degeri')::numeric, 450);

-- İlk satıştan sonra
select 'satis', islem_kaydet(jsonb_build_object('tip','satis','cari_id',(select id from cari where telefon = '0555 111 22 33'),'kalemler',jsonb_build_array(jsonb_build_object('urun_id',pg_temp.u('Süt'),'miktar',3)))) is not null;
select pg_temp.esit('Satış yakın tarihli açılış partisinden düştü', (select kalan from lot_stok where urun_id = pg_temp.u('Süt') and skt = '2030-01-01'), 7);
select pg_temp.esit('Bakiye = açılış + satış', (select bakiye from cari_bakiye where telefon = '0555 111 22 33'), 620);
insert into kasa_hareket (firma_id, tur, tutar, cari_id) select firma_id, 'tahsilat', 450, id from cari where telefon = '0555 111 22 33';
select pg_temp.esit('Ödeme önce açılış borcundan düşer', (select acik_tutar from cari_fatura_durumu where cari_id = (select id from cari where telefon = '0555 111 22 33')), 120);
select pg_temp.esit('Son işlem zamanı dolu', (select count(*) from cari_bakiye where telefon = '0555 111 22 33' and son_islem is not null), 1);
select pg_temp.esit('Açılış, son işlem sayılmaz', (select count(*) from cari_bakiye where son_islem is null), 2);
select pg_temp.red('Satılmış ürünün açılış stokunu değiştir', $$select acilis_stok(pg_temp.u('Süt'), '[{"miktar":99}]')$$);
select pg_temp.esit('Dosya yeniden yüklenince satılmış ürün atlanır', jsonb_array_length(urun_aktar(pg_temp.dosya())->'atlanan'), 1);
select pg_temp.esit('Atlanan ürünün stoku değişmedi', pg_temp.stok('Süt'), 12);
select pg_temp.esit('İşlem görmüş carinin açılışı atlanır', jsonb_array_length(cari_aktar(pg_temp.cariler())->'atlanan'), 1);
select pg_temp.red('Açılış bakiyesi olan cariyi sil', $$delete from cari where ad = 'Toptancı'$$);
select pg_temp.red('Açılış tablosuna doğrudan yaz', $$insert into cari_acilis (firma_id, cari_id, tutar) values (aktif_firma_id(), pg_temp.c('Toptancı'), 1)$$);
select pg_temp.red('Kurulum bayrağını doğrudan değiştir', $$update firma set kurulum_tamam = true$$);
select 'bitir', kurulum_bitir(true) is null;
select pg_temp.esit('Kurulum tamamlandı', ((kurulum_durumu()->>'tamam')::boolean)::int, 1);

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f2';
select pg_temp.red('Satışçı ürün aktarır', $$select urun_aktar('[{"ad":"X"}]')$$);
select pg_temp.red('Satışçı açılış bakiyesi yazar', $$select acilis_bakiye((select id from cari limit 1), 5)$$);
select pg_temp.red('Satışçı kasa açılışı yazar', $$select acilis_kasa(5, 5)$$);
select pg_temp.red('Satışçı iç fonksiyonu çağırır', $$select _acilis_stok(aktif_firma_id(), (select id from urun limit 1), '[]')$$);
select pg_temp.esit('Satışçı tedarikçi açılışını göremez', (select count(*) from cari_acilis where tutar < 0), 0);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f3';
select pg_temp.red('Depocu açılış stoku yazar', $$select acilis_stok((select id from urun limit 1), '[{"miktar":1}]')$$);
select pg_temp.esit('Depocu açılış bakiyelerini göremez', (select count(*) from cari_acilis), 0);
select pg_temp.esit('Depocu açılış kasasını göremez', (select count(*) from kasa_acilis), 0);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f4';
select pg_temp.esit('Başka firma açılış bakiyelerini göremez', (select count(*) from cari_acilis), 0);
reset role;
create temp table hedef as select (select id from urun where ad = 'Deterjan' and firma_id = 'f0000000-0000-0000-0000-000000000000') as urun, (select id from cari where ad = 'Toptancı' and firma_id = 'f0000000-0000-0000-0000-000000000000') as cari;
grant select on hedef to authenticated;
set role authenticated;
select pg_temp.red('Başka firmanın ürününe açılış stoku', $$select acilis_stok((select urun from hedef), '[{"miktar":1}]')$$);
select pg_temp.red('Başka firmanın carisine açılış bakiyesi', $$select acilis_bakiye((select cari from hedef), 5)$$);
