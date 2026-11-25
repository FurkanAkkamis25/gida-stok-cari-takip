#!/bin/bash
# Şifreli yedeği BOŞ bir veritabanına (yeni Supabase projesi) yükler.
# Kullanım: DB_URL=... YEDEK_SIFRE=... bash supabase/scripts/yedek_geri_yukle.sh <yedek-dosyasi>
set -euo pipefail
: "${DB_URL:?DB_URL gerekli}" "${YEDEK_SIFRE:?YEDEK_SIFRE gerekli}" "${1:?Yedek dosyası gerekli}"
export DB_URL YEDEK_SIFRE

psql_cal() { docker run --rm -i --network "${DOCKER_AGI:-host}" -e DB_URL postgres:17 sh -c "psql \"\$DB_URL\" $1"; }

# Canlı veritabanının üzerine yazılmasın
dolu=$(echo "select to_regclass('public.firma') is not null" | psql_cal '-t -A')
if [ "$dolu" = "t" ]; then
  echo 'Hedef veritabanı boş değil, geri yükleme iptal edildi.'
  exit 1
fi

openssl enc -d -aes-256-cbc -pbkdf2 -pass env:YEDEK_SIFRE -in "$1" | gunzip | psql_cal '-q -v ON_ERROR_STOP=1 --single-transaction' >/dev/null
echo 'Geri yükleme tamamlandı.'
