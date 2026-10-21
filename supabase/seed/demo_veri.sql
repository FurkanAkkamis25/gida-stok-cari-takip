-- Demo firma ve örnek veriler (sunum ve App Store incelemesi için)
-- Kullanım: Supabase SQL Editor'de şema kurulduktan sonra çalıştırın.
-- Kullanıcı bağlamak için: Authentication > Users'dan bir kullanıcı oluşturup
-- en alttaki insert'te id'sini yazın.

insert into firma (id, ad, telefon, kullanici_limiti)
values ('d0000000-0000-0000-0000-000000000001', 'Demo Gıda Market', '0555 000 00 00', 5);

insert into kategori (id, firma_id, ad) values
  ('d1000000-0000-0000-0000-000000000001', 'd0000000-0000-0000-0000-000000000001', 'Süt Ürünleri'),
  ('d1000000-0000-0000-0000-000000000002', 'd0000000-0000-0000-0000-000000000001', 'Kuru Gıda'),
  ('d1000000-0000-0000-0000-000000000003', 'd0000000-0000-0000-0000-000000000001', 'Şarküteri'),
  ('d1000000-0000-0000-0000-000000000004', 'd0000000-0000-0000-0000-000000000001', 'Temizlik');

insert into urun (firma_id, kategori_id, ad, birim, kdv_orani, alis_fiyati, satis_fiyati, kritik_stok, skt_takibi, sik_kullanilan) values
  ('d0000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000001', 'Günlük Süt 1 L',        'adet', 1,  30,  40, 10, true,  true),
  ('d0000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000001', 'Yoğurt 1 kg',           'adet', 1,  55,  75,  5, true,  true),
  ('d0000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000001', 'Ayran 200 ml',          'adet', 1,   8,  15, 24, true,  true),
  ('d0000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000003', 'Beyaz Peynir',          'kg',   1, 180, 260,  2, true,  false),
  ('d0000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000003', 'Siyah Zeytin',          'kg',   1, 120, 180,  2, true,  false),
  ('d0000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000002', 'Pirinç 1 kg',           'adet', 1,  45,  65, 10, true,  false),
  ('d0000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000002', 'Ayçiçek Yağı 1 L',      'adet', 1,  70,  95, 10, true,  false),
  ('d0000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000004', 'Bulaşık Deterjanı 1 L', 'adet', 20, 60, 110,  5, false, false);

insert into cari (firma_id, tip, ad, telefon, varsayilan_vade_gun) values
  ('d0000000-0000-0000-0000-000000000001', 'tedarikci', 'Anadolu Süt Toptan',  '0555 111 11 11', 30),
  ('d0000000-0000-0000-0000-000000000001', 'tedarikci', 'Ege Gıda Dağıtım',    '0555 222 22 22', 45),
  ('d0000000-0000-0000-0000-000000000001', 'musteri',   'Ahmet Yılmaz',        '0555 333 33 33', 15),
  ('d0000000-0000-0000-0000-000000000001', 'musteri',   'Köşe Kafe',           '0555 444 44 44', 30);

insert into gider_kategori (firma_id, ad) values
  ('d0000000-0000-0000-0000-000000000001', 'Kira'),
  ('d0000000-0000-0000-0000-000000000001', 'Elektrik / Su'),
  ('d0000000-0000-0000-0000-000000000001', 'Yakıt'),
  ('d0000000-0000-0000-0000-000000000001', 'Personel'),
  ('d0000000-0000-0000-0000-000000000001', 'Diğer');

-- insert into kullanici (id, firma_id, ad_soyad, rol)
-- values ('<auth.users id>', 'd0000000-0000-0000-0000-000000000001', 'Demo Yönetici', 'patron');
