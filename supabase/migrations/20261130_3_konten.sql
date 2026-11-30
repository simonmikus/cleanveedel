-- =====================================================================
-- Clean Veedel – Migration 3/3 (30.11.2026): Konten, Abhaken, Markieren,
-- Depot, Punkte, Kontakt, Speicherfristen, Sicherheitskorrekturen.
-- Setzt Migration 1/3 und 2/3 voraus. Ersetzt die nie ausgeführte
-- Migration 20261128_retention.sql.
--
-- Lebenslauf einer Meldung:
--   open ──(ohne Konto, Turnstile)──▶ marked ──(72 h ohne Kontrolle)──▶ open
--   open/marked ──(mit Konto + 2 Fotos)──▶ cleaned   oder   depot
--   depot ──(mit Konto: „Wurde abgeholt“)──▶ cleaned
--   cleaned ──(30 Tage)──▶ archived (Texte gelöscht, Punkte bleiben)
--   open/marked/hidden ──(12 Monate)──▶ gelöscht
-- =====================================================================


-- ---------------------------------------------------------------------
-- 0. Foto-Ordner: zufälliger Schlüssel pro Person statt User-ID.
--    Fotopfade sind öffentlich; mit der User-ID darin ließe sich sonst
--    nachverfolgen, wer was gemeldet und beseitigt hat.
-- ---------------------------------------------------------------------
alter table public.profiles
  add column photo_key uuid not null default gen_random_uuid() unique;

create function public.my_photo_key()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select photo_key::text from public.profiles where id = (select auth.uid());
$$;

-- Fotos zeigt die Seite über die öffentliche URL; Auflisten braucht niemand.
drop policy "Fotos sind lesbar" on storage.objects;
drop policy "Eigene Fotos hochladen" on storage.objects;
create policy "Eigene Fotos hochladen" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = (select public.my_photo_key()));


-- ---------------------------------------------------------------------
-- 1. Meldungen
-- ---------------------------------------------------------------------
alter table public.reports
  add column marked_at  timestamptz,
  add column mark_count int not null default 0,   -- wie oft hier schon markiert wurde
  add column cleaned_at timestamptz,
  add column stadtteil  text;

update public.reports set stadtteil = public.stadtteil_at(lat, lng);

-- Jede neue Meldung (Edge Function oder mit Konto) läuft hier durch.
create function public.on_report_insert()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  -- Echte Stadtgrenze statt Rechteck
  new.stadtteil := public.stadtteil_at(new.lat, new.lng);
  if new.stadtteil is null then
    raise exception 'outside';
  end if;

  -- Doppelt: offene Meldung im Umkreis von ca. 25 m in den letzten 24 h
  if exists (
    select 1 from public.reports r
    where r.status in ('open', 'marked')
      and r.created_at > now() - interval '24 hours'
      and abs(r.lat - new.lat) <= 0.00025
      and abs(r.lng - new.lng) <= 0.0004
  ) then
    raise exception 'duplicate';
  end if;

  -- Mit Konto: höchstens 30 Meldungen pro Stunde
  if new.reporter_id is not null then
    perform pg_advisory_xact_lock(hashtext('report:' || new.reporter_id::text));
  end if;
  if new.reporter_id is not null and (
    select count(*) from public.reports
    where reporter_id = new.reporter_id and created_at > now() - interval '1 hour'
  ) >= 30 then
    raise exception 'limit';
  end if;

  -- Diese Felder setzt nur die Datenbank
  new.status := 'open';
  new.mark_count := 0;
  new.marked_at := null;
  new.cleaned_at := null;
  new.flag_count := 0;
  new.created_at := now();
  return new;
end;
$$;

create trigger report_before_insert
  before insert on public.reports
  for each row execute function public.on_report_insert();

-- Lesen: alles außer versteckt und archiviert. reporter_id bleibt verborgen.
drop policy "Meldungen sind lesbar" on public.reports;
create policy "Meldungen sind lesbar" on public.reports
  for select using (status in ('open', 'marked', 'depot', 'cleaned'));

revoke all on public.reports from anon, authenticated;
grant select (id, lat, lng, category, description, photo_path, status, mark_count,
              stadtteil, created_at, cleaned_at)
  on public.reports to anon, authenticated;

-- Mit Konto direkt melden (ohne Turnstile, das Konto ist der Schutz).
-- Ein Foto darf nur aus dem eigenen Ordner kommen.
grant insert (lat, lng, category, description, photo_path, reporter_id)
  on public.reports to authenticated;
create policy "Mit Konto melden" on public.reports
  for insert to authenticated
  with check (
    reporter_id = (select auth.uid())
    and (photo_path is null or split_part(photo_path, '/', 1) = (select public.my_photo_key()))
  );


-- ---------------------------------------------------------------------
-- 2. Beseitigungen: Vorher-Nachher-Foto, wohin damit, für welches Veedel
-- ---------------------------------------------------------------------
drop view public.leaderboard;                      -- war SECURITY DEFINER (kritisch)
drop policy "Eigene Beseitigung eintragen" on public.cleanups;

-- Tabelle ist leer, daher dürfen die alten Pflichtfelder einfach weg
alter table public.cleanups
  drop column verified,
  drop column method,
  drop column effort,
  add column disposal text not null
    check (disposal in ('tuete', 'muellsack', 'muelleimer', 'depot')),
  add column stadtteil text references public.stadtteile (name),  -- für welches Veedel gepunktet wird
  add column picked_up_at timestamptz,
  add column counts boolean not null default false;              -- bringt einen Punkt (setzt nur der Trigger)

-- Ein Foto zählt nur einmal
create unique index cleanups_before_photo_uq on public.cleanups (before_photo_path);
create unique index cleanups_after_photo_uq  on public.cleanups (after_photo_path);

create or replace function public.on_cleanup_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r    record;
  home text;
  key  text;
begin
  perform pg_advisory_xact_lock(hashtext('cleanup:' || new.user_id::text));

  -- Höchstens 20 Beseitigungen pro Person und Tag
  if (select count(*) from public.cleanups
      where user_id = new.user_id and created_at > now() - interval '1 day') >= 20 then
    raise exception 'limit';
  end if;

  -- Zwei verschiedene Fotos, wirklich hochgeladen, von dieser Person, im eigenen Ordner
  select photo_key::text, stadtteil into key, home from public.profiles where id = new.user_id;
  if new.before_photo_path = new.after_photo_path
     or split_part(new.before_photo_path, '/', 1) <> key
     or split_part(new.after_photo_path, '/', 1) <> key
     or not exists (select 1 from storage.objects o where o.bucket_id = 'photos'
                    and o.name = new.before_photo_path and o.owner_id = new.user_id::text)
     or not exists (select 1 from storage.objects o where o.bucket_id = 'photos'
                    and o.name = new.after_photo_path and o.owner_id = new.user_id::text) then
    raise exception 'photo';
  end if;

  select id, status, stadtteil, reporter_id, created_at into r
  from public.reports where id = new.report_id for update;
  if r.id is null or r.status not in ('open', 'marked') then
    raise exception 'not_open';
  end if;

  -- Punkte-Veedel: nur das eigene (Profil) oder das des Fundorts, sonst Fundort
  if new.stadtteil is null
     or (new.stadtteil is distinct from home and new.stadtteil is distinct from r.stadtteil) then
    new.stadtteil := coalesce(r.stadtteil, home);
  end if;

  -- Bringt diese Beseitigung einen Punkt? (Übergangsregel bis Schritt 2)
  --  * nie für die eigene Meldung
  --  * Meldung ohne Konto: erst, wenn sie mindestens 12 Stunden alt ist
  --  * pro Paar aus Melder und Beseitiger nur einmal
  new.counts := case
    when r.reporter_id = new.user_id then false
    when r.reporter_id is null then r.created_at <= now() - interval '12 hours'
    else not exists (
      select 1 from public.cleanups c join public.reports x on x.id = c.report_id
      where c.user_id = new.user_id and c.counts and x.reporter_id = r.reporter_id)
  end;

  update public.reports
  set status     = case when new.disposal = 'depot' then 'depot' else 'cleaned' end::public.report_status,
      cleaned_at = case when new.disposal = 'depot' then null else now() end,
      marked_at  = null
  where id = new.report_id;

  new.created_at := now();
  new.picked_up_at := null;
  return new;
end;
$$;

revoke all on public.cleanups from anon, authenticated;
-- Öffentlich: was und wann, aber nicht wer und nicht für welches Veedel
grant select (report_id, disposal, before_photo_path, after_photo_path, created_at, picked_up_at)
  on public.cleanups to anon, authenticated;
grant insert (report_id, user_id, disposal, stadtteil, note, before_photo_path, after_photo_path)
  on public.cleanups to authenticated;
create policy "Eigene Beseitigung eintragen" on public.cleanups
  for insert to authenticated
  with check (user_id = (select auth.uid()));

-- Depot wurde abgeholt (nur mit Konto)
create function public.mark_picked_up(p_report uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'login';
  end if;
  update public.reports set status = 'cleaned', cleaned_at = now()
  where id = p_report and status = 'depot';
  if not found then
    raise exception 'not_depot';
  end if;
  update public.cleanups set picked_up_at = now() where report_id = p_report;
end;
$$;

-- Ohne Konto als weggeräumt markieren. Ruft nur die Edge Function auf
-- (nach Turnstile-Prüfung), nie der Browser direkt.
create function public.mark_report(p_report uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.reports
  set status = 'marked', marked_at = now(), mark_count = mark_count + 1
  where id = p_report and status = 'open';
  return found;
end;
$$;


-- ---------------------------------------------------------------------
-- 3. Profile: Veedel und Jahres-Ehrung (Standard: aus)
-- ---------------------------------------------------------------------
alter table public.profiles
  add column stadtteil text references public.stadtteile (name),
  add column honor boolean not null default false;

drop policy "Eigenes Profil ändern" on public.profiles;
create policy "Eigenes Profil ändern" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

revoke all on public.profiles from anon, authenticated;
grant select (id, display_name) on public.profiles to anon, authenticated;
grant update (display_name, stadtteil, honor) on public.profiles to authenticated;


-- ---------------------------------------------------------------------
-- 4. Punkte und Zahlen (nur die Datenbank rechnet)
--    Punkt = Beseitigung einer Meldung, die jemand anderes gemeldet hat.
--    Regel gegen Fake-Kombinationen aus Melder und Beseitiger: folgt (Schritt 2).
-- ---------------------------------------------------------------------
create function public.get_stats()
returns json
language sql
stable
security definer
set search_path = public
as $$
  select json_build_object(
    'open',       (select count(*) from reports where status in ('open', 'marked')),
    'clean_week', (select count(*) from cleanups where created_at > now() - interval '7 days'),
    'active',     (select count(distinct user_id) from cleanups where created_at > now() - interval '30 days'),
    'reported',   (select count(*) from reports where status <> 'hidden'),
    'cleaned',    (select count(*) from cleanups)
  );
$$;

create function public.veedel_ranking()
returns table (stadtteil text, ecken bigint)
language sql
stable
security definer
set search_path = public
as $$
  select stadtteil, count(*) as ecken
  from cleanups
  where created_at > now() - interval '30 days'
  group by stadtteil
  order by ecken desc, stadtteil
  limit 10;
$$;

create function public.my_profile()
returns json
language sql
stable
security definer
set search_path = public
as $$
  with me as (select (select auth.uid()) as uid),
  mine as (
    select c.*, c.counts as zaehlt
    from cleanups c, me
    where c.user_id = me.uid
  )
  select json_build_object(
    'display_name', p.display_name,
    'stadtteil',    p.stadtteil,
    'honor',        p.honor,
    'photo_key',    p.photo_key,
    'ecken',        (select count(*) from mine),
    'punkte',       (select count(*) from mine where zaehlt),
    'disposal',     coalesce((select json_object_agg(disposal, n)
                              from (select disposal, count(*) n from mine group by disposal) d), '{}'::json),
    'veedel',       coalesce((select json_agg(json_build_object('name', stadtteil, 'punkte', n) order by n desc)
                              from (select stadtteil, count(*) n from mine where zaehlt group by stadtteil) v), '[]'::json)
  )
  from profiles p, me
  where p.id = me.uid;
$$;


-- ---------------------------------------------------------------------
-- 5. Kontakt: Nachrichten (schreibt nur die Edge Function, liest nur Simon
--    im Dashboard). Keine Policies = kein Zugriff über die API.
-- ---------------------------------------------------------------------
create table public.messages (
  id         uuid primary key default gen_random_uuid(),
  topic      text check (topic in ('verbesserung', 'feedback', 'vernetzen', 'sonstiges')),
  name       text check (char_length(name) <= 80),
  email      text not null check (char_length(email) between 3 and 200),
  body       text not null check (char_length(body) between 1 and 3000),
  created_at timestamptz not null default now()
);
alter table public.messages enable row level security;
revoke all on public.messages from anon, authenticated;


-- ---------------------------------------------------------------------
-- 6. Speicherfristen (siehe datenschutz.html §4)
-- ---------------------------------------------------------------------
create function public.unmark_expired()
returns void
language sql
security definer
set search_path = public
as $$
  -- Ohne Kontrolle nach 72 h wieder offen (mark_count bleibt als Zähler)
  update reports set status = 'open', marked_at = null
  where status = 'marked' and marked_at < now() - interval '72 hours';
$$;

create function public.purge_old_data()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Beseitigt vor mehr als 30 Tagen: archivieren, Texte löschen, Punkte bleiben
  update cleanups c set note = null
  from reports r
  where r.id = c.report_id and r.status = 'cleaned' and r.cleaned_at < now() - interval '30 days';

  update reports set status = 'archived', description = null
  where status = 'cleaned' and cleaned_at < now() - interval '30 days';

  -- Depot nie als abgeholt gemeldet: nach 30 Tagen gilt es als erledigt
  update reports set status = 'cleaned', cleaned_at = now()
  where status = 'depot' and id in (
    select report_id from cleanups where created_at < now() - interval '30 days');

  -- Nie beseitigt: nach 12 Monaten ganz löschen (daran hängen keine Punkte)
  delete from reports
  where status in ('open', 'marked', 'hidden') and created_at < now() - interval '12 months';

  -- Kontaktnachrichten nach 12 Monaten löschen
  delete from messages where created_at < now() - interval '12 months';
end;
$$;

create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('unmark-expired', '17 * * * *', 'select public.unmark_expired()');
select cron.schedule('purge-old-data', '0 3 * * *',  'select public.purge_old_data()');


-- ---------------------------------------------------------------------
-- 7. Wer darf welche Funktion aufrufen
--    Supabase gibt neuen Funktionen automatisch anon/authenticated-Rechte.
--    Darum alles erst entziehen und nur gezielt freigeben.
-- ---------------------------------------------------------------------
revoke execute on function
  public.handle_new_user(), public.on_cleanup_insert(), public.on_flag_insert(),
  public.on_report_insert(), public.unmark_expired(), public.purge_old_data(),
  public.mark_report(uuid), public.mark_picked_up(uuid),
  public.get_stats(), public.veedel_ranking(), public.my_profile(),
  public.stadtteil_at(double precision, double precision), public.my_photo_key()
from public, anon, authenticated;

grant execute on function public.get_stats(), public.veedel_ranking() to anon, authenticated;
grant execute on function public.my_profile(), public.mark_picked_up(uuid), public.my_photo_key()
  to authenticated;
grant execute on function public.mark_report(uuid) to service_role;


-- ---------------------------------------------------------------------
-- 8. Hinweise auf Fake: Leistungs-Korrektur der Policies
-- ---------------------------------------------------------------------
drop policy "Eigenen Hinweis geben" on public.flags;
create policy "Eigenen Hinweis geben" on public.flags
  for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy "Eigene Hinweise lesen" on public.flags;
create policy "Eigene Hinweise lesen" on public.flags
  for select to authenticated using ((select auth.uid()) = user_id);
