-- İade kuralları ve eş zamanlılık hazırlığı
\pset format unaligned
\pset tuples_only on
\set QUIET on
insert into auth.users values ('00000000-0000-0000-0000-0000000000c1'),('00000000-0000-0000-0000-0000000000c2');
insert into firma (id, ad) values ('c0000000-0000-0000-0000-000000000000','C');
insert into kullanici values
 ('00000000-0000-0000-0000-0000000000c1','c0000000-0000-0000-0000-000000000000','Patron','patron'),
 ('00000000-0000-0000-0000-0000000000c2','c0000000-0000-0000-0000-000000000000','Depo','depo');
insert into urun (id, firma_id, ad, alis_fiyati, satis_fiyati, skt_takibi) values ('c1000000-0000-0000-0000-000000000000','c0000000-0000-0000-0000-000000000000','Süt',30,100,false);
insert into cari (id, firma_id, tip, ad) values ('c2000000-0000-0000-0000-000000000000','c0000000-0000-0000-0000-000000000000','musteri','Ahmet');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
set role authenticated;
select 'alis', islem_kaydet('{"tip":"alis","odenen_tutar":3000,"kalemler":[{"urun_id":"c1000000-0000-0000-0000-000000000000","miktar":100,"birim_fiyat":30}]}') is not null;
-- 10 adet × 100 = 1000, %10 genel iskonto -> 900; hepsi veresiye
create temp table t (id uuid);
insert into t select islem_kaydet('{"tip":"satis","cari_id":"c2000000-0000-0000-0000-000000000000","iskonto_tutar":100,"kalemler":[{"urun_id":"c1000000-0000-0000-0000-000000000000","miktar":10}]}');
create temp table k (id uuid);
insert into k select id from islem_kalemi where islem_id = (select id from t);
create function pg_temp.j(m numeric) returns jsonb language sql as $$ select jsonb_build_array(jsonb_build_object('kalem_id',(select id from k),'miktar',m)) $$;
-- Tek çağrı: iade yapar, tutarını döndürür
create function pg_temp.iade(m numeric, para boolean) returns numeric language plpgsql as $$
declare v uuid; t numeric;
begin v := iade_kaydet((select id from t), pg_temp.j(m), para); select genel_toplam into t from islem where id = v; return t; end $$;
-- Beklenen ile karşılaştırır
create function pg_temp.esit(ad text, gercek numeric, beklenen numeric) returns text language sql as $$
  select case when gercek = beklenen then 'TAMAM       ' else 'ACIK        ' end || ad || ' (' || coalesce(gercek::text,'yok') || ', beklenen ' || beklenen || ')' $$;
-- Hata vermesi gereken komut
create function pg_temp.red(ad text, komut text) returns text language plpgsql as $$
begin execute komut; return 'ACIK        ' || ad;
exception when others then return 'ENGELLENDI  ' || ad || ': ' || sqlerrm; end $$;

select pg_temp.esit('4 adet iade tutarı (genel iskonto düşülmüş)', pg_temp.iade(4, false), 360);
select pg_temp.esit('Müşteri bakiyesi 900 -> 540', (select bakiye from cari_bakiye), 540);
select pg_temp.esit('Stok 90 -> 94', (select miktar from urun_stok), 94);
select pg_temp.red('Kalan 6 iken 7 adet iade', $$select iade_kaydet((select id from t), pg_temp.j(7), false)$$);
select pg_temp.red('İadesi olan satışı iptal', $$select islem_iptal((select id from t), 'x')$$);
select pg_temp.esit('Kalan 6 adet para iadesiyle', pg_temp.iade(6, true), 540);
select pg_temp.esit('Kasadan 540 ödendi', (select sum(tutar) from kasa_hareket where tur='odeme' and islem_id = (select id from islem where asil_islem_id=(select id from t) and genel_toplam=540)), 540);
select pg_temp.red('Tamamı iade edilmişken 1 adet daha', $$select iade_kaydet((select id from t), pg_temp.j(1), false)$$);
select 'iptal', islem_iptal((select id from islem where asil_islem_id=(select id from t) and genel_toplam=540), 'yanlış') is null;
select pg_temp.esit('İade iptal edilince kasa kaydı iptal', (select coalesce(sum(tutar),0) from kasa_hareket where tur='odeme' and durum='aktif' and islem_id = (select id from islem where asil_islem_id=(select id from t) and genel_toplam=540)), 0);
select pg_temp.esit('İade iptal edilince miktar yeniden iade edilebilir', pg_temp.iade(1, false), 90);
select pg_temp.red('Başka işlemin kalemiyle iade', $$select iade_kaydet((select id from t), '[{"kalem_id":"c9000000-0000-0000-0000-000000000000","miktar":1}]', false)$$);
select pg_temp.red('Sıfır miktarla iade', $$select iade_kaydet((select id from t), pg_temp.j(0), false)$$);
select pg_temp.red('Negatif miktarla iade', $$select iade_kaydet((select id from t), pg_temp.j(-5), false)$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
select pg_temp.red('Depocu satış iadesi yapar', $$select iade_kaydet((select id from t), pg_temp.j(1), false)$$);
