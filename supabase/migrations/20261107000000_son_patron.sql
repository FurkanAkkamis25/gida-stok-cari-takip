-- =====================================================================
-- Çalışan yönetimi (11. hafta)
-- Firmada her zaman en az bir aktif patron kalmalı; aksi halde kimse
-- çalışanları yönetemez ve firma kilitlenir.
-- =====================================================================
create function son_patron_kontrol() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.rol = 'patron' and old.aktif
     and (tg_op = 'DELETE' or new.rol <> 'patron' or not new.aktif or new.firma_id <> old.firma_id)
     and not exists (
       select 1 from kullanici
       where firma_id = old.firma_id and rol = 'patron' and aktif and id <> old.id
     ) then
    raise exception 'İşletmede en az bir aktif yönetici kalmalı';
  end if;
  return coalesce(new, old);
end $$;

create trigger son_patron before update or delete on kullanici
  for each row execute function son_patron_kontrol();

revoke execute on function son_patron_kontrol() from public, anon, authenticated;
