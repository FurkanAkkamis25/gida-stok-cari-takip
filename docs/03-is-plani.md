# İş Planı (12 Hafta)

**Proje Konusu:** Gıda İşletmeleri İçin Stok ve Cari Hesap Takip Sistemi

| İP No | İş Paketinin Adı | İş Paketi Kapsamında Yapılacaklar | İş Paketinin Çıktısı | Durum |
|---|---|---|---|---|
| 1 | Proje Konusunun Belirlenmesi ve Ön Araştırma | Gıda işletmelerinin stok, veresiye ve kasa takibindeki sorunlarının belirlenmesi, işletme ile ön görüşme, benzer uygulamaların incelenmesi | Proje önerisi, problem tanımı, benzer uygulama analizi | ✅ [Doküman](01-proje-onerisi.md) |
| 2 | Gereksinim Analizi ve Proje Planlama | Fonksiyonel ve fonksiyonel olmayan gereksinimlerin, kullanıcı rollerinin ve kullanım senaryolarının (barkodlu, elle ve ürünsüz giriş) çıkarılması, teknoloji seçimi, iş planının hazırlanması | Gereksinim analizi dokümanı (SRS), kullanım senaryoları, Use-Case diyagramı, iş planı | ✅ [Doküman](02-gereksinim-analizi.md) |
| 3 | Sistem Mimarisi ve Veritabanı Tasarımı | Sistem mimarisinin tasarlanması, stok, lot/SKT, cari hesap, kasa ve kullanıcı/rol tablolarının ve ilişkilerinin belirlenmesi, Supabase projesinin kurulması | Sistem mimari diyagramı, ER diyagramı, veritabanı SQL şeması | ✅ [Mimari](04-sistem-mimarisi.md), [Veritabanı](05-veritabani-tasarimi.md) |
| 4 | Arayüz Tasarımı ve Geliştirme Ortamının Kurulumu | Ana sayfa, hızlı işlemler, satış/alış ve cari ekranlarının taslak tasarımı (wireframe), Flutter projesinin ve Git deposunun oluşturulması | Ekran tasarımları (wireframe), Flutter proje iskeleti | ✅ [Taslaklar](wireframes/index.html), [Uygulama](../app) |
| 5 | Kullanıcı Girişi, Yetkilendirme ve Kart Tanımları | Giriş, rol bazlı yetkilendirme (patron, satış elemanı, depocu), ürün kartları (birim, çoklu barkod, KDV, SKT takibi ayarı), müşteri ve tedarikçi kartları | Giriş ve yetki modülü, ürün ve cari kart modülü | ✅ [Uygulama](../app/lib/features), [Gizlilik](05-veritabani-tasarimi.md#57-rol-bazlı-gizlilik-5-hafta) |
| 6 | Satış ve Alış İşlemleri | Barkod, arama, sık kullanılanlar, kategori ve elle barkod girişiyle ürün seçimi, ürünsüz (sadece tutar) işlem, adet/kg/koli birimleri, fiyat ve iskonto, stok ile cari bakiyenin otomatik güncellenmesi | Satış ve alış modülü, çoklu ürün seçim altyapısı | ✅ [Uygulama](../app/lib/features/islem) |
| 7 | Tahsilat, Ödeme, Gider ve Vade Takibi | Nakit, kart, havale ve veresiye ödeme, kısmi ödeme, tahsilat ve tedarikçi ödemeleri, gider kayıtları, kasa takibi, geciken ve yaklaşan vadelerin izlenmesi | Kasa ve cari hesap modülü, vade takibi | ✅ [Uygulama](../app/lib/features/kasa), [Vade](05-veritabani-tasarimi.md#58-vade-takibi-fifo-mahsup-7-hafta) |
| 8 | Lot/SKT, Fire, Sayım, İptal ve İade | Alışta lot ve SKT kaydı, satışta FEFO'ya göre parti önerisi, fire kaydı (sebepli), stok sayımı, işlem iptali, müşteri ve tedarikçi iadeleri | Lot/SKT takip, fire, sayım ve iade modülü | ✅ [Stok](../app/lib/features/stok), [İşlem geçmişi](../app/lib/features/islem) |
| 9 | Yapay Zeka Destekli Özellikler | Cihaz üzerinde metin tanıma (ML Kit OCR) ile irsaliyeden alış kaydı oluşturma ve düzenlenebilir onay ekranı, satış hızına göre SKT risk skorunun hesaplanması | Yapay zeka ile irsaliye okuma, SKT risk analizi | ✅ [İrsaliye](../app/lib/features/irsaliye), [Analiz](../app/lib/features/analiz) |
| 10 | Ana Sayfa Özeti, Raporlar ve Bildirimler | Alacak, borç ve kasa özet paneli, stok değeri, nakit akışı, kâr ve aylık karşılaştırma raporları, SKT ve vade bildirimleri, internet kesintisinde veri kaybını önleme | Özet paneli, raporlama modülü, bildirim sistemi | ✅ [Rapor](../app/lib/features/rapor), [Bildirim](../app/lib/features/bildirim) |
| 11 | Test ve Kullanılabilirlik Çalışması | Birim ve entegrasyon testleri, eş zamanlı işlem ve yetki testleri, işletme çalışanlarıyla kullanılabilirlik testi, hataların düzeltilmesi | Test raporu, kullanılabilirlik testi sonuçları, kararlı sürüm | ⏳ |
| 12 | Dokümantasyon, Yayın ve Sunum | Diyagramların son haline getirilmesi (sınıf, sıralama ve aktivite diyagramları), bitirme raporu ve kullanım kılavuzunun yazılması, Android sürümünün yayınlanması, sunum hazırlığı | Bitirme raporu, kullanım kılavuzu, Android uygulaması, proje sunumu | ⏳ |

## Aşamalar

```mermaid
gantt
    title Proje Takvimi (hafta)
    dateFormat X
    axisFormat %s
    section Analiz ve Tasarım
    Proje belirleme          :done, 1, 2
    Gereksinim analizi       :done, 2, 3
    Mimari ve veritabanı     :done, 3, 4
    Arayüz tasarımı          :4, 5
    section Geliştirme
    Giriş ve kartlar         :5, 6
    Satış ve alış            :6, 7
    Kasa ve cari             :7, 8
    Lot/SKT, fire, iade      :8, 9
    Yapay zeka               :9, 10
    Raporlar ve bildirimler  :10, 11
    section Test ve Teslim
    Test                     :11, 12
    Dokümantasyon ve sunum   :12, 13
```
