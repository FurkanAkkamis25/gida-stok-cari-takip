#!/bin/bash
# Yedek al -> boş veritabanına geri yükle -> veriyi ve güvenliği karşılaştır.
# Kullanım: bash supabase/tests/yedek_testi.sh   (Docker açık olmalı)
set -u
cd "$(dirname "$0")/../.."
AG=yedek_ag_$$ KAYNAK=yedek_kaynak_$$ HEDEF=yedek_hedef_$$
D=$(mktemp -d)
docker network create "$AG" >/dev/null
trap 'docker rm -f "$KAYNAK" "$HEDEF" >/dev/null; docker network rm "$AG" >/dev/null; rm -rf "$D"' EXIT
for k in "$KAYNAK" "$HEDEF"; do
  docker run -d --name "$k" --network "$AG" -e POSTGRES_PASSWORD=x postgres:17 >/dev/null
  until docker exec "$k" pg_isready -U postgres -q 2>/dev/null; do sleep 1; done
done; sleep 2
S() { docker exec -i "$KAYNAK" psql -q -U postgres "$@"; }
H() { docker exec -i "$HEDEF" psql -q -U postgres "$@"; }

S -v ON_ERROR_STOP=1 < supabase/tests/00_supabase_taklidi.sql
for f in supabase/migrations/*.sql; do S -v ON_ERROR_STOP=1 < "$f" >/dev/null || { echo "GOC HATASI: $f"; exit 1; }; done
S -v ON_ERROR_STOP=1 >/dev/null <<'SQL'
insert into auth.users values ('00000000-0000-0000-0000-0000000000d1');
insert into firma (id, ad) values ('d0000000-0000-0000-0000-000000000000','Yedek Firma');
insert into kullanici values ('00000000-0000-0000-0000-0000000000d1','d0000000-0000-0000-0000-000000000000','Patron','patron');
insert into urun (id, firma_id, ad, alis_fiyati, satis_fiyati, skt_takibi) values ('d1000000-0000-0000-0000-000000000000','d0000000-0000-0000-0000-000000000000','Süt Çğş',5,10,true);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d1'; set role authenticated;
select islem_kaydet('{"tip":"alis","odenen_tutar":50,"kalemler":[{"urun_id":"d1000000-0000-0000-0000-000000000000","miktar":10,"birim_fiyat":5,"skt":"2030-01-01"}]}');
select islem_kaydet('{"tip":"satis","odenen_tutar":30,"kalemler":[{"urun_id":"d1000000-0000-0000-0000-000000000000","miktar":3}]}');
SQL

# Hedef: yeni açılmış Supabase projesi gibi, yalnızca auth ve roller var
H -v ON_ERROR_STOP=1 < supabase/tests/00_supabase_taklidi.sql

export DOCKER_AGI=$AG YEDEK_SIFRE=test-sifresi
DB_URL="postgres://postgres:x@$KAYNAK/postgres" bash supabase/scripts/yedek_al.sh "$D/yedek" || { echo "SONUC: YEDEK ALINAMADI"; exit 1; }

A=0
sonuc() { if [ "$2" = "0" ]; then echo "TAMAM  $1"; else echo "ACIK   $1"; A=$((A+1)); fi; }

YEDEK_SIFRE=yanlis DB_URL="postgres://postgres:x@$HEDEF/postgres" bash supabase/scripts/yedek_geri_yukle.sh "$D/yedek" >/dev/null 2>&1
[ "$(echo "select to_regclass('public.firma') is null" | H -t -A)" = "t" ]; sonuc "Yanlış şifreyle yedek açılmıyor, hedef boş kalıyor" $?

DB_URL="postgres://postgres:x@$HEDEF/postgres" bash supabase/scripts/yedek_geri_yukle.sh "$D/yedek" || { echo "SONUC: GERI YUKLENEMEDI"; exit 1; }

SAY="select string_agg(t || '=' || n, ' ' order by t) from (select 'auth' t, count(*) n from auth.users union all select 'firma', count(*) from firma union all select 'kullanici', count(*) from kullanici union all select 'urun', count(*) from urun union all select 'islem', count(*) from islem union all select 'kalem', count(*) from islem_kalemi union all select 'stok', count(*) from stok_hareket union all select 'kasa', count(*) from kasa_hareket union all select 'lot', count(*) from lot) x"
K1=$(echo "$SAY" | S -t -A); K2=$(echo "$SAY" | H -t -A)
echo "kaynak: $K1"; echo "hedef : $K2"
[ "$K1" = "$K2" ]; sonuc "Satır sayıları aynı" $?

N="select coalesce(sum(miktar),0)::numeric(12,2) || '/' || (select ad from urun limit 1) from stok_hareket"
[ "$(echo "$N" | S -t -A)" = "$(echo "$N" | H -t -A)" ]; sonuc "Stok toplamı ve Türkçe karakterler aynı" $?

G="select (select count(*) from pg_policies where schemaname='public') || '/' || (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relrowsecurity) || '/' || (select count(*) from pg_trigger where not tgisinternal) || '/' || (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public') || '/' || (select count(*) from information_schema.role_table_grants where table_schema='public' and grantee in ('anon','authenticated'))"
G1=$(echo "$G" | S -t -A); G2=$(echo "$G" | H -t -A)
echo "güvenlik (kural/RLS/tetikleyici/fonksiyon/yetki): $G1 -> $G2"
[ "$G1" = "$G2" ]; sonuc "Güvenlik kuralları, tetikleyiciler ve yetkiler aynı" $?

# Geri yüklenen sistem çalışıyor mu: satış yapılabilmeli, stok düşmeli, başka firmayı görmemeli
C=$(H -t -A 2>&1 <<'SQL'
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d1'; set role authenticated;
select islem_kaydet('{"tip":"satis","odenen_tutar":10,"kalemler":[{"urun_id":"d1000000-0000-0000-0000-000000000000","miktar":1}]}') is not null;
select stok::numeric(12,2) from urun_gorunum;
SQL
)
echo "$C" | grep -q "6.00"; sonuc "Geri yüklenen veritabanında satış çalışıyor (stok 7 -> 6)" $?

DB_URL="postgres://postgres:x@$HEDEF/postgres" bash supabase/scripts/yedek_geri_yukle.sh "$D/yedek" >/dev/null 2>&1
[ "$(echo "select count(*) from islem" | H -t -A)" = "3" ]; sonuc "Dolu veritabanının üzerine yazılmıyor" $?

[ "$A" -eq 0 ] && echo "SONUC: YEDEK TESTI GECTI" || { echo "SONUC: $A SORUN VAR"; exit 1; }
