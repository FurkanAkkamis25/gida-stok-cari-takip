#!/bin/bash
# Tüm göçleri geçici bir PostgreSQL'e kurar; güvenlik, iade ve eş zamanlılık testlerini çalıştırır.
# Kullanım: bash supabase/tests/calistir.sh   (Docker açık olmalı)
set -u
cd "$(dirname "$0")/../.."
K=stok_test_$$
docker run -d --name "$K" -e POSTGRES_PASSWORD=x postgres:17 >/dev/null
trap 'docker rm -f "$K" >/dev/null' EXIT
until docker exec "$K" pg_isready -U postgres -q 2>/dev/null; do sleep 1; done; sleep 2
P() { docker exec -i "$K" psql -q -U postgres "$@"; }
P -v ON_ERROR_STOP=1 < supabase/tests/00_supabase_taklidi.sql
for f in supabase/migrations/*.sql; do P -1 -v ON_ERROR_STOP=1 < "$f" >/dev/null || { echo "GOC HATASI: $f"; exit 1; }; done

echo "##### Güvenlik"
G=$(P < supabase/tests/10_guvenlik.sql 2>&1 | grep -E "ACIK|ENGELLENDI|TAMAM|ERROR")
echo "$G" | cut -c1-90
A=$(echo "$G" | grep -cE "^ACIK|ERROR")

echo "##### İade"
I=$(P < supabase/tests/20_iade.sql 2>&1)
echo "$I" | grep -E "TAMAM|ACIK|ENGELLENDI|ERROR" | cut -c1-100
A=$((A + $(echo "$I" | grep -c "ERROR")))
A=$((A + $(echo "$I" | grep -c "ACIK")))

echo "##### Gözden geçirme"
Z=$(P < supabase/tests/30_gozden_gecirme.sql 2>&1)
echo "$Z" | grep -E "TAMAM|ACIK|ENGELLENDI|ERROR" | cut -c1-110
A=$((A + $(echo "$Z" | grep -c "ERROR")))
A=$((A + $(echo "$Z" | grep -c "ACIK")))

echo "##### İlk kurulum"
Y=$(P < supabase/tests/40_ilk_kurulum.sql 2>&1)
echo "$Y" | grep -E "TAMAM|ACIK|ENGELLENDI|ERROR" | cut -c1-110
A=$((A + $(echo "$Y" | grep -c "ERROR")))
A=$((A + $(echo "$Y" | grep -c "ACIK")))

echo "##### Üretim"
X=$(P < supabase/tests/50_uretim.sql 2>&1)
echo "$X" | grep -E "TAMAM|ACIK|ENGELLENDI|ERROR" | cut -c1-110
A=$((A + $(echo "$X" | grep -c "ERROR")))
A=$((A + $(echo "$X" | grep -c "ACIK")))

echo "##### Özel roller"
W=$(P < supabase/tests/60_roller.sql 2>&1)
echo "$W" | grep -E "TAMAM|ACIK|ENGELLENDI|ERROR" | cut -c1-110
A=$((A + $(echo "$W" | grep -c "ERROR")))
A=$((A + $(echo "$W" | grep -c "ACIK")))

echo "##### Rapor, personel, geri alma"
V=$(P < supabase/tests/70_rapor_geri_al.sql 2>&1)
echo "$V" | grep -E "TAMAM|ACIK|ENGELLENDI|ERROR" | cut -c1-110
A=$((A + $(echo "$V" | grep -c "ERROR")))
A=$((A + $(echo "$V" | grep -c "ACIK")))

echo "##### Eş zamanlılık: stokta 10 adet varken 30 kişi aynı anda 1'er adet satıyor"
P -v ON_ERROR_STOP=1 >/dev/null <<'SQL'
insert into auth.users values ('00000000-0000-0000-0000-0000000000d1');
insert into firma (id, ad) values ('d0000000-0000-0000-0000-000000000000','D');
insert into kullanici values ('00000000-0000-0000-0000-0000000000d1','d0000000-0000-0000-0000-000000000000','P','patron');
insert into urun (id, firma_id, ad, satis_fiyati, skt_takibi) values ('d1000000-0000-0000-0000-000000000000','d0000000-0000-0000-0000-000000000000','Süt',10,true);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d1'; set role authenticated;
select islem_kaydet('{"tip":"alis","odenen_tutar":50,"kalemler":[{"urun_id":"d1000000-0000-0000-0000-000000000000","miktar":10,"birim_fiyat":5,"skt":"2030-01-01"}]}');
SQL
for i in $(seq 1 30); do
  (echo "set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d1'; set role authenticated; select islem_kaydet('{\"tip\":\"satis\",\"odenen_tutar\":10,\"kalemler\":[{\"urun_id\":\"d1000000-0000-0000-0000-000000000000\",\"miktar\":1}]}');" | P >/dev/null 2>&1) &
done
wait
S=$(echo "select count(*) from islem i join firma f on f.id=i.firma_id where f.ad='D' and i.tip='satis'; select sum(miktar) from stok_hareket h join firma f on f.id=h.firma_id where f.ad='D'; select min(k) from (select sum(miktar) k from stok_hareket h join firma f on f.id=h.firma_id where f.ad='D' group by lot_id) x;" | P -t -A | tr '\n' ' ')
echo "başarılı satış / kalan stok / en düşük parti: $S"
[ "$(echo "$S" | awk '{print $1}')" = "10" ] && [ "$(echo "$S" | awk '{print $2+0}')" = "0" ] && echo "ENGELLENDI  fazla satış yok" || { echo "ACIK        fazla satış oldu"; A=$((A+1)); }

echo "#####"
[ "$A" -eq 0 ] && echo "SONUC: TUM TESTLER GECTI" || { echo "SONUC: $A ACIK VAR"; exit 1; }
