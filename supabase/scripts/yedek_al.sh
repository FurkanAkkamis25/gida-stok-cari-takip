#!/bin/bash
# Veritabanının şifreli yedeğini alır: giriş hesapları (auth) + tüm işletme verisi (public).
# Kullanım: DB_URL=... YEDEK_SIFRE=... bash supabase/scripts/yedek_al.sh <cikti-dosyasi>
# DOCKER_AGI: pg_dump kapsayıcısının ağı (varsayılan: host). Yalnızca Docker gerekir.
set -euo pipefail
: "${DB_URL:?DB_URL gerekli}" "${YEDEK_SIFRE:?YEDEK_SIFRE gerekli}" "${1:?Çıktı dosyası gerekli}"

dok() { docker run --rm -i --network "${DOCKER_AGI:-host}" -e DB_URL postgres:17 sh -c "$1"; }
export DB_URL

{
  # Eklentiler şema yedeğine girmez, geri yüklerken baştan kurulur
  echo 'create extension if not exists pg_trgm;'
  # Kullanıcılar önce: kullanici tablosu auth.users'a bağlı
  dok 'pg_dump "$DB_URL" --data-only --no-owner --table=auth.users --table=auth.identities'
  # public şeması yeni projede zaten var; yeniden oluşturulursa geri yükleme hata verir
  dok 'pg_dump "$DB_URL" --schema=public --no-owner' | sed '/^CREATE SCHEMA public;$/d'
} | gzip -9 | openssl enc -aes-256-cbc -pbkdf2 -salt -pass env:YEDEK_SIFRE -out "$1"

# Dosya gerçekten açılabiliyor ve tabloları içeriyor mu?
openssl enc -d -aes-256-cbc -pbkdf2 -pass env:YEDEK_SIFRE -in "$1" | gunzip | grep -c 'CREATE TABLE public.kullanici' >/dev/null \
  || { echo 'Yedek doğrulanamadı'; exit 1; }
echo "Yedek hazır: $1 ($(wc -c < "$1" | tr -d ' ') bayt)"
