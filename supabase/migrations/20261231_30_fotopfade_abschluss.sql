-- Migration 30: Fotopfade, Abschluss (Migration _29, Plan docs/plan-fotopfade.md)
--
-- Reihenfolge:
--   1. Diese Migration ausführen: ab jetzt nur noch Zufallsnamen ohne Ordner (Hochladen und photo_ok).
--      Sie bricht ab, falls noch ein benutztes Foto in einem Ordner liegt oder ein Verweis auf eine fehlende
--      Datei zeigt; dann erst move-photos aufrufen bzw. den Verweis von Hand klären.
--   2. Edge Function move-photos im Dashboard löschen.
-- photo_key und my_photo_key() bleiben vorerst (my_profile() liefert photo_key; Konto löschen nutzt den Ordner
-- noch für alte, unbenutzte Fotos, bis das Aufräumen sie entfernt).

do $$
begin
  if exists (select 1 from storage.objects
             where bucket_id = 'photos' and position('/' in name) > 0 and public.photo_in_use(name)) then
    raise exception 'Noch benutzte Fotos im Ordner: erst move-photos aufrufen';
  end if;
  if exists (select 1 from public.photo_moves where done_at is null) then
    raise exception 'Verschieben nicht abgeschlossen: move-photos erneut aufrufen';
  end if;
  if exists (
    select 1 from (
      select photo_path p from public.reports union all
      select before_photo_path from public.cleanups union all
      select after_photo_path from public.cleanups union all
      select photo_path from public.report_additions union all
      select photo_path from public.cleanup_disputes) x
    where x.p is not null
      and not exists (select 1 from storage.objects o where o.bucket_id = 'photos' and o.name = x.p)
      and position('/' in x.p) > 0
      -- nur Ordner noch bestehender Konten (Wettlauf beim Verschieben); Reste gelöschter Konten sind bekannt
      and exists (select 1 from public.profiles pr where pr.photo_key::text = split_part(x.p, '/', 1))) then
    raise exception 'Verweis auf ein Ordnerfoto ohne Datei: von Hand prüfen';
  end if;
end;
$$;

drop policy "Eigene Fotos hochladen" on storage.objects;
create policy "Eigene Fotos hochladen" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'photos'
    and name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg$'
  );

create or replace function public.photo_ok(p text, p_user uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  if p is null or p_user is null or position('/' in p) > 0 then
    return false;
  end if;
  perform pg_advisory_xact_lock(hashtext('photo:' || p));
  return exists (select 1 from storage.objects o
                 where o.bucket_id = 'photos' and o.name = p and o.owner_id = p_user::text)
     and not public.photo_in_use(p);
end;
$$;

-- Aufräumen wieder ohne photo_moves
create or replace function public.orphan_photos(p_limit integer)
returns setof text
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Neue Text- oder JSON-Spalte, die nach Foto klingt? Erst hier ergänzen, bis dahin nichts löschen.
  if (select array_agg(c.relname || '.' || a.attname order by (c.relname || '.' || a.attname) collate "C")
      from pg_attribute a join pg_class c on c.oid = a.attrelid
      where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and a.attnum > 0 and not a.attisdropped
        and a.attname ~* '(photo|foto|image|img|bild|picture)'
        and a.atttypid in ('text'::regtype, 'varchar'::regtype, 'json'::regtype, 'jsonb'::regtype, 'text[]'::regtype, 'varchar[]'::regtype))
     is distinct from array['cleanup_disputes.photo_path', 'cleanups.after_photo_path', 'cleanups.before_photo_path',
                            'report_additions.photo_path', 'reports.photo_path'] then
    raise exception 'unknown_photo_column';
  end if;
  return query
    select o.name::text
    from storage.objects o
    where o.bucket_id = 'photos' and o.created_at < now() - interval '3 days'
      and not exists (select 1 from reports r where r.photo_path = o.name)
      and not exists (select 1 from cleanups c where c.before_photo_path = o.name)
      and not exists (select 1 from cleanups c where c.after_photo_path = o.name)
      and not exists (select 1 from report_additions a where a.photo_path = o.name)
      and not exists (select 1 from cleanup_disputes d where d.photo_path = o.name)
    order by random()   -- damit Dateien, die sich nicht löschen lassen, nicht jede Nacht die Plätze belegen
    limit p_limit;
end;
$$;

drop function public.photo_move_start();
drop function public.photo_move_done(text, text);
drop table public.photo_moves;
