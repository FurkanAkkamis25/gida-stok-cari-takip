# 3. Hafta — Veritabanı Tasarımı

SQL şeması: [`supabase/migrations/20261021000000_ilk_sema.sql`](../supabase/migrations/20261021000000_ilk_sema.sql)

## 5.1 Tasarım İlkeleri

1. **Çok firmalı (multi-tenant):** Tüm tablolar `firma_id` taşır; firmalar RLS ile ayrılır.
2. **Stok hesaplanır, saklanmaz:** Ürünün stoğu `stok_hareket` tablosundaki hareketlerin toplamıdır. Böylece "stok neden bu?" sorusunun cevabı her zaman hareket geçmişinde vardır.
3. **Bakiye hesaplanır, saklanmaz:** Cari bakiye = işlemler (satış, alış, iadeler) + kasa hareketleri (tahsilat, ödeme).
4. **Hiçbir işlem silinmez:** İptal edilen işlemin stok etkisi ters hareketle geri alınır; kayıt "iptal" durumunda kalır.
5. **Fiyatlar KDV dahildir:** Esnafın alışık olduğu biçim; KDV tutarı içinden hesaplanır.

## 5.2 ER Diyagramı

```mermaid
erDiagram
    FIRMA ||--o{ KULLANICI : "çalışanları"
    FIRMA ||--o{ URUN : ""
    FIRMA ||--o{ CARI : ""
    FIRMA ||--o{ ISLEM : ""
    FIRMA ||--o{ KASA_HAREKET : ""

    KATEGORI   ||--o{ URUN : "gruplar"
    URUN       ||--o{ URUN_BARKOD : "barkodları"
    URUN       ||--o{ LOT : "partileri"
    URUN       ||--o{ STOK_HAREKET : ""
    LOT        |o--o{ STOK_HAREKET : ""

    CARI       |o--o{ ISLEM : "müşteri / tedarikçi"
    ISLEM      ||--o{ ISLEM_KALEMI : "kalemleri"
    URUN       ||--o{ ISLEM_KALEMI : ""
    ISLEM_KALEMI ||--o{ STOK_HAREKET : "stok etkisi"

    CARI       |o--o{ KASA_HAREKET : "tahsilat / ödeme"
    ISLEM      |o--o{ KASA_HAREKET : "peşin kısım"
    GIDER_KATEGORI |o--o{ KASA_HAREKET : "gider"

    SAYIM      ||--o{ SAYIM_KALEMI : ""
    SAYIM      |o--o{ STOK_HAREKET : "düzeltme"
    URUN       ||--o{ SAYIM_KALEMI : ""

    CARI       |o--o{ URUN_ESLESTIRME : "tedarikçi"
    URUN       ||--o{ URUN_ESLESTIRME : "öğrenilmiş"

    FIRMA {
        uuid id PK
        text ad
        bool eksi_stok_izni
        int kullanici_limiti
    }
    KULLANICI {
        uuid id PK "auth.users"
        uuid firma_id FK
        text ad_soyad
        enum rol "patron | satis | depo"
    }
    URUN {
        uuid id PK
        uuid firma_id FK
        uuid kategori_id FK
        text ad
        enum birim "adet | kg | lt"
        numeric kdv_orani
        numeric alis_fiyati
        numeric satis_fiyati
        numeric kritik_stok
        bool skt_takibi
    }
    URUN_BARKOD {
        uuid id PK
        uuid urun_id FK
        text barkod UK
        numeric carpan "koli=12"
    }
    LOT {
        uuid id PK
        uuid urun_id FK
        text lot_no
        date skt
    }
    CARI {
        uuid id PK
        uuid firma_id FK
        enum tip "musteri | tedarikci"
        text ad
        int varsayilan_vade_gun
    }
    ISLEM {
        uuid id PK
        enum tip "satis | alis | iadeler"
        uuid cari_id FK "null=perakende"
        date vade_tarihi
        numeric genel_toplam
        enum durum "aktif | iptal"
    }
    ISLEM_KALEMI {
        uuid id PK
        uuid islem_id FK
        uuid urun_id FK
        numeric miktar
        numeric birim_fiyat
        numeric satir_toplam
    }
    STOK_HAREKET {
        uuid id PK
        uuid urun_id FK
        uuid lot_id FK
        numeric miktar "+ giriş / - çıkış"
        enum tur
        enum fire_nedeni
    }
    KASA_HAREKET {
        uuid id PK
        enum tur "tahsilat | odeme | gider"
        enum yontem "nakit | kart | havale"
        numeric tutar
        uuid cari_id FK
        uuid islem_id FK
    }
    GIDER_KATEGORI {
        uuid id PK
        text ad
    }
    SAYIM {
        uuid id PK
        enum durum "acik | tamamlandi"
    }
    SAYIM_KALEMI {
        uuid id PK
        uuid urun_id FK
        uuid lot_id FK
        numeric sayilan_miktar
    }
    URUN_ESLESTIRME {
        uuid id PK
        uuid tedarikci_id FK
        text okunan_metin
        uuid urun_id FK
        int kullanim_sayisi
    }
    KATEGORI {
        uuid id PK
        text ad
    }
```

> Diyagramı sade tutmak için `cihaz_token` (bildirim) ve `denetim_kaydi` (değişiklik geçmişi) tabloları gösterilmemiştir.

## 5.3 Tablolar

| Tablo | Açıklama |
|---|---|
| `firma` | Lisanslı işletme; eksi stok izni ve kullanıcı limiti ayarları |
| `kullanici` | Supabase Auth kullanıcısını firmaya ve role bağlar |
| `kategori` | Ürün grupları (Süt ürünleri, Kuru gıda…) |
| `urun` | Ürün kartı |
| `urun_barkod` | Ürünün barkodları; çarpan ile koli/adet ayrımı |
| `lot` | Parti ve son kullanma tarihi |
| `cari` | Müşteri ve tedarikçiler |
| `islem` | Satış, alış ve iade fişi; kalemsizse "ürünsüz işlem" |
| `islem_kalemi` | Fişteki ürün satırları |
| `stok_hareket` | Stoğun tek doğruluk kaynağı: alış, satış, iade, fire, sayım, iptal |
| `kasa_hareket` | Tahsilat, ödeme, gider; peşin ödenen kısım işleme bağlıdır |
| `gider_kategori` | Kira, elektrik, yakıt… |
| `sayim`, `sayim_kalemi` | Stok sayımı |
| `urun_eslestirme` | Yapay zeka hafızası: irsaliye yazımı → ürün |
| `denetim_kaydi` | İşlem, kasa ve ürün değişikliklerinin eski/yeni hali |
| `cihaz_token` | Bildirim için cihaz anahtarları |

## 5.4 Görünümler (hesaplanan veriler)

| Görünüm | Ne verir |
|---|---|
| `urun_stok` | Ürün başına anlık stok |
| `lot_stok` | Lot başına kalan miktar |
| `urun_gorunum` | Role göre fiyatları gizlenmiş ürün listesi |
| `cari_bakiye` | Cari başına bakiye (+ alacak / − borç) ve en yakın vade |
| `kasa_durum` | Ödeme yöntemine göre kasa bakiyesi |
| `urun_satis_hizi` | Ürün başına ağırlıklı günlük satış hızı |
| `skt_risk` | Lot başına SKT risk seviyesi ve tahmini fire |
| `siparis_onerisi` | Yakında bitecek ürünler ve önerilen miktar |

## 5.5 İş Kuralı Fonksiyonları (RPC)

| Fonksiyon | Görevi |
|---|---|
| `islem_kaydet(jsonb)` | Satış/alış/iade: fiş + kalemler + stok (FEFO) + kasa + vade, tek transaction |
| `islem_iptal(id, neden)` | İptal: ters stok hareketi, kasa iptali (sadece patron) |
| `fire_kaydet(...)` | Sebepli fire, FEFO ile lottan düşer |
| `sayim_tamamla(id)` | Sayılan − sistem farkı kadar düzeltme hareketi |
| `barkod_bul(barkod)` | Barkoddan ürün ve çarpan |
| `urun_eslestir(metin, tedarikci)` | Yapay zeka: irsaliye satırı için aday ürünler |
| `eslestirme_ogren(metin, urun, tedarikci)` | Yapay zeka: onaylanan eşleştirmeyi hatırla |

## 5.6 Doğrulama

Şema PostgreSQL 17 üzerinde (Supabase `auth` şeması taklit edilerek) aşağıdaki senaryolarla test edilmiştir:

| Senaryo | Sonuç |
|---|---|
| Depocu iki lotla alış yapar | ✅ Stok 30, lotlar SKT'leriyle açıldı |
| Depocu ürün listesinde fiyat görmez | ✅ Fiyat alanları boş |
| Depocu satış yapmaya çalışır | ✅ "Bu işlem için yetkiniz yok" |
| 15 adet satış, lot seçilmeden | ✅ FEFO: eski lottan 10, yeni lottan 5 düştü |
| 600 TL satış, 100 TL kart ile kısmi ödeme | ✅ Kasa (kart) +100, kalan borç 15 gün vadeyle |
| Perakende satışta eksik ödeme | ✅ Engellendi |
| Stoktan fazla satış | ✅ "Yetersiz stok" |
| Ürünsüz 500 TL veresiye + 200 TL tahsilat | ✅ Müşteri bakiyesi 800 TL |
| Koli barkodu okutma | ✅ Çarpan 12 döndü |
| Satış elemanı iptal etmeye çalışır | ✅ Engellendi |
| Patron satışı iptal eder | ✅ Stok geri geldi, bakiye ve kasa düzeldi, denetim kaydı yazıldı |
| Fire ve sayım | ✅ Stok doğru güncellendi |
| OCR metni "GUNLUK SUT 1L" eşleştirme | ✅ "Günlük Süt 1 L" (%71); öğrendikten sonra %100 |
| SKT riski: 3 gün kalan lot, düşük satış hızı | ✅ Yüksek risk, tahmini 1,8 adet fire |
| B firması A firmasının verisini sorgular | ✅ 0 kayıt |
| B firması A firmasına kayıt ekler / doğrudan stok yazar | ✅ RLS ile reddedildi |

## 5.7 Rol Bazlı Gizlilik (5. hafta)

[`20261023000000_rol_bazli_gizlilik.sql`](../supabase/migrations/20261023000000_rol_bazli_gizlilik.sql) ile fiyat gizleme arayüzden veritabanı seviyesine taşındı:

| Önlem | Nasıl |
|---|---|
| Ürün fiyatları | `urun` tablosunda fiyat kolonlarına **kolon bazlı okuma yetkisi** verilmez; fiyatlar yalnızca role göre gizleyen `urun_gorunum` üzerinden okunur |
| İşlemler | `islem` ve `islem_kalemi` RLS kuralları: satış elemanı yalnızca satış/satış iadesi, depocu yalnızca alış/alış iadesi işlemlerini görür |

| Test | Sonuç |
|---|---|
| Satış elemanı `urun` tablosundan alış fiyatı sorgular | ✅ Yetki hatası |
| Satış elemanı yalnızca satış işlemlerini görür | ✅ |
| Depocu ürün listesinde iki fiyatı da göremez | ✅ |
| Depocu yalnızca alış işlemlerini görür, alış yapabilir, yeni ürün ekleyebilir | ✅ |
| Depocu mevcut ürünü değiştiremez | ✅ 0 satır güncellendi |
| Yönetici her şeyi görür ve düzenler | ✅ |

## 5.8 Vade Takibi: FIFO Mahsup (7. hafta)

[`20261103000000_vade_takibi.sql`](../supabase/migrations/20261103000000_vade_takibi.sql) ile ödemeler **en eski borçtan başlanarak** düşülür. Carinin kalan borcu en yeni faturalarının açık kısmından oluşur; vadesi geçmiş açık kısım **geciken tutar**dır.

| Görünüm | Ne verir |
|---|---|
| `cari_fatura_durumu` | Her satış/alış faturasının açık kalan tutarı (peşin ödenen kısım düşülmüş) |
| `cari_bakiye` | Bakiye, açık faturaların en yakın vadesi, `geciken_tutar` |

| Senaryo | Sonuç |
|---|---|
| 100 ₺ (vadesi geçmiş) + 200 ₺ (vadesi gelmemiş), ödeme yok | Geciken 100 ₺ ✅ |
| 50 ₺ tahsilat | Eski faturanın 50 ₺'si açık, geciken 50 ₺ ✅ |
| Toplam 120 ₺ tahsilat | Eski fatura kapandı, geciken 0, en yakın vade ikinci fatura ✅ |
| 300 ₺ satış, 100 ₺ peşin | Faturanın açık kısmı 200 ₺ ✅ |
| Tedarikçiye 500 ₺ borç (vadesi geçmiş), 200 ₺ ödeme | Borcumuz 300 ₺, geciken 300 ₺ ✅ |
| Müşteri borcundan fazla öder | Bakiye eksiye düşer (müşteri alacaklı), geciken 0 ✅ |
| Satış elemanı tahsilat/gider girer, depocu giremez | ✅ |

## 5.9 Raporlar (10. hafta)

[`20261105000000_rapor.sql`](../supabase/migrations/20261105000000_rapor.sql) içindeki `rapor_ozet(baslangic, bitis)` fonksiyonu dönem özetini tek seferde hesaplar. Bu fonksiyonu yalnızca yönetici çağırabilir.

**Kâr hesabı:**
- KDV hariç yapılır.
- Fişteki genel iskonto kalemlere orantılı dağıtılır.
- Maliyet, satılan miktar × ürünün alış fiyatıdır.
- İadeler satıştan düşülür, iptaller hesaba katılmaz.
- Ürünsüz satışlar ayrıca gösterilir.

Elle hesaplanan bir senaryoyla doğrulandı: 14 değerin hepsi kuruşu kuruşuna tuttu, iptal edilen satış rapora girmedi, satış elemanının raporu çağırması engellendi.

**Bildirimler** şu an uygulama içindedir: ana sayfadaki zil, SKT riski, vadesi geçen borç ve tükenmek üzere olan ürünler. Uygulama kapalıyken telefona bildirim (Firebase Cloud Messaging + pg_cron) için Firebase hesabı gerekir; bu adım gelecek çalışmalara bırakıldı.

## 5.10 Bilinen Sınırlamalar

- **Sayım ürün bazındadır.** Sayım farkı partisiz bir düzeltme hareketi olarak yazılır; parti bazında sayım ileride eklenebilir.
- **İade miktarı kontrolü arayüzdedir.** İade penceresi her kalemde en fazla satılan miktar kadar iade alınmasına izin verir; aynı işlemden daha önce yapılmış iadeler henüz düşülmez.
