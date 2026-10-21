# Gıda İşletmeleri İçin Stok ve Cari Hesap Takip Sistemi

Gıda işletmelerinin **stok, son kullanma tarihi (SKT), veresiye (cari hesap) ve kasa** takibini tek, sade bir mobil uygulamada birleştiren sistem.

> YMH455 Bitirme Projesi — Furkan Akkamış (235542002)

## Öne Çıkanlar

- **Tek işlem, üç güncelleme:** Satış kaydı stoğu, müşteri borcunu ve kasayı birlikte günceller
- **Gıdaya özel:** Parti (lot) ve SKT takibi, FEFO ile otomatik çıkış, sebepli fire kaydı
- **Yapay zeka desteği:** İrsaliye fotoğrafından alış kaydı (öğrenen eşleştirme) ve SKT risk tahmini
- **Esnek giriş:** Barkod, arama, listeden seçme veya sadece tutar; barkod hiçbir zaman zorunlu değil
- **Çok kullanıcılı ve güvenli:** Patron, satış elemanı ve depocu rolleri; firmalar veritabanı seviyesinde ayrılır
- **Sıfır işletme maliyeti:** Supabase ücretsiz katmanı + cihaz üzerinde çalışan yapay zeka

## Teknolojiler

| Katman | Teknoloji |
|---|---|
| Mobil | Flutter (Android, ileride iOS) |
| Backend | Supabase — PostgreSQL, Auth, RLS, RPC |
| Yapay zeka | Google ML Kit (OCR, barkod), PostgreSQL pg_trgm |
| Bildirim | Firebase Cloud Messaging, pg_cron |

## Dokümanlar

| Hafta | Doküman |
|---|---|
| 1 | [Proje önerisi ve benzer uygulama analizi](docs/01-proje-onerisi.md) |
| 2 | [Gereksinim analizi (SRS), Use-Case diyagramı, kullanım senaryoları](docs/02-gereksinim-analizi.md) |
| — | [12 haftalık iş planı](docs/03-is-plani.md) |
| 3 | [Sistem mimarisi ve yapay zeka tasarımı](docs/04-sistem-mimarisi.md) |
| 3 | [Veritabanı tasarımı ve ER diyagramı](docs/05-veritabani-tasarimi.md) |

## Proje Yapısı

```
├── docs/                    Proje dokümanları ve diyagramlar
├── supabase/
│   ├── migrations/          Veritabanı şeması (SQL)
│   └── seed/                Demo veriler
└── app/                     Flutter uygulaması (4. haftada eklenecek)
```

## Veritabanını Kurma

1. [supabase.com](https://supabase.com)'da ücretsiz bir proje oluşturun.
2. **SQL Editor**'de sırasıyla çalıştırın:
   - `supabase/migrations/20261021000000_ilk_sema.sql`
   - `supabase/seed/demo_veri.sql` (isteğe bağlı demo veriler)
3. **Authentication → Users**'dan bir kullanıcı oluşturun ve `kullanici` tablosuna firmasıyla ve rolüyle ekleyin (seed dosyasının sonundaki örneğe bakın).
