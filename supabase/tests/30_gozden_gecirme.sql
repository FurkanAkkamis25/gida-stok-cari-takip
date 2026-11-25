-- Gözden geçirme göçü: yinelenen istek, eksi tutarlar, alış iptali, kasa iptali, fire yetkisi, sayım
\pset format unaligned
\pset tuples_only on
\set QUIET on
insert into auth.users values ('00000000-0000-0000-0000-0000000000e1'),('00000000-0000-0000-0000-0000000000e2'),('00000000-0000-0000-0000-0000000000e3');
insert into firma (id, ad) values ('e0000000-0000-0000-0000-000000000000','E');
insert into kullanici values
 ('00000000-0000-0000-0000-0000000000e1','e0000000-0000-0000-0000-000000000000','Patron','patron'),
 ('00000000-0000-0000-0000-0000000000e2','e0000000-0000-0000-0000-000000000000','Satış','satis'),
 ('00000000-0000-0000-0000-0000000000e3','e0000000-0000-0000-0000-000000000000','Depo','depo');
insert into urun (id, firma_id, ad, alis_fiyati, satis_fiyati, skt_takibi) values
 ('e1000000-0000-0000-0000-000000000000','e0000000-0000-0000-0000-000000000000','Süt',3,10,false),
 ('e1100000-0000-0000-0000-000000000000','e0000000-0000-0000-0000-000000000000','Peynir',50,80,true);
insert into cari (id, firma_id, tip, ad) values ('e2000000-0000-0000-0000-000000000000','e0000000-0000-0000-0000-000000000000','musteri','Ahmet');
create function pg_temp.esit(ad text, gercek numeric, beklenen numeric) returns text language sql as $$
  select case when gercek = beklenen then 'TAMAM       ' else 'ACIK        ' end || ad || ' (' || coalesce(gercek::text,'yok') || ', beklenen ' || beklenen || ')' $$;
create function pg_temp.red(ad text, komut text) returns text language plpgsql as $$
begin execute komut; return 'ACIK        ' || ad;
exception when others then return 'ENGELLENDI  ' || ad || ': ' || sqlerrm; end $$;
create function pg_temp.stok(u text) returns numeric language sql as $$
  select coalesce(sum(miktar), 0) from stok_hareket where urun_id = (rpad(u, 8, '0') || '-0000-0000-0000-000000000000')::uuid $$;

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
set role authenticated;

-- Yinelenen istek
create temp table a (id uuid);
insert into a select islem_kaydet('{"tip":"alis","istek_id":"e9000000-0000-0000-0000-000000000001","odenen_tutar":50,"kalemler":[{"urun_id":"e1000000-0000-0000-0000-000000000000","miktar":10,"birim_fiyat":5}]}');
insert into a select islem_kaydet('{"tip":"alis","istek_id":"e9000000-0000-0000-0000-000000000001","odenen_tutar":50,"kalemler":[{"urun_id":"e1000000-0000-0000-0000-000000000000","miktar":10,"birim_fiyat":5}]}');
select pg_temp.esit('Aynı istek iki kez gelince tek kayıt', (select count(distinct id) from a), 1);
select pg_temp.esit('Yinelenen istek stoku ikilemedi', pg_temp.stok('e1'), 10);
reset role;
select pg_temp.esit('Alış, ürünün alış fiyatını güncelledi', (select alis_fiyati from urun where id = 'e1000000-0000-0000-0000-000000000000'), 5);
set role authenticated;

-- Geçersiz tutar ve miktarlar
select pg_temp.red('Eksi iskonto', $$select islem_kaydet('{"tip":"satis","iskonto_tutar":-50,"odenen_tutar":60,"kalemler":[{"urun_id":"e1000000-0000-0000-0000-000000000000","miktar":1}]}')$$);
select pg_temp.red('Eksi ödenen tutar', $$select islem_kaydet('{"tip":"satis","cari_id":"e2000000-0000-0000-0000-000000000000","odenen_tutar":-5,"kalemler":[{"urun_id":"e1000000-0000-0000-0000-000000000000","miktar":1}]}')$$);
select pg_temp.red('Sıfır miktarlı kalem', $$select islem_kaydet('{"tip":"satis","odenen_tutar":0,"kalemler":[{"urun_id":"e1000000-0000-0000-0000-000000000000","miktar":0}]}')$$);
select pg_temp.red('Eksi fiyatlı kalem', $$select islem_kaydet('{"tip":"satis","odenen_tutar":0,"kalemler":[{"urun_id":"e1000000-0000-0000-0000-000000000000","miktar":1,"birim_fiyat":-10}]}')$$);
select pg_temp.esit('Reddedilen işlemler stoka dokunmadı', pg_temp.stok('e1'), 10);

-- Malı satılmış alışın iptali
create temp table s (id uuid);
insert into s select islem_kaydet('{"tip":"satis","odenen_tutar":70,"kalemler":[{"urun_id":"e1000000-0000-0000-0000-000000000000","miktar":7}]}');
select pg_temp.red('Malı satılmış alışı iptal', $$select islem_iptal((select id from a limit 1), 'x')$$);
select pg_temp.esit('Reddedilen iptal alışı aktif bıraktı', (select count(*) from islem where id = (select id from a limit 1) and durum = 'aktif'), 1);
select pg_temp.esit('Reddedilen iptal stoku bozmadı', pg_temp.stok('e1'), 3);
select 'iptal', islem_iptal((select id from s), 'yanlış') is null;
select 'iptal', islem_iptal((select id from a limit 1), 'yanlış') is null;
select pg_temp.esit('Satış iptalinden sonra alış iptal edilebildi', pg_temp.stok('e1'), 0);

-- Kasa kaydı iptali
insert into kasa_hareket (id, firma_id, tur, tutar, cari_id) values
 ('e3000000-0000-0000-0000-000000000000','e0000000-0000-0000-0000-000000000000','tahsilat',200,'e2000000-0000-0000-0000-000000000000');
select pg_temp.esit('Tahsilat bakiyeyi düşürdü', (select bakiye from cari_bakiye where cari_id = 'e2000000-0000-0000-0000-000000000000'), -200);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e2';
select pg_temp.red('Satışçı kasa kaydı iptal eder', $$select kasa_iptal('e3000000-0000-0000-0000-000000000000', 'x')$$);
select pg_temp.red('Satışçı fire kaydeder', $$select fire_kaydet('e1100000-0000-0000-0000-000000000000', 1, 'bozuldu')$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
select 'kasa iptal', kasa_iptal('e3000000-0000-0000-0000-000000000000', 'yanlış kişi') is null;
select pg_temp.esit('İptal edilen tahsilat bakiyeden çıktı', (select coalesce(sum(bakiye),0) from cari_bakiye where cari_id = 'e2000000-0000-0000-0000-000000000000'), 0);
select pg_temp.esit('İptal nedeni saklandı', (select count(*) from kasa_hareket where id = 'e3000000-0000-0000-0000-000000000000' and durum = 'iptal' and iptal_nedeni = 'yanlış kişi'), 1);
select pg_temp.red('Aynı kasa kaydını ikinci kez iptal', $$select kasa_iptal('e3000000-0000-0000-0000-000000000000', 'x')$$);

-- Sayım: eksik, SKT'si en yakın partiden düşer
select 'alis', islem_kaydet('{"tip":"alis","odenen_tutar":250,"kalemler":[{"urun_id":"e1100000-0000-0000-0000-000000000000","miktar":5,"birim_fiyat":50,"skt":"2031-01-01","lot_no":"UZAK"}]}') is not null;
select 'alis', islem_kaydet('{"tip":"alis","odenen_tutar":250,"kalemler":[{"urun_id":"e1100000-0000-0000-0000-000000000000","miktar":5,"birim_fiyat":50,"skt":"2030-01-01","lot_no":"YAKIN"}]}') is not null;
select pg_temp.red('Satışla birlikte girilen ödemeyi kasadan iptal', $$select kasa_iptal((select id from kasa_hareket where islem_id is not null and durum = 'aktif' limit 1), 'x')$$);
select pg_temp.red('Sıfır miktarla fire', $$select fire_kaydet('e1100000-0000-0000-0000-000000000000', 0, 'bozuldu')$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e3';
insert into sayim (id, firma_id) values ('e4000000-0000-0000-0000-000000000001','e0000000-0000-0000-0000-000000000000');
insert into sayim_kalemi (firma_id, sayim_id, urun_id, sayilan_miktar) values ('e0000000-0000-0000-0000-000000000000','e4000000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000000',7);
select 'sayim', sayim_tamamla('e4000000-0000-0000-0000-000000000001') is null;
select pg_temp.esit('Sayım sonrası ürün stoku', pg_temp.stok('e11'), 7);
select pg_temp.esit('Eksik, yakın tarihli partiden düştü', (select kalan from lot_stok where lot_no = 'YAKIN'), 2);
select pg_temp.esit('Uzak tarihli parti aynı kaldı', (select kalan from lot_stok where lot_no = 'UZAK'), 5);
select pg_temp.red('Tamamlanmış sayımdan vazgeç', $$select sayim_vazgec('e4000000-0000-0000-0000-000000000001')$$);

-- Sayımdan vazgeçme
insert into sayim (id, firma_id) values ('e4000000-0000-0000-0000-000000000002','e0000000-0000-0000-0000-000000000000');
insert into sayim_kalemi (firma_id, sayim_id, urun_id, sayilan_miktar) values ('e0000000-0000-0000-0000-000000000000','e4000000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000000',1);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e2';
select pg_temp.red('Satışçı sayımdan vazgeçer', $$select sayim_vazgec('e4000000-0000-0000-0000-000000000002')$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e3';
select 'vazgec', sayim_vazgec('e4000000-0000-0000-0000-000000000002') is null;
select pg_temp.esit('Vazgeçilen sayım silindi', (select count(*) from sayim where id = 'e4000000-0000-0000-0000-000000000002'), 0);
select pg_temp.esit('Vazgeçilen sayım stoka dokunmadı', pg_temp.stok('e11'), 7);
select pg_temp.red('Olmayan sayımdan vazgeç', $$select sayim_vazgec('e4000000-0000-0000-0000-000000000002')$$);
