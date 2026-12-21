#!/bin/bash
# Bilgileri tek tek sorup canlı veritabanının şifreli yedeğini masaüstüne alır.
# Kullanım: bash supabase/scripts/yedek_sor.sh   (Docker açık olmalı)
set -euo pipefail
cd "$(dirname "$0")/../.."

read -r -p "1) Session pooler adresi (postgresql:// ile başlar): " adres
adres="$(printf '%s' "$adres" | tr -d '[:space:]"')"
case "$adres" in
  postgresql://*@*|postgres://*@*) ;;
  *) echo "Bu bir bağlantı adresi değil. postgresql:// ile başlayan satırın tamamını kopyalayın."; exit 1 ;;
esac
read -rs -p "2) Veritabanı şifresi (görünmez): " sifre; echo
[ -n "$sifre" ] || { echo "Şifre boş olamaz."; exit 1; }
read -rs -p "3) Yedek parolası (kendiniz belirleyin, görünmez): " YEDEK_SIFRE; echo
read -rs -p "   Yedek parolası tekrar: " tekrar; echo
[ -n "$YEDEK_SIFRE" ] && [ "$YEDEK_SIFRE" = "$tekrar" ] || { echo "Parolalar aynı değil veya boş."; exit 1; }

# Adresteki parola yeri ([YOUR-PASSWORD] ya da yazılmış şifre) sorulan şifreyle değişir;
# şifredeki @ # : / gibi karakterler adresi bozmasın diye kodlanır
DB_URL="$(ADRES="$adres" SIFRE="$sifre" python3 -I -c '
import os, urllib.parse as u
sema, kalan = os.environ["ADRES"].split("://", 1)
kimlik, sunucu = kalan.rsplit("@", 1)
print(f"{sema}://{kimlik.split(chr(58), 1)[0]}:{u.quote(os.environ["SIFRE"], safe="")}@{sunucu}")')"
export DB_URL YEDEK_SIFRE
bash supabase/scripts/yedek_al.sh "$HOME/Desktop/terazi-yedek.sql.gz.enc"
