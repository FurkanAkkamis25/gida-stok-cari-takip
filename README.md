<div align="center">

<img src="app/assets/gorseller/logo.png" width="96" alt="Terazi logosu">

# Terazi: Stok ve Veresiye Defteri

**Gıda İşletmeleri İçin Stok ve Cari Hesap Takip Sistemi**

Market, şarküteri, bakkal, pastane ve gıda toptancıları için **stok, son kullanma tarihi (SKT), veresiye ve kasa** takibini tek, sade bir uygulamada birleştirir.

YMH455 Bitirme Projesi · Fırat Üniversitesi Teknoloji Fakültesi, Yazılım Mühendisliği
Furkan Akkamış (235542002) · Danışman: Prof. Dr. İbrahim Türkoğlu

![Flutter](https://img.shields.io/badge/Flutter-3.38-02569B?logo=flutter)
![Supabase](https://img.shields.io/badge/Supabase-PostgreSQL%2017-3ECF8E?logo=supabase)
![Testler](https://img.shields.io/badge/testler-216%20uygulama%20%2B%20245%20veritaban%C4%B1-success)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20Web-lightgrey)

📄 **[Ara Dönem (Vize) Raporu](docs/Ara_Rapor.pdf)**

</div>

---

## Ekran Görüntüleri

<table>
  <tr>
    <td align="center"><img src="docs/ekranlar/01_ana.png" width="220"><br><sub>Ana sayfa: kasa özeti ve uyarılar</sub></td>
    <td align="center"><img src="docs/ekranlar/02_sepet.png" width="220"><br><sub>Satış: barkod, arama veya listeden</sub></td>
    <td align="center"><img src="docs/ekranlar/03_odeme.png" width="220"><br><sub>Ödeme: nakit, kart, havale, veresiye</sub></td>
    <td align="center"><img src="docs/ekranlar/05_cari.png" width="220"><br><sub>Müşteri kartı ve hareketler</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/ekranlar/07_irsaliye.png" width="220"><br><sub>İrsaliyeden mal kabul (OCR)</sub></td>
    <td align="center"><img src="docs/ekranlar/08_skt.png" width="220"><br><sub>SKT risk tahmini ve sipariş önerisi</sub></td>
    <td align="center"><img src="docs/ekranlar/09_rapor.png" width="220"><br><sub>Rapor merkezi</sub></td>
    <td align="center"><img src="docs/ekranlar/10_kdv.png" width="220"><br><sub>KDV özeti</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/ekranlar/12_rehber2.png" width="220"><br><sub>İlk açılış rehberi</sub></td>
    <td align="center"><img src="docs/ekranlar/13_kurulum.png" width="220"><br><sub>İlk kurulum ve Excel aktarımı</sub></td>
    <td align="center"><img src="docs/ekranlar/14_personel.png" width="220"><br><sub>Personel ve maaş</sub></td>
    <td align="center"><img src="docs/ekranlar/15_koyu.png" width="220"><br><sub>Koyu görünüm</sub></td>
  </tr>
</table>

**Web paneli:** aynı kod tabanından derlenir, geniş ekranda yan menü ve tablolarla çalışır.

<img src="docs/ekranlar/20_pano.png" width="49%"> <img src="docs/ekranlar/21_rapor.png" width="49%">

## Özellikler

| | |
|---|---|
| 🧾 **Tek işlem, üç güncelleme** | Satış; stoğu, müşteri borcunu ve kasayı tek veritabanı işleminde birlikte günceller. Bağlantı koparsa satış iki kez yazılmaz. |
| 🥛 **Gıdaya özel** | Parti (lot) ve SKT takibi, FEFO ile otomatik parti seçimi, sebepli fire, sayım, iade ve iptal. |
| 🤖 **Yapay zeka desteği** | Telefonda çalışan OCR ile irsaliye fotoğrafından mal kabul; düzeltmelerden öğrenen ürün eşleştirme; satış hızına göre SKT risk tahmini ve sipariş önerisi. |
| 📒 **Veresiye ve kasa** | Müşteri/tedarikçi bakiyeleri, vade takibi (FIFO mahsup), WhatsApp ile borç hatırlatma, PDF ekstre. |
| 📊 **Raporlar** | Kâr, KDV özeti, nakit akışı, stok değeri, borç/alacak, personel; takvimden tarih aralığı ve PDF çıktısı. |
| 🧁 **Üretim yapan işletmeler** | Reçete gerektirmeden malzeme çıkışı; pastane ve fırınlar için kullanılan malzeme kâra yansır. |
| 🚀 **Kolay başlangıç** | Mevcut işletmeler için ilk kurulum: Excel/CSV aktarımı, açılış stoğu, bakiye ve kasa. İlk açılışta oklarla anlatan rehber. |
| 👥 **Çok kullanıcılı ve güvenli** | Patron, satış elemanı, depocu ve işletmenin tanımladığı özel roller; firmalar veritabanı seviyesinde (RLS) ayrılır. |
| ↩️ **Her hata geri alınabilir** | Fire, sayım, iptal, kasa ve aktarım işlemleri "Geri al" ile düzeltilebilir. Kayıtlar silinmez, ters kayıtla düzeltilir. |
| 🌙 **Kullanım kolaylığı** | Koyu görünüm, sıralama, gizlenebilir uyarılar, internet yokken anlaşılır hata ekranı. |

## Mimari

```
┌───────────────────────────┐    HTTPS     ┌────────────────────────────┐
│ Flutter (Android + Web)   │ ───────────► │ Supabase                   │
│  Arayüz, form denetimi    │              │  Kimlik doğrulama (JWT)    │
│  ML Kit: OCR, barkod      │              │  REST / RPC, Edge Function │
└───────────────────────────┘              └─────────────┬──────────────┘
                                                         │
                                           ┌─────────────▼──────────────┐
                                           │ PostgreSQL 17              │
                                           │  Satır bazlı güvenlik (RLS)│
                                           │  İş kuralları (RPC)        │
                                           │  pg_trgm eşleştirme        │
                                           └────────────────────────────┘
```

İş kuralları istemcide değil veritabanındadır: stok eksiye düşemez, iki çalışan aynı ürünü aynı anda satsa bile tutarsızlık oluşmaz ve web paneli de aynı kurallardan geçer.

| Katman | Teknoloji |
|---|---|
| Mobil ve web | Flutter 3.38, Riverpod 3, go_router |
| Arka uç | Supabase: PostgreSQL 17, Auth, RLS, RPC, Edge Functions |
| Yapay zeka | Google ML Kit (metin tanıma, barkod), PostgreSQL pg_trgm |
| Belgeler | pdf / printing (rapor ve ekstre), Excel okuma/yazma |
| Test | flutter_test, Docker üzerinde PostgreSQL testleri |

## Testler

| Grup | Kontrol | Sonuç |
|---|---:|---|
| Uygulama testleri (birim ve bileşen) | 216 | ✅ |
| Veritabanı: güvenlik, iade, tutarlılık, ilk kurulum, üretim, roller, geri alma | 245 | ✅ |
| Eş zamanlılık: 10 stoklu ürüne 30 eş zamanlı satış | 1 | ✅ (stok eksiye düşmedi) |

```bash
cd app && flutter test                 # uygulama testleri
bash supabase/tests/calistir.sh        # veritabanı testleri (Docker gerekir)
```

## Dokümanlar

| | |
|---|---|
| 📄 [Ara Dönem (Vize) Raporu](docs/Ara_Rapor.pdf) | Projenin tamamının özeti, tasarım, gerçekleştirme ve test sonuçları |
| [Proje önerisi ve benzer uygulamalar](docs/01-proje-onerisi.md) | Hafta 1 |
| [Gereksinim analizi (SRS)](docs/02-gereksinim-analizi.md) | Hafta 2 |
| [12 haftalık iş planı](docs/03-is-plani.md) | |
| [Sistem mimarisi ve yapay zeka tasarımı](docs/04-sistem-mimarisi.md) | Hafta 3 |
| [Veritabanı tasarımı ve ER diyagramı](docs/05-veritabani-tasarimi.md) | Hafta 3 |
| [Ekran taslakları (wireframe)](docs/wireframes/index.html) | Hafta 4 (tarayıcıda açın) |
| [Excel aktarım şablonları](docs/sablonlar/) | İlk kurulum için |
| [Örnek irsaliye](docs/ornek-irsaliye.pdf) | OCR denemesi için |

## Proje Yapısı

```
├── app/                       Flutter uygulaması (Android + web)
│   ├── lib/core/              Tema, yönlendirme, tercihler, biçimlendirme
│   ├── lib/shared/            Ortak bileşenler (iskelet, yan menü, geri al)
│   ├── lib/features/          Özellik bazında ekranlar (satış, cari, stok, irsaliye, rapor, ...)
│   └── test/                  Uygulama testleri
├── supabase/
│   ├── migrations/            Veritabanı şeması ve iş kuralları (SQL)
│   ├── functions/             Edge Function (çalışan yönetimi)
│   ├── tests/                 Veritabanı testleri
│   ├── seed/                  Demo veriler
│   └── scripts/               Yeni firma, yedek alma, şema sıfırlama
└── docs/                      Rapor, dokümanlar, şablonlar, ekran görüntüleri
```

## Kurulum

### Veritabanı

1. [supabase.com](https://supabase.com)'da ücretsiz bir proje oluşturun.
2. **SQL Editor**'de sırasıyla çalıştırın:
   - `supabase/migrations/` altındaki dosyalar, tarih sırasıyla
   - `supabase/seed/demo_veri.sql` (isteğe bağlı demo veriler)
3. Yeni işletme için **Authentication → Users**'dan kullanıcı oluşturup `supabase/scripts/yeni_firma.sql` ile firmaya bağlayın.

### Uygulama

```bash
cd app
flutter pub get
flutter test                                         # testler
flutter run --dart-define-from-file=env.json         # USB ile bağlı Android telefonda
flutter build web --dart-define-from-file=env.json   # web panelini derle
python3 tool/onizleme.py                             # http://localhost:8766
```

`app/env.example.json` dosyasını `app/env.json` olarak kopyalayıp Supabase proje adresini ve **publishable** anahtarı yazın.
`env.json` git'e eklenmez. Anahtar verilmezse uygulama demo verilerle açılır.

---

<sub>Ekran görüntülerindeki veriler örnektir.</sub>
