-- Yeni müşteri (firma) açar. Supabase SQL Editor'de çalıştırılır.
-- Önce: Authentication > Users > Add user ile patronun e-postası ve GEÇİCİ şifresi girilir
-- ("Auto Confirm User" işaretli). Sonra aşağıdaki dört satır doldurulup Run'a basılır.
do $$
declare
  v_firma_ad   text := 'FİRMA ADI';
  v_patron_ad  text := 'PATRON AD SOYAD';
  v_eposta     text := 'patron@ornek.com';
  v_limit      int  := 3;   -- sözleşmedeki kullanıcı sayısı (patron dahil)
  v_firma uuid;
  v_kullanici uuid;
begin
  if v_firma_ad = 'FİRMA ADI' then raise exception 'Önce firma bilgilerini doldurun'; end if;
  select id into v_kullanici from auth.users where lower(email) = lower(trim(v_eposta));
  if v_kullanici is null then raise exception '% için hesap yok. Önce Authentication > Users bölümünden ekleyin.', v_eposta; end if;
  if exists (select 1 from public.kullanici where id = v_kullanici) then raise exception '% zaten bir firmaya bağlı', v_eposta; end if;

  insert into public.firma (ad, kullanici_limiti) values (v_firma_ad, v_limit) returning id into v_firma;
  insert into public.kullanici (id, firma_id, ad_soyad, rol) values (v_kullanici, v_firma, v_patron_ad, 'patron');
  insert into public.gider_kategori (firma_id, ad)
  select v_firma, ad from unnest(array['Kira', 'Elektrik / Su', 'Yakıt', 'Personel', 'Diğer']) ad;
  raise notice '% açıldı (firma id: %)', v_firma_ad, v_firma;
end $$;
