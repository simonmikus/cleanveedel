-- Clean Veedel – Konto selbst löschen (Entscheidung Simon, 16.12.2026)
--
-- Ablauf (Edge Function "delete-account", nur mit dem Schlüssel des Servers):
--   1. public.account_delete_prepare(uid): sucht alle Fotos des Kontos und löst die Verweise darauf,
--      die nach der Löschung des Kontos stehen blieben (Meldefoto, Ergänzungsfoto). Gibt die Dateinamen zurück.
--   2. Die Edge Function löscht diese Dateien über die Storage-API (direktes Löschen per SQL lässt Supabase nicht zu).
--   3. Die Edge Function löscht das Konto (auth.admin.deleteUser). Den Rest erledigen die vorhandenen Fremdschlüssel:
--      profiles (cascade) → cleanups, flags, Reservierungen, Team-Teilnahmen, Paare, Summen (cascade);
--      reports.reporter_id, report_additions.user_id, cleanup_disputes.user_id, team_routes.host_id (set null);
--      laufende Team-Routen des Hosts schließt der Trigger profile_team_route_settle vorher ab.
--
-- Entscheidung A (Simon, 16.12.2026): Alle Fotos des Kontos werden gelöscht, auch das Meldefoto einer noch offenen
-- Stelle. Die Stelle bleibt auf der Karte, gilt dann als Meldung ohne Foto (Abhaken mit eigenem Vorher-Nachher-Foto).
-- Abgehakte Stellen anderer Konten, deren Vorher-Foto das gelöschte Meldefoto war, behalten ihren Eintrag
-- (before_photo_path darf bei 'nachher' nicht leer sein); Punkte bleiben, die Seite blendet das fehlende Bild aus.
-- Nur lesend auf storage.objects; schreibt nur reports.photo_path und report_additions.photo_path.
-- Ergänzungen, die nur aus einem Foto des Kontos bestehen, werden gelöscht (sonst verstieße „Foto leer“ gegen die
-- Prüfregel der Tabelle, und das Konto ließe sich nie löschen; Fund der unabhängigen Prüfung, 16.12.2026).

create function public.account_delete_prepare(p_user uuid)
returns text[]
language plpgsql
security definer
set search_path = public
as $$
declare
  v_key   text;
  v_files text[];
begin
  if p_user is null then
    raise exception 'invalid';
  end if;
  select photo_key::text into v_key from public.profiles where id = p_user;

  -- Alle Fotos des Kontos: selbst hochgeladen (owner_id) oder im eigenen Ordner (photo_key)
  select coalesce(array_agg(o.name order by o.name), '{}') into v_files
  from storage.objects o
  where o.bucket_id = 'photos'
    and (o.owner_id = p_user::text or (v_key is not null and split_part(o.name, '/', 1) = v_key));

  if cardinality(v_files) > 0 then
    update public.reports set photo_path = null where photo_path = any (v_files);
    delete from public.report_additions
    where photo_path = any (v_files) and cardinality(categories) = 0 and note is null;
    update public.report_additions set photo_path = null where photo_path = any (v_files);
  end if;
  return v_files;
end;
$$;

revoke all on function public.account_delete_prepare(uuid) from public, anon, authenticated;
grant execute on function public.account_delete_prepare(uuid) to service_role;
