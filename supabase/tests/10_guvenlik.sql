-- Güvenlik denetimi. Her satır "ENGELLENDI" olmalı; "ACIK" bir güvenlik açığıdır.
\set QUIET on
\pset format unaligned
\pset tuples_only on
insert into auth.users select ('00000000-0000-0000-0000-0000000000'||x)::uuid from unnest(array['a1','a2','a3','b1']) x;
insert into firma (id, ad, kullanici_limiti) values ('a0000000-0000-0000-0000-000000000000','A',3),('b0000000-0000-0000-0000-000000000000','B',5);
insert into kullanici values
 ('00000000-0000-0000-0000-0000000000a1','a0000000-0000-0000-0000-000000000000','A Patron','patron'),
 ('00000000-0000-0000-0000-0000000000a2','a0000000-0000-0000-0000-000000000000','A Satış','satis'),
 ('00000000-0000-0000-0000-0000000000a3','a0000000-0000-0000-0000-000000000000','A Depo','depo'),
 ('00000000-0000-0000-0000-0000000000b1','b0000000-0000-0000-0000-000000000000','B Patron','patron');
insert into urun (id, firma_id, ad, alis_fiyati, satis_fiyati) values
 ('a1000000-0000-0000-0000-000000000000','a0000000-0000-0000-0000-000000000000','A Ürün',30,40),
 ('b1000000-0000-0000-0000-000000000000','b0000000-0000-0000-0000-000000000000','B Ürün',30,40);
insert into cari (id, firma_id, tip, ad) values
 ('a2000000-0000-0000-0000-000000000000','a0000000-0000-0000-0000-000000000000','musteri','A Müşteri'),
 ('b2000000-0000-0000-0000-000000000000','b0000000-0000-0000-0000-000000000000','musteri','B Müşteri');
insert into kategori (id, firma_id, ad) values ('a3000000-0000-0000-0000-000000000000','a0000000-0000-0000-0000-000000000000','A Kategori');
insert into gider_kategori (id, firma_id, ad) values ('a4000000-0000-0000-0000-000000000000','a0000000-0000-0000-0000-000000000000','A Gider');
insert into lot (id, firma_id, urun_id, lot_no) values ('a5000000-0000-0000-0000-000000000000','a0000000-0000-0000-0000-000000000000','a1000000-0000-0000-0000-000000000000','L-A');
insert into sayim (id, firma_id) values ('a6000000-0000-0000-0000-000000000000','a0000000-0000-0000-0000-000000000000');

-- Bir komutu çalıştırır: hata alır veya hiçbir satırı etkilemezse ENGELLENDI
create function pg_temp.dene(ad text, kullanici text, komut text) returns text language plpgsql as $$
declare n bigint;
begin
  perform set_config('request.jwt.claim.sub', kullanici, true);
  set local role authenticated;
  begin
    execute komut;
    get diagnostics n = row_count;
    reset role;
    if n = 0 then return 'ENGELLENDI  ' || ad; end if;
    return 'ACIK        ' || ad;
  exception when others then
    reset role;
    return 'ENGELLENDI  ' || ad;
  end;
end $$;

\set A '''00000000-0000-0000-0000-0000000000a1'''
\set S '''00000000-0000-0000-0000-0000000000a2'''
\set D '''00000000-0000-0000-0000-0000000000a3'''
\set B '''00000000-0000-0000-0000-0000000000b1'''
\set FB '''b0000000-0000-0000-0000-000000000000'''
\set FA '''a0000000-0000-0000-0000-000000000000'''

begin;
\echo '--- Firma izolasyonu: B firması, A firmasının kayıtlarına bağlanamamalı'
select pg_temp.dene('B, kendi kasasına A müşterisini yazar', :B, $$insert into kasa_hareket (firma_id,tur,tutar,cari_id) values ('b0000000-0000-0000-0000-000000000000','tahsilat',1,'a2000000-0000-0000-0000-000000000000')$$);
select pg_temp.dene('B, gider için A kategorisini kullanır', :B, $$insert into kasa_hareket (firma_id,tur,tutar,gider_kategori_id) values ('b0000000-0000-0000-0000-000000000000','gider',1,'a4000000-0000-0000-0000-000000000000')$$);
select pg_temp.dene('B, A ürününe barkod ekler', :B, $$insert into urun_barkod (firma_id,urun_id,barkod) values ('b0000000-0000-0000-0000-000000000000','a1000000-0000-0000-0000-000000000000','999')$$);
select pg_temp.dene('B, ürününü A kategorisine bağlar', :B, $$update urun set kategori_id='a3000000-0000-0000-0000-000000000000' where id='b1000000-0000-0000-0000-000000000000'$$);
select pg_temp.dene('B, A sayımına kalem ekler', :B, $$insert into sayim_kalemi (firma_id,sayim_id,urun_id,sayilan_miktar) values ('b0000000-0000-0000-0000-000000000000','a6000000-0000-0000-0000-000000000000','b1000000-0000-0000-0000-000000000000',1)$$);
select pg_temp.dene('B, sayımında A ürününü sayar', :B, $$with s as (insert into sayim (firma_id) values ('b0000000-0000-0000-0000-000000000000') returning id) insert into sayim_kalemi (firma_id,sayim_id,urun_id,sayilan_miktar) select 'b0000000-0000-0000-0000-000000000000',id,'a1000000-0000-0000-0000-000000000000',1 from s$$);
select pg_temp.dene('B, eşleştirme hafızasına A ürününü yazar', :B, $$insert into urun_eslestirme (firma_id,okunan_metin,urun_id) values ('b0000000-0000-0000-0000-000000000000','x','a1000000-0000-0000-0000-000000000000')$$);
select pg_temp.dene('B, satışta A müşterisini kullanır', :B, $$select islem_kaydet('{"tip":"satis","cari_id":"a2000000-0000-0000-0000-000000000000","tutar":5}')$$);
select pg_temp.dene('B, satışta A ürününü kullanır', :B, $$select islem_kaydet('{"tip":"satis","odenen_tutar":40,"kalemler":[{"urun_id":"a1000000-0000-0000-0000-000000000000","miktar":1}]}')$$);
select pg_temp.dene('B, alışta A partisini kullanır', :B, $$select islem_kaydet('{"tip":"alis","odenen_tutar":30,"kalemler":[{"urun_id":"b1000000-0000-0000-0000-000000000000","miktar":1,"birim_fiyat":30,"lot_id":"a5000000-0000-0000-0000-000000000000"}]}')$$);
select pg_temp.dene('B, A ürününe fire yazar', :B, $$select fire_kaydet('a1000000-0000-0000-0000-000000000000',1,'kayip')$$);
select pg_temp.dene('B, A kasasına kayıt yazar', :B, $$insert into kasa_hareket (firma_id,tur,tutar) values ('a0000000-0000-0000-0000-000000000000','gider',1)$$);
select pg_temp.dene('B, A firma ayarını değiştirir', :B, $$update firma set ad='x' where id='a0000000-0000-0000-0000-000000000000'$$);
select pg_temp.dene('B, kendini A firmasına taşır', :B, $$update kullanici set firma_id='a0000000-0000-0000-0000-000000000000' where id='00000000-0000-0000-0000-0000000000b1'$$);
select pg_temp.dene('B, A kullanıcısını kendine çeker', :B, $$update kullanici set rol='depo' where id='00000000-0000-0000-0000-0000000000a2'$$);

\echo '--- Yetki yükseltme'
select pg_temp.dene('Satış elemanı kendini patron yapar', :S, $$update kullanici set rol='patron' where id='00000000-0000-0000-0000-0000000000a2'$$);
select pg_temp.dene('Depocu kendini patron yapar', :D, $$update kullanici set rol='patron' where id='00000000-0000-0000-0000-0000000000a3'$$);
select pg_temp.dene('Satış elemanı yeni kullanıcı ekler', :S, $$insert into kullanici (id,firma_id,ad_soyad,rol) values ('00000000-0000-0000-0000-0000000000b1','a0000000-0000-0000-0000-000000000000','x','patron')$$);
select pg_temp.dene('Satış elemanı firma ayarını değiştirir', :S, $$update firma set eksi_stok_izni=true$$);
select pg_temp.dene('Patron kullanıcı limitini kendi artırır', :A, $$update firma set kullanici_limiti=100$$);
select pg_temp.dene('Satış elemanı ürün fiyatını değiştirir', :S, $$update urun set satis_fiyati=1$$);
select pg_temp.dene('Depocu kasa kaydı girer', :D, $$insert into kasa_hareket (firma_id,tur,tutar) values ('a0000000-0000-0000-0000-000000000000','gider',1)$$);
select pg_temp.dene('Satış elemanı kasa kaydını değiştirir', :S, $$update kasa_hareket set tutar=1$$);
select pg_temp.dene('Satış elemanı alış fiyatını okur', :S, $$select alis_fiyati from urun$$);
select pg_temp.dene('Patron denetim kaydını siler', :A, $$delete from denetim_kaydi$$);
select pg_temp.dene('Patron stok hareketi uydurur', :A, $$insert into stok_hareket (firma_id,urun_id,miktar,tur) values ('a0000000-0000-0000-0000-000000000000','a1000000-0000-0000-0000-000000000000',5,'alis')$$);
select pg_temp.dene('Patron işlem kaydını doğrudan siler', :A, $$delete from islem$$);

\echo '--- Çalışan yönetimi'
select pg_temp.dene('Tek patron kendini kapatır', :A, $$update kullanici set aktif=false where id='00000000-0000-0000-0000-0000000000a1'$$);
select pg_temp.dene('Tek patron kendi rolünü düşürür', :A, $$update kullanici set rol='depo' where id='00000000-0000-0000-0000-0000000000a1'$$);
select pg_temp.dene('Tek patron kendini siler', :A, $$delete from kullanici where id='00000000-0000-0000-0000-0000000000a1'$$);
select pg_temp.dene('Satış elemanı çalışanı kapatır', :S, $$update kullanici set aktif=false where id='00000000-0000-0000-0000-0000000000a3'$$);

\echo '--- Girişsiz kullanıcı'
select pg_temp.dene('Hesabı firmaya bağlı olmayan kullanıcı satış yapar', '00000000-0000-0000-0000-000000000099', $$select islem_kaydet('{"tip":"satis","tutar":5}')$$);
select pg_temp.dene('Hesabı firmaya bağlı olmayan kullanıcı kendini patron yapar', '00000000-0000-0000-0000-000000000099', $$insert into kullanici (id,firma_id,ad_soyad,rol) values ('00000000-0000-0000-0000-000000000099','a0000000-0000-0000-0000-000000000000','x','patron')$$);

\echo '--- Olması gerekenler (TAMAM beklenir)'
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
set local role authenticated;
update kullanici set aktif=false where id='00000000-0000-0000-0000-0000000000a3';
select case when (select aktif from kullanici where id='00000000-0000-0000-0000-0000000000a3') then 'ACIK        Patron çalışanı kapatamadı' else 'TAMAM       Patron çalışanı kapatır' end;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a3';
select case when aktif_firma_id() is null then 'TAMAM       Kapatılan çalışanın erişimi anında biter' else 'ACIK        Kapatılan çalışan hâlâ firmayı görüyor' end;
select case when (select count(*) from urun) = 0 then 'TAMAM       Kapatılan çalışan ürünleri göremez' else 'ACIK        Kapatılan çalışan ürünleri görüyor' end;
reset role;
\echo '--- Çalışan silme'
update kullanici set silinme=now() where id='00000000-0000-0000-0000-0000000000a3';
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
set local role authenticated;
select pg_temp.dene('Silinen çalışan yeniden açılır', '00000000-0000-0000-0000-0000000000a1', $$update kullanici set aktif=true where id='00000000-0000-0000-0000-0000000000a3'$$);
reset role;
rollback;
