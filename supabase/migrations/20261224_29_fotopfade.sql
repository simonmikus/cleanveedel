-- Migration 29: Fotopfade ohne festes Pseudonym (Punkt 17, Plan docs/plan-fotopfade.md, Entscheidung Simon 24.12.2026)
--
-- Bisher lag jedes Foto unter <photo_key>/<zufall>.jpg. photo_key gehört fest zu einem Konto, die Pfade sind
-- öffentlich lesbar: Alle Fotos eines Kontos ließen sich über den Ordner verknüpfen (Orte, Uhrzeiten).
-- Neu heißt jedes Foto <zufall>.jpg ohne Ordner. „Eigenes Foto“ prüft die Datenbank nur noch über
-- storage.objects.owner_id (setzt Supabase beim Hochladen aus dem Zugangsschlüssel).
--
-- 1. Hochladen: neuer Name erlaubt, der alte Ordner bleibt bis Migration _30 erlaubt (Seiten im Zwischenspeicher).
-- 2. photo_ok ohne Ordner. Genutzt von check_report_photo (Melden), add_to_report, dispute_cleanup, on_cleanup_insert.
-- 3. RLS „Mit Konto melden“ ohne Ordner (das Meldefoto prüft weiter der Trigger report_photo_check über photo_ok).
-- 4. Einmaliges Verschieben der alten Fotos durch die Edge Function move-photos (nur service_role):
--    photo_move_start() legt den Plan an und nennt die offenen Fälle, photo_move_done() trägt nach dem Verschieben
--    den alten Eigentümer und die neuen Pfade ein. Wiederholbar. Tabelle und Funktionen entfernt Migration _30.
--    Verschoben werden nur Fotos, auf die eine Spalte verweist; unbenutzte (z. B. Route noch im Browser) löscht
--    sonst das tägliche Aufräumen bzw. sie werden beim zweiten Lauf vor _30 mitgenommen.
-- 5. orphan_photos lässt Fotos mitten im Verschieben stehen (move könnte created_at behalten).
-- 6. Bucket nimmt nur noch JPEG an (der Browser lädt nur verkleinerte JPEGs hoch, live nur image/jpeg).

-- 1. Hochladen
drop policy "Eigene Fotos hochladen" on storage.objects;
create policy "Eigene Fotos hochladen" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'photos'
    and (
      name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg$'
      or (storage.foldername(name))[1] = (select public.my_photo_key())   -- alt, entfällt mit _30
    )
  );

-- 2. Eigenes Foto = gehört im Storage dem Konto, wirklich hochgeladen, noch nirgends benutzt
create or replace function public.photo_ok(p text, p_user uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  if p is null or p_user is null then
    return false;
  end if;
  perform pg_advisory_xact_lock(hashtext('photo:' || p));
  return exists (select 1 from storage.objects o
                 where o.bucket_id = 'photos' and o.name = p and o.owner_id = p_user::text)
     and not public.photo_in_use(p);
end;
$$;

-- 3. Melden mit Konto
alter policy "Mit Konto melden" on public.reports
  with check (reporter_id = (select auth.uid()));

-- 4. Alte Fotos einmalig verschieben
create table public.photo_moves (
  old_name  text primary key,
  new_name  text not null unique,
  owner_id  text,
  done_at   timestamptz
);
alter table public.photo_moves enable row level security;   -- keine Regel: nur security definer / service_role

create function public.photo_move_start()
returns json
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.photo_moves (old_name, new_name, owner_id)
  select o.name, gen_random_uuid()::text || '.jpg', o.owner_id
  from storage.objects o
  where o.bucket_id = 'photos' and position('/' in o.name) > 0 and public.photo_in_use(o.name)
  on conflict (old_name) do nothing;
  return coalesce((select json_agg(json_build_object('old', m.old_name, 'new', m.new_name))
                   from public.photo_moves m where m.done_at is null), '[]'::json);
end;
$$;

create function public.photo_move_done(p_old text, p_new text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  m public.photo_moves;
begin
  select * into m from public.photo_moves where old_name = p_old and new_name = p_new and done_at is null for update;
  if m.old_name is null then
    return false;
  end if;
  -- Nur nachtragen, wenn die Datei wirklich umgezogen ist
  if not exists (select 1 from storage.objects where bucket_id = 'photos' and name = p_new)
     or exists (select 1 from storage.objects where bucket_id = 'photos' and name = p_old) then
    return false;
  end if;
  -- Eigentümer behalten (Verschieben mit service_role könnte ihn ändern)
  update storage.objects
  set owner_id = m.owner_id,
      owner = case when m.owner_id ~ '^[0-9a-f-]{36}$' then m.owner_id::uuid end
  where bucket_id = 'photos' and name = p_new and owner_id is distinct from m.owner_id;

  update public.reports          set photo_path        = p_new where photo_path        = p_old;
  update public.cleanups         set before_photo_path = p_new where before_photo_path = p_old;
  update public.cleanups         set after_photo_path  = p_new where after_photo_path  = p_old;
  update public.report_additions set photo_path        = p_new where photo_path        = p_old;
  update public.cleanup_disputes set photo_path        = p_new where photo_path        = p_old;

  update public.photo_moves set done_at = now() where old_name = p_old;
  return true;
end;
$$;

-- 5. Aufräumen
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
      -- bis Migration _30: Foto mitten im Verschieben (Verweise noch nicht nachgetragen) nie löschen
      and not exists (select 1 from photo_moves m where m.done_at is null and o.name in (m.old_name, m.new_name))
    order by random()   -- damit Dateien, die sich nicht löschen lassen, nicht jede Nacht die Plätze belegen
    limit p_limit;
end;
$$;

-- 6. Nur JPEG
update storage.buckets set allowed_mime_types = array['image/jpeg'] where id = 'photos';

revoke all on table public.photo_moves from public, anon, authenticated;
revoke all on function public.photo_move_start(), public.photo_move_done(text, text) from public, anon, authenticated;
grant execute on function public.photo_move_start(), public.photo_move_done(text, text) to service_role;
