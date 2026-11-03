# 3. Hafta — Sistem Mimarisi

## 4.1 Genel Mimari

```mermaid
flowchart TB
    subgraph Cihaz["📱 Android Cihaz (Flutter)"]
        UI["Arayüz<br/>Ana sayfa · Satış · Alış · Cari · Raporlar"]
        BAR["Barkod Okuyucu<br/>(mobile_scanner / ML Kit)"]
        OCR["Metin Tanıma — OCR<br/>(ML Kit, cihaz üzerinde)"]
        PARSE["İrsaliye Ayrıştırıcı<br/>(satır birleştirme + kurallar)"]
        UI --> BAR
        UI --> OCR --> PARSE --> UI
    end

    subgraph Supabase["☁️ Supabase (ücretsiz katman)"]
        AUTH["Auth<br/>(e-posta + şifre, JWT)"]
        API["REST / RPC API"]
        subgraph PG["PostgreSQL"]
            RLS["Satır Bazlı Güvenlik<br/>(firma izolasyonu + rol)"]
            RPC["İş Kuralı Fonksiyonları<br/>islem_kaydet · islem_iptal · fire_kaydet · sayim_tamamla"]
            AI["Analiz Görünümleri<br/>skt_risk · siparis_onerisi · urun_eslestir"]
            CRON["pg_cron<br/>(her sabah risk kontrolü)"]
        end
        EDGE["Edge Function<br/>(bildirim gönderici)"]
    end

    FCM["Firebase Cloud Messaging"]
    GH["GitHub Actions<br/>(günlük yedek)"]

    UI -- "giriş" --> AUTH
    UI -- "HTTPS + JWT" --> API --> RLS --> RPC
    PARSE -- "ürün eşleştirme" --> API
    CRON --> AI --> EDGE --> FCM -- "bildirim" --> UI
    GH -- "pg_dump" --> PG
```

### Katmanlar

| Katman | Sorumluluk |
|---|---|
| **Arayüz (Flutter)** | Ekranlar, form doğrulama, barkod okuma, OCR. İş kuralı içermez. |
| **API (Supabase)** | Kimlik doğrulama ve veritabanına güvenli erişim. Ayrı bir sunucu kodu yazılmaz. |
| **Veritabanı (PostgreSQL)** | Veri, güvenlik (RLS) ve **tüm iş kuralları**. Stok, cari ve kasa tek transaction içinde güncellenir. |
| **Zamanlanmış işler** | pg_cron ile günlük SKT/vade/kritik stok kontrolü → bildirim. |

**Neden iş kuralları veritabanında?**
- Satış kaydı yarıda kesilirse (ör. internet koparsa) stok düşüp borç yazılmaması gibi tutarsızlıklar oluşamaz; ya hepsi olur ya hiçbiri.
- Eş zamanlı iki satış aynı ürünü düşerken veritabanı kilidiyle sıraya alınır.
- İleride web paneli veya iOS uygulaması eklendiğinde aynı kurallar otomatik geçerli olur.

## 4.2 Örnek Akış: Veresiye Satış

```mermaid
sequenceDiagram
    actor S as Satış Elemanı
    participant A as Mobil Uygulama
    participant DB as PostgreSQL (RPC)

    S->>A: Satış Ekle → barkod okut
    A->>DB: barkod_bul('8690000000028')
    DB-->>A: Günlük Süt 1 L (çarpan 12)
    S->>A: Müşteri: Ahmet Bey, 400 TL nakit → Kaydet
    A->>DB: islem_kaydet({tip: satis, kalemler, odenen_tutar: 400})
    activate DB
    DB->>DB: Yetki kontrolü (rol = satis/patron)
    DB->>DB: Fiş ve kalemleri yaz
    DB->>DB: FEFO ile lotlardan stok düş (ürün kilidi)
    DB->>DB: Kasaya 400 TL tahsilat
    DB->>DB: Kalan borç için vade = bugün + 15 gün
    DB-->>A: işlem id
    deactivate DB
    A-->>S: "Satış kaydedildi — Ahmet Bey bakiyesi: 800 TL"
```

## 4.3 Yapay Zeka Tasarımı

İki özellik de **ücretli bir yapay zeka servisi kullanmaz**, maliyeti sıfırdır ve müşteri verisi telefondan dışarı çıkmaz (KVKK açısından avantaj).

### A) İrsaliye Okuma

```mermaid
flowchart LR
    F["📷 İrsaliye<br/>fotoğrafı"] --> O["① OCR<br/>ML Kit<br/>(cihazda)"]
    O --> S["② Satır oluşturma<br/>aynı hizadaki<br/>kelimeleri birleştir"]
    S --> P["③ Alan ayrıştırma<br/>miktar · birim · fiyat<br/>SKT · barkod"]
    P --> M["④ Ürün eşleştirme<br/>urun_eslestir()<br/>öğrenilmiş → trigram"]
    M --> C["⑤ Onay ekranı<br/>kullanıcı düzeltir"]
    C --> K["Alış kaydı<br/>islem_kaydet()"]
    C --> L["⑥ Öğrenme<br/>eslestirme_ogren()"]
    L -. "sonraki irsaliyede" .-> M
```

| Adım | Yöntem |
|---|---|
| ① OCR | Google ML Kit Text Recognition — metin blokları ve konumları |
| ② Satır oluşturma | Dikey konumu yakın olan kelimeler aynı satıra alınır |
| ③ Alan ayrıştırma | Düzenli ifadeler: miktar + birim (`12 AD`, `5 KG`), Türk para biçimi (`1.234,56`), tarih (`GG.AA.YYYY`), 13 haneli EAN barkod |
| ④ Eşleştirme | Önce bu tedarikçi için **öğrenilmiş eşleştirme**, yoksa **trigram benzerliği** (PostgreSQL `pg_trgm`). Türkçe karakterler normalize edilir: OCR'ın "SUT" okuması "Süt" ile eşleşir |
| ⑤ Onay | Benzerlik skoru düşük satırlar sarı işaretlenir; yapay zeka asla doğrudan kayıt yapmaz |
| ⑥ Öğrenme | Kullanıcının onayladığı eşleştirme `urun_eslestirme` tablosuna yazılır |

**Ölçülecek başarı metriği (11. hafta):** İrsaliye başına otomatik doğru eşleşen satır oranı; ilk irsaliyelerden sonrakilere doğru artışı.

#### Uygulama (9. hafta)

| Parça | Dosya |
|---|---|
| OCR (telefonda ML Kit; web'de devre dışı, metin yapıştırma ile denenebilir) | `app/lib/features/irsaliye/ocr*.dart` |
| ② Satır birleştirme ve ③ alan ayrıştırma | `app/lib/features/irsaliye/irsaliye_ayristirici.dart` |
| ④ Eşleştirme, ⑤ onay ekranı, ⑥ öğrenme | `app/lib/features/irsaliye/irsaliye_ekrani.dart` |

Ayrıştırıcı kameradan bağımsızdır ve 20 birim testiyle doğrulanır. Test edilen durumlar şunlardır:
- Ürün adındaki ölçünün ("SÜT **1 LT** … **24 AD**") miktar sanılmaması
- Türk para biçimi (1.234,56)
- e-İrsaliye birim kodları (C62, KGM)
- KDV yüzdesi, iki haneli yıl ve geçersiz tarih
- Başlık ve dip satırlarının (TOPLAM, KDV, İRSALİYE…) atlanması
- OCR konumlarından satır birleştirme

Eşleştirme sırası: barkod → bu tedarikçi için öğrenilmiş yazım → isim benzerliği. Benzerlik **0,45**'in altındaysa ürün otomatik seçilmez; kullanıcıya öneri olarak gösterilir.

### B) SKT Risk Analizi ve Talep Tahmini

FEFO varsayımıyla (önce SKT'si yakın lot satılır) her lot için:

```
Günlük satış hızı   = son 30 günün üstel ağırlıklı ortalaması (ağırlık 0,9^gün)
Kümülatif miktar    = bu lot + SKT'si daha yakın lotların kalanı
Tahmini tükenme     = kümülatif miktar ÷ günlük hız
Risk oranı          = tahmini tükenme ÷ SKT'ye kalan gün
Tahmini fire        = lot kalanı − SKT'ye kadar satılabilecek miktar
```

| Risk oranı | Seviye | Öneri |
|---|---|---|
| < 0,7 | 🟢 Düşük | — |
| 0,7 – 1,0 | 🟡 Orta | Rafta öne çıkar |
| > 1,0 | 🔴 Yüksek | İndirim veya tedarikçiye iade |
| SKT geçmiş | ⚫ | Fire kaydı öner |

Aynı satış hızıyla **sipariş önerisi** de üretilir: 7 gün içinde bitecek veya kritik seviyenin altındaki ürünler için 14 günlük ihtiyaç kadar.

Uygulama: `urun_satis_hizi`, `skt_risk` ve `siparis_onerisi` veritabanı görünümleri ([SQL](../supabase/migrations/20261021000000_ilk_sema.sql)).

## 4.4 Güvenlik

| Önlem | Nasıl |
|---|---|
| Firma izolasyonu | Her tabloda `firma_id`; RLS kuralı `firma_id = aktif_firma_id()` |
| Rol bazlı yetki | RPC fonksiyonları rolü kontrol eder; kasa sadece patron ve satış elemanına görünür |
| Fiyat gizleme | `urun_gorunum`: depocuya fiyat, satış elemanına alış fiyatı gösterilmez |
| Veri bütünlüğü | Stok, işlem ve kalem tablolarına doğrudan yazma kapalı; yalnızca RPC ile |
| Değişiklik geçmişi | `denetim_kaydi` tablosu (tetikleyici ile) |
| Kayıt silme | İşlemler silinmez, iptal edilir |

## 4.5 Maliyet

| Kalem | Çözüm | Aylık maliyet |
|---|---|---|
| Veritabanı, API, Auth | Supabase Free (500 MB) | 0 TL |
| OCR ve barkod | ML Kit (cihazda) | 0 TL |
| Bildirim | Firebase Cloud Messaging | 0 TL |
| Yedekleme | GitHub Actions | 0 TL |
| Android dağıtımı | APK (Google Play opsiyonel, tek seferlik ~25 $) | 0 TL |
