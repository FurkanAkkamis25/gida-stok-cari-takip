# 1. Hafta — Proje Önerisi ve Ön Araştırma

**Proje:** Gıda İşletmeleri İçin Stok ve Cari Hesap Takip Sistemi
**Ders:** YMH455 Bitirme Projesi
**Öğrenci:** Furkan Akkamış (235542002)

---

## 1.1 Problem Tanımı

Küçük ve orta ölçekli gıda işletmeleri (market, şarküteri, toptancı, bakkal) günlük işlerinde üç ayrı takibi aynı anda yürütmek zorundadır:

1. **Stok:** Hangi üründen ne kadar var, ne zaman bitecek?
2. **Son kullanma tarihi (SKT):** Hangi partinin tarihi yaklaşıyor, ne kadar ürün bozulup çöpe gidiyor?
3. **Veresiye ve kasa:** Hangi müşteri ne kadar borçlu, hangi tedarikçiye ne kadar ödenecek, kasada ne var?

İşletmeyle yapılan ön görüşmelerde şu sorunlar öne çıktı:

| Sorun | Sonucu |
|---|---|
| Mevcut stok/muhasebe programları **çok karmaşık** | Çalışanlar kullanmıyor, kayıtlar eksik kalıyor |
| Veresiye **kâğıt deftere** ya da ayrı bir uygulamaya yazılıyor | Stok ile cari hesap birbirinden kopuk |
| SKT takibi **göz kararı** yapılıyor | Fark edilmeden tarihi geçen ürünler fireye dönüşüyor |
| Gelen irsaliyeler **elle** sisteme giriliyor | Zaman kaybı ve yazım hataları |
| Veriler tek telefonda tutuluyor | Telefon kaybolursa tüm kayıtlar gidiyor, birden fazla çalışan aynı veriyi göremiyor |

## 1.2 Projenin Amacı

Gıda işletmelerinin **stok, son kullanma tarihi, veresiye (cari hesap) ve kasa** takibini **tek, sade bir mobil uygulamada** birleştirmek.

Alt hedefler:
- Bir satış veya alış kaydı girildiğinde **stok, cari bakiye ve kasanın tek adımda kendiliğinden güncellenmesi**
- Gıdaya özel **parti (lot) ve SKT takibi**, **FEFO** (ilk SKT'si dolan ilk çıkar) kuralıyla otomatik çıkış
- **Yapay zeka desteği:** İrsaliye fotoğrafından otomatik alış kaydı ve SKT'si geçmeden satılamayacak ürünlerin önceden tahmini
- Muhasebe bilgisi gerektirmeyen, **5 dakikada öğrenilebilen** bir arayüz
- **Bulutta saklanan, çok kullanıcılı** yapı (patron, satış elemanı, depocu)

## 1.3 Hedef Kitle

- Market, şarküteri, bakkal ve kuruyemişçi gibi gıda perakendecileri
- Gıda toptancıları ve dağıtımcıları
- 1-10 çalışanlı, muhasebe programı kullanmayan ya da kullanmakta zorlanan işletmeler

## 1.4 Kapsam

**Kapsam içi:**
- Android mobil uygulama (Flutter ile yazılacağı için ileride iOS'a da derlenebilir)
- Ürün, müşteri ve tedarikçi kartları
- Satış, alış, iade, tahsilat, ödeme ve gider işlemleri
- Lot/SKT takibi, FEFO, fire kaydı, stok sayımı
- Barkod okuma (opsiyonel; elle giriş her zaman mümkün)
- Yapay zeka ile irsaliye okuma ve SKT risk analizi
- Özet ekranı, raporlar ve bildirimler

**Kapsam dışı (gelecek çalışmalar):**
- Web yönetim paneli
- iOS mağaza yayını
- Bordro ve personel yönetimi
- e-Fatura / e-Arşiv entegrasyonu
- Tam çevrimdışı çalışma ve senkronizasyon

## 1.5 Benzer Uygulamaların İncelenmesi

| Uygulama türü | Güçlü yanı | Eksik yanı (bu proje açısından) |
|---|---|---|
| **Veresiye defteri uygulamaları** (ör. Google Play'deki "Cari Hesap – Veresiye Defteri") | Çok sade arayüz, büyük butonlar, hızlı işlemler, vade takibi | Veriler cihazda tutuluyor ("dışarı yedek yok" uyarısı), tek kullanıcılı, SKT/lot takibi yok, reklamlı |
| **Bulut ön muhasebe programları** (ör. Paraşüt, BizimHesap) | Fatura, cari ve stok bir arada | Genel amaçlı; gıdaya özel SKT/lot/fire takibi yok; arayüz küçük esnaf için karmaşık |
| **Kurumsal ERP / muhasebe yazılımları** (ör. Logo, Mikro) | Çok kapsamlı | Pahalı, kurulum ve eğitim gerektiriyor, mobil kullanım ikincil |

**Sonuç:** Piyasada ya *sade ama yetersiz* ya da *kapsamlı ama karmaşık* çözümler var. Bu proje, **veresiye defteri uygulamalarının sadeliğini** gıdaya özel **SKT/lot takibi**, **bulut tabanlı çok kullanıcılı yapı** ve **yapay zeka desteğiyle** birleştirerek bu boşluğu hedefliyor.

## 1.6 Projenin Özgün Yanları

1. **Tek işlem, üç güncelleme:** Satış = stok çıkışı + müşteri borcu + kasa girişi
2. **FEFO ile otomatik parti seçimi:** Kullanıcı lot seçmek zorunda kalmaz
3. **Öğrenen irsaliye okuma:** Kullanıcının düzeltmeleriyle zamanla daha isabetli hale gelir
4. **SKT risk tahmini:** Satış hızına bakarak hangi ürünün fireye gideceğini önceden söyler
5. **Her işlemin birden fazla yolu:** Barkod, arama, listeden seçme veya sadece tutar girme
6. **Sıfır işletme maliyeti:** Ücretsiz bulut katmanı ve telefonda çalışan yapay zeka
