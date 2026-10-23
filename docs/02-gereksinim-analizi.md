# 2. Hafta — Gereksinim Analizi (SRS) ve Proje Planlama

## 2.1 Kullanıcı Rolleri

| Rol | Açıklama | Yetkiler |
|---|---|---|
| **Patron (Yönetici)** | İşletme sahibi | Her şey: tüm işlemler, raporlar, iptal, kullanıcı yönetimi, ürün fiyatları |
| **Satış Elemanı** | Tezgâh/satış personeli | Satış, satış iadesi, tahsilat, müşteri ekleme. **Alış fiyatını, alış işlemlerini ve kârı göremez** |
| **Depocu** | Depo/mal kabul personeli | Alış, fire, sayım. Alış fiyatlarını yalnızca kendi girdiği alış işlemlerinde görür. **Satış fiyatını, satış işlemlerini, cari bakiyeleri ve kasayı göremez** |

## 2.2 Kullanım Durumu (Use-Case) Diyagramı

```mermaid
flowchart LR
    P(("👤 Patron"))
    S(("👤 Satış<br/>Elemanı"))
    D(("👤 Depocu"))

    subgraph Sistem["Stok ve Cari Hesap Takip Sistemi"]
        UC1([Giriş yap])
        UC2([Ürün / cari kartı yönet])
        UC3([Satış yap])
        UC4([Alış yap])
        UC5([İrsaliyeden alış oluştur<br/>— yapay zeka])
        UC6([Tahsilat al])
        UC7([Ödeme yap])
        UC8([Gider ekle])
        UC9([İade al / yap])
        UC10([Fire kaydet])
        UC11([Stok sayımı yap])
        UC12([İşlem iptal et])
        UC13([Raporları görüntüle])
        UC14([SKT risk ve sipariş<br/>önerilerini gör])
        UC15([Kullanıcı yönet])
        UC16([Barkod okut])
    end

    P --- UC1 & UC2 & UC3 & UC4 & UC6 & UC7 & UC8 & UC9 & UC10 & UC11 & UC12 & UC13 & UC14 & UC15
    S --- UC1 & UC3 & UC6 & UC9
    D --- UC1 & UC4 & UC5 & UC10 & UC11 & UC14

    UC3 -. "«extend»" .-> UC16
    UC4 -. "«extend»" .-> UC16
    UC11 -. "«extend»" .-> UC16
    UC5 -. "«include»" .-> UC4
```

> `«extend»`: Barkod okutma isteğe bağlıdır; ürün her zaman elle de seçilebilir.
> `«include»`: İrsaliye okuma sonunda her zaman alış kaydı oluşturur.

## 2.3 Fonksiyonel Gereksinimler

### Kimlik doğrulama ve yetki
- **FR-01** Kullanıcı e-posta ve şifre ile giriş yapabilmelidir.
- **FR-02** Her kullanıcı yalnızca kendi firmasının verilerini görebilmelidir.
- **FR-03** Ekranlar ve işlemler kullanıcının rolüne göre kısıtlanmalıdır (bkz. 2.1).
- **FR-04** Firmanın kullanıcı sayısı lisans limitini aşamamalıdır.

### Ürün ve cari kartları
- **FR-05** Ürün; ad, kategori, birim (adet/kg/lt), KDV oranı, alış ve satış fiyatı, kritik stok seviyesi ve "SKT takibi yapılsın mı" bilgisiyle tanımlanabilmelidir.
- **FR-06** Bir ürüne birden fazla barkod tanımlanabilmeli, her barkodun bir çarpanı olmalıdır (ör. koli barkodu = 12 adet).
- **FR-07** Müşteri ve tedarikçi; ad, telefon, vergi no ve varsayılan vade günüyle tanımlanabilmelidir.

### Ürün seçimi (satış, alış, sayım, fire ekranlarında ortak)
- **FR-08** Ürün şu yollardan biriyle seçilebilmelidir: barkod okutma, isimle arama, sık kullanılanlar, kategoriden seçme, barkod numarasını elle yazma.
- **FR-09** Tanınmayan barkod okutulduğunda "yeni ürün ekle" veya "mevcut ürüne bağla" seçenekleri sunulmalıdır.
- **FR-10** Kamera izni yoksa veya barkod okunamıyorsa elle giriş her zaman mümkün olmalıdır.

### Satış ve alış
- **FR-11** Satış/alış ürünlü (kalemli) veya **ürünsüz** (sadece tutar) yapılabilmelidir.
- **FR-12** Fiyat ürün kartından otomatik gelmeli, elle değiştirilebilmelidir. Satır ve toplam bazında iskonto yapılabilmelidir.
- **FR-13** Ödeme nakit, kart, havale veya veresiye olabilmeli; **kısmi ödeme** desteklenmelidir.
- **FR-14** Müşteri seçilmeden (perakende) yapılan satışta tutarın tamamı ödenmelidir.
- **FR-15** Bir satış/alış kaydedildiğinde **stok, cari bakiye ve kasa tek seferde** güncellenmelidir.
- **FR-16** Kalan borç için vade tarihi girilmezse carinin varsayılan vadesi uygulanmalıdır.
- **FR-17** Stok yetersizse işlem engellenmeli; firma ayarıyla eksi stoğa izin verilebilmelidir.

### Lot / SKT ve fire
- **FR-18** SKT takipli ürünlerin alışında lot numarası ve SKT girilebilmelidir; lot no boş bırakılırsa otomatik üretilmelidir.
- **FR-19** Satışta lot seçilmezse **FEFO** kuralıyla SKT'si en yakın lottan başlanarak çıkış yapılmalıdır.
- **FR-20** Fire; sebebiyle birlikte (SKT geçti, bozuldu, hasarlı, kayıp, diğer) kaydedilebilmelidir.
- **FR-21** Stok sayımında sayılan ile sistemdeki miktar arasındaki fark otomatik düzeltilmelidir.

### Kasa ve cari
- **FR-22** Tahsilat, ödeme ve gider (kategorili) kaydedilebilmelidir.
- **FR-23** Her carinin güncel bakiyesi ve vade durumu (geciken / yaklaşan) görülebilmelidir.

### İptal ve iade
- **FR-24** İşlemler silinmemeli, **iptal** edilmelidir; iptalde stok ve bakiye geri alınmalıdır.
- **FR-25** İptal yalnızca patron tarafından yapılabilmelidir.
- **FR-26** Müşteri iadesi ve tedarikçiye iade yapılabilmelidir.
- **FR-27** İşlem, kasa ve ürün değişikliklerinin geçmişi (denetim kaydı) tutulmalıdır.

### Yapay zeka
- **FR-28** İrsaliye fotoğrafından ürün, miktar, fiyat ve SKT bilgileri çıkarılarak alış formu doldurulmalıdır.
- **FR-29** Yapay zekanın çıkardığı veriler **her zaman bir onay ekranında** gösterilmeli, kullanıcı onaylamadan kayıt yapılmamalıdır.
- **FR-30** Kullanıcının irsaliye satırı için yaptığı ürün eşleştirmesi hatırlanmalı ve sonraki irsaliyelerde otomatik uygulanmalıdır.
- **FR-31** Her lot için satış hızına göre SKT risk seviyesi ve tahmini fire miktarı hesaplanmalıdır.
- **FR-32** Yakında bitecek ürünler için sipariş önerisi sunulmalıdır.

### Raporlar ve bildirimler
- **FR-33** Ana sayfada toplam alacak, toplam borç, kasa ve günün hareketleri gösterilmelidir.
- **FR-34** Stok değeri, nakit akışı, kâr ve aylık karşılaştırma raporları sunulmalıdır.
- **FR-35** SKT yaklaşan/riskli ürünler, kritik stok ve vadesi gelen ödemeler için bildirim gönderilmelidir.

## 2.4 Fonksiyonel Olmayan Gereksinimler

| Kod | Kategori | Gereksinim |
|---|---|---|
| NFR-01 | Kullanılabilirlik | Temel bir işlem (satış, alış) en fazla 3 adımda tamamlanmalı; muhasebe terimi kullanılmamalı |
| NFR-02 | Kullanılabilirlik | Yeni bir kullanıcı eğitim almadan 5 dakika içinde satış yapabilmeli |
| NFR-03 | Güvenlik | Firma verileri veritabanı seviyesinde (RLS) birbirinden ayrılmalı |
| NFR-04 | Güvenlik / KVKK | Yapay zeka işlemleri cihaz üzerinde yapılmalı; irsaliye görüntüsü üçüncü taraflara gönderilmemeli |
| NFR-05 | Veri bütünlüğü | Stok, cari ve kasa güncellemeleri tek veritabanı işleminde (transaction) yapılmalı; eş zamanlı satışlarda stok tutarsızlığı oluşmamalı |
| NFR-06 | Güvenilirlik | Veriler bulutta tutulmalı ve günlük yedeklenmeli |
| NFR-07 | Güvenilirlik | İnternet kesildiğinde girilen form verisi kaybolmamalı |
| NFR-08 | Performans | Barkod okutulduktan sonra ürün 1 saniye içinde ekrana gelmeli |
| NFR-09 | Maliyet | Aylık işletme maliyeti 0 TL olmalı (ücretsiz katmanlar) |
| NFR-10 | Taşınabilirlik | Android 8.0+ desteklenmeli; kod iOS'a ek geliştirme olmadan derlenebilmeli |

## 2.5 Kullanım Senaryoları (Örnekler)

### Senaryo 1 — Veresiye satış (barkodlu, kısmi ödeme)
1. Satış elemanı **Satış Ekle**'ye basar.
2. Müşterinin getirdiği ürünleri okutur; ürünler fiyatlarıyla sepete eklenir.
3. Müşteri olarak "Ahmet Bey"i seçer, ödeme alanına 400 TL nakit yazar.
4. **Kaydet** der. Sistem stoktan FEFO ile düşer, kasaya 400 TL ekler, kalan tutarı Ahmet Bey'in borcuna 15 gün vadeyle yazar.

### Senaryo 2 — Ürünsüz veresiye
1. Satış elemanı **Satış Ekle** → müşteri "Ahmet Bey" → sadece **500 TL** yazar → Kaydet.
2. Stok değişmez, Ahmet Bey'in borcu 500 TL artar.

### Senaryo 3 — İrsaliyeden alış (yapay zeka)
1. Depocu **Alış Ekle** → **İrsaliye Fotoğrafı** seçer, irsaliyeyi çeker.
2. Telefon, irsaliyedeki metni okur; satırları ürün, miktar, fiyat ve SKT olarak ayırır.
3. Her satır firmanın ürünleriyle eşleştirilir; emin olunamayan satırlar sarı ile işaretlenir.
4. Depocu yanlış eşleşmeyi düzeltir, **Onayla** der. Sistem düzeltmeyi hatırlar.
5. Stok lot ve SKT bilgisiyle artar, tedarikçinin alacağı yazılır.

### Senaryo 4 — Barkod tanınmıyor
1. Okutulan barkod sistemde yok.
2. Uygulama sorar: **Yeni ürün olarak ekle** / **Mevcut bir ürüne bağla** / **Vazgeç**.
3. "Yeni ürün" seçilirse barkod dolu olarak kısa ürün formu açılır.

### Senaryo 5 — Yanlış girilen satışın iptali
1. Patron işlem geçmişinden satışı açar, **İptal Et** der ve sebep yazar.
2. Stok geri girer, müşteri borcu ve kasa düzeltilir; kayıt silinmez, "iptal" olarak kalır ve denetim kaydına yazılır.

### Senaryo 6 — SKT riski uyarısı
1. Her sabah sistem her lot için satış hızını ve kalan günü karşılaştırır.
2. "40 adet yoğurt, günde 5 satılıyor, 5 gün kaldı → ~15 adet fire riski" bildirimi gönderilir.
3. Patron indirim yapmaya ya da tedarikçiye iadeye karar verir.

### Hata ve sınır durumları
| Durum | Sistemin davranışı |
|---|---|
| Stok yetersiz | Uyarı ve engel (eksi stok izni varsa uyarı ile devam) |
| SKT geçmiş ürün satılıyor | Uyarı, onaylanırsa devam ve kayıt |
| Perakende satışta eksik ödeme | Engel: "Tutarın tamamı ödenmeli" |
| Ödeme borçtan fazla | Fazlası cariye alacak olarak yazılır |
| İki kişi aynı ürünü aynı anda satıyor | Veritabanı kilidiyle sıraya alınır, stok tutarlı kalır |
| İnternet yok | Uyarı; form korunur, bağlantı gelince gönderilir |
| Yetkisiz işlem (ör. depocunun satış yapması) | Veritabanı seviyesinde reddedilir |

## 2.6 Teknoloji Seçimi

| Katman | Seçim | Gerekçe |
|---|---|---|
| Mobil uygulama | **Flutter (Dart)** | Tek kodla Android ve iOS, yüksek performans, zengin paket ekosistemi |
| Veritabanı | **PostgreSQL (Supabase)** | İlişkisel veri (stok-cari-kasa) için uygun; RLS ile çok firmalı güvenlik; ücretsiz katman |
| Kimlik doğrulama | **Supabase Auth** | Hazır, güvenli, JWT tabanlı |
| İş kuralları | **PostgreSQL fonksiyonları (RPC)** | Stok/cari/kasa güncellemesi tek transaction'da, istemciden bağımsız |
| Barkod okuma | **mobile_scanner (ML Kit)** | Cihaz üzerinde, ücretsiz, hızlı |
| Metin tanıma (OCR) | **Google ML Kit Text Recognition** | Cihaz üzerinde, ücretsiz, internet gerektirmez |
| Ürün eşleştirme | **PostgreSQL pg_trgm** | Trigram benzerliği ile bulanık arama |
| Bildirim | **Firebase Cloud Messaging** + **pg_cron** | Ücretsiz; günlük zamanlanmış kontroller |
| Yedekleme | **GitHub Actions** ile günlük `pg_dump` | Ücretsiz otomatik yedek |
| Sürüm kontrolü | **Git + GitHub** | |

İş planı için bkz. [03-is-plani.md](03-is-plani.md).
