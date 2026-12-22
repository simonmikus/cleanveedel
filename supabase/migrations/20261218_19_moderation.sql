-- Clean Veedel – Rollen, Moderation, Prüfliste, Protokoll (Übergabe Version 5, PR B; Entscheidung Simon, 17./18.12.2026)
--
-- Rollen (staff_roles): Admin (nur Simon, einmalig per SQL-Editor eingetragen) und Moderatoren (ernennt der Admin in der
-- Anwendung). Die Rolle hängt am persönlichen Konto und wird bei JEDEM Aufruf frisch gelesen: Entziehen wirkt sofort.
-- Moderatoren dürfen eigene Meldungen und eigene Beseitigungen nicht moderieren, auch nicht als Teilnehmende einer
-- Team-Route (Fehler 'own'). Nach dem Löschen einer Route (31 Tage) ist die Teilnahme nicht mehr bekannt.
--
-- Jede Aktion läuft über eine mod_*-Funktion und schreibt in derselben Transaktion genau einen Eintrag ins Protokoll
-- (moderation_log). cleanup_demote, restore_demotion und restore_report bleiben für die API gesperrt.
--
--   mod_hide / mod_unhide      ausblenden (Standard statt Löschen), vorheriger Status wird gemerkt und wiederhergestellt
--   mod_edit                   Kategorien, Text, Position; Veedel, danger, deadly rechnet die Datenbank
--   mod_reset / mod_restore    Beseitigung zurücksetzen / wiederherstellen (Punkte weg / wieder da), auch bei Depots
--   mod_dismiss                Hinweise („Fake“, „nicht sauber“) als geprüft verwerfen, sonst bliebe die Stelle in der Liste
--   mod_photo_*                Foto entfernen, nur über die Edge Function „moderate“ (Datei über die Storage-API)
--   mod_delete_*               endgültig löschen, nur Admin, frische Anmeldung, nur über die Edge Function
--   staff_*                    Moderatoren ernennen/entfernen, nur Admin, frische Anmeldung (höchstens 15 Minuten)
--
-- Fotopfade stehen nie im Protokoll. Beim endgültigen Löschen werden auch ältere Einträge der Stelle von Inhalten befreit.
-- Setzt 20261216_18 voraus. Test: supabase/tests/moderation_test.sql

-- ---------------------------------------------------------------------
-- 1. Tabellen (RLS an, keine Rechte für die API, auch nicht für service_role)
-- ---------------------------------------------------------------------
create table public.staff_roles (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  role        text not null check (role in ('admin', 'moderator')),
  created_at  timestamptz not null default now()
);

-- Von Admin/Moderatoren ausgeblendet: vorheriger Status, bei „doppelt“ die Stelle, die bleibt
create table public.report_hidden (
  report_id     uuid primary key references public.reports (id) on delete cascade,
  prev_status   public.report_status not null,
  duplicate_of  uuid references public.reports (id) on delete set null,
  created_at    timestamptz not null default now()
);

-- report_id absichtlich ohne Fremdschlüssel: Einträge überleben das endgültige Löschen der Stelle
create table public.moderation_log (
  id          bigint generated always as identity primary key,
  created_at  timestamptz not null default now(),
  actor_id    uuid references auth.users (id) on delete set null,
  actor_role  text not null,
  action      text not null check (action in ('hide', 'unhide', 'edit', 'reset', 'restore', 'dismiss', 'photo', 'delete',
                                              'staff_add', 'staff_remove', 'setting')),
  report_id   uuid,
  target_id   uuid references auth.users (id) on delete set null,   -- ernanntes/entferntes Konto
  reason      text,
  before      jsonb,
  after       jsonb,
  undoes      bigint references public.moderation_log (id) on delete set null
);
create index moderation_log_report_idx on public.moderation_log (report_id, id);
create index moderation_log_actor_idx on public.moderation_log (actor_id, id);
create index moderation_log_undoes_idx on public.moderation_log (undoes) where undoes is not null;

create table public.app_settings (
  key    text primary key,
  value  boolean not null
);
insert into public.app_settings (key, value) values ('community_reset_enabled', true);

alter table public.staff_roles    enable row level security;
alter table public.report_hidden  enable row level security;
alter table public.moderation_log enable row level security;
alter table public.app_settings   enable row level security;
revoke all on public.staff_roles, public.report_hidden, public.moderation_log, public.app_settings
  from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------
-- 2. Beseitigungen (Fotopfade) nur noch zu Stellen lesbar, die auf der Karte sind (wie bei reports)
--    Bisher: cleanups für alle lesbar (using true), auch zu ausgeblendeten Meldungen. Archivierte zählen mit zu
--    „nicht sichtbar“: sonst wären ausgeblendete nach 12 Monaten (hidden → archived) wieder lesbar.
-- ---------------------------------------------------------------------
create function public.report_is_visible(p_report uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.reports where id = p_report and status in ('open', 'marked', 'depot', 'cleaned'));
$$;

drop policy "Beseitigungen sind lesbar" on public.cleanups;
create policy "Beseitigungen sind lesbar" on public.cleanups
  for select using (public.report_is_visible(report_id));

-- ---------------------------------------------------------------------
-- 3. Foto entfernen: Beseitigung mit Fotos darf danach ohne Fotopfad bestehen (Punkte bleiben)
-- ---------------------------------------------------------------------
alter table public.cleanups add column photo_removed_at timestamptz;
alter table public.cleanups drop constraint cleanups_kind_fields;
alter table public.cleanups add constraint cleanups_kind_fields check (
  case kind
    when 'fotos'     then disposal is not null and (photo_removed_at is not null
                          or (before_photo_path is not null and after_photo_path is not null))
    when 'nachher'   then disposal is not null and (photo_removed_at is not null
                          or (before_photo_path is not null and after_photo_path is not null))
    when 'ohne_foto' then before_photo_path is null and after_photo_path is null and disposal is not null
    when 'fake'      then before_photo_path is null and after_photo_path is null and disposal is null
  end);
alter table public.cleanup_disputes alter column photo_path drop not null;

-- ---------------------------------------------------------------------
-- 4. Hilfsfunktionen (nur intern)
-- ---------------------------------------------------------------------
create function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.staff_roles where user_id = (select auth.uid()) and role = 'admin');
$$;

create function public.is_staff()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.staff_roles where user_id = (select auth.uid()));
$$;

create function public.setting_on(p_key text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select value from public.app_settings where key = p_key), true);
$$;

-- Anmeldung dieser Sitzung höchstens 15 Minuten her? Gleiche Regel wie in der Edge Function delete-account:
-- Claim „amr“, nur Arten mit Passwort oder Zugriff aufs Postfach, nicht totp.
create function public.login_is_fresh()
returns boolean
language sql
stable
set search_path = public
as $$
  select coalesce((
    select max((a ->> 'timestamp')::numeric)
    from jsonb_array_elements(case when jsonb_typeof(auth.jwt() -> 'amr') = 'array'
                                   then auth.jwt() -> 'amr' else '[]'::jsonb end) a
    where a ->> 'timestamp' ~ '^\d{1,12}(\.\d+)?$'
      and a ->> 'method' in ('password', 'recovery', 'otp', 'magiclink', 'email/signup')
  ), 0) >= extract(epoch from now()) - 900;
$$;

-- Rolle eines Kontos; Fehler, wenn keine
create function public.mod_role(p_actor uuid)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v text;
begin
  if p_actor is null then
    raise exception 'login';
  end if;
  select role into v from public.staff_roles where user_id = p_actor;
  if v is null then
    raise exception 'forbidden';
  end if;
  return v;
end;
$$;

-- Eigene Meldung, eigene Beseitigung (auch zurückgesetzte) oder Teilnahme an deren Team-Route
create function public.mod_is_own(p_actor uuid, p_report uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.reports where id = p_report and reporter_id = p_actor)
      or exists (select 1 from public.cleanups c where c.report_id = p_report and (c.user_id = p_actor
           or exists (select 1 from public.team_route_members m where m.route_id = c.team_route_id and m.user_id = p_actor)));
$$;

-- Gemeinsamer Anfang jeder Aktion an einer Stelle: Rolle, Grund, Stelle sperren, nichts Eigenes. Gibt die Rolle zurück.
create function public.mod_begin(p_actor uuid, p_report uuid, p_reason text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v text := public.mod_role(p_actor);
begin
  if p_reason is null or p_reason not in
     ('fake', 'doppelt', 'unangemessen', 'person', 'ort', 'test', 'geprueft', 'sonstiges') then
    raise exception 'reason';
  end if;
  perform 1 from public.reports where id = p_report for update;
  if not found then
    raise exception 'not_found';
  end if;
  if v <> 'admin' and public.mod_is_own(p_actor, p_report) then
    raise exception 'own';
  end if;
  return v;
end;
$$;

create function public.mod_write(p_actor uuid, p_role text, p_action text, p_report uuid, p_reason text,
                                 p_before jsonb, p_after jsonb, p_undoes bigint default null, p_target uuid default null)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.moderation_log (actor_id, actor_role, action, report_id, reason, before, after, undoes, target_id)
  values (p_actor, p_role, p_action, p_report, p_reason, p_before, p_after, p_undoes, p_target);
$$;

-- Letzter noch nicht aufgehobener Eintrag einer Art (für „rückgängig gemacht“)
create function public.mod_last(p_report uuid, p_action text)
returns bigint
language sql
stable
security definer
set search_path = public
as $$
  select l.id from public.moderation_log l
  where l.report_id = p_report and l.action = p_action
    and not exists (select 1 from public.moderation_log u where u.undoes = l.id)
  order by l.id desc limit 1;
$$;

-- ---------------------------------------------------------------------
-- 5. Aktionen an einer Stelle (Admin und Moderatoren)
-- ---------------------------------------------------------------------
create function public.my_staff_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role from public.staff_roles where user_id = (select auth.uid());
$$;

create function public.mod_hide(p_report uuid, p_reason text, p_duplicate_of uuid default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  v   text := public.mod_begin(uid, p_report, p_reason);
  st  public.report_status;
begin
  select status into st from public.reports where id = p_report;
  if st not in ('open', 'marked', 'depot', 'cleaned') then
    raise exception 'not_visible';
  end if;
  if p_duplicate_of is not null and (p_reason <> 'doppelt' or p_duplicate_of = p_report or not exists (
       select 1 from public.reports where id = p_duplicate_of and status in ('open', 'marked', 'depot', 'cleaned'))) then
    raise exception 'duplicate_of';
  end if;
  -- marked_at und cleaned_at bleiben: nach dem Einblenden laufen die normalen Fristen weiter
  insert into public.report_hidden (report_id, prev_status, duplicate_of) values (p_report, st, p_duplicate_of)
  on conflict (report_id) do update
    set prev_status = excluded.prev_status, duplicate_of = excluded.duplicate_of, created_at = now();
  update public.reports set status = 'hidden' where id = p_report;
  delete from public.reservations where report_id = p_report;
  perform public.mod_write(uid, v, 'hide', p_report, p_reason, jsonb_build_object('status', st),
    jsonb_strip_nulls(jsonb_build_object('status', 'hidden', 'duplicate_of', p_duplicate_of)));
end;
$$;

-- Wieder einblenden: von Hand ausgeblendet → vorheriger Status; durch Fake-Hinweise ausgeblendet → restore_report.
-- Fehlen die Hinweise (Konto inzwischen gelöscht), wird die Stelle einfach wieder geöffnet.
create function public.mod_unhide(p_report uuid, p_reason text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  uid  uuid := (select auth.uid());
  v    text := public.mod_begin(uid, p_report, p_reason);
  st   public.report_status;
  prev public.report_status;
begin
  select status into st from public.reports where id = p_report;
  if st <> 'hidden' then
    raise exception 'not_hidden';
  end if;
  select prev_status into prev from public.report_hidden where report_id = p_report;
  if prev is not null then
    update public.reports set status = prev where id = p_report;
  elsif exists (select 1 from public.cleanups where report_id = p_report and kind = 'fake')
     or exists (select 1 from public.flags where report_id = p_report and reason = 'fake') then
    perform public.restore_report(p_report);
  else
    update public.reports set status = 'open', cleaned_at = null, marked_at = null where id = p_report;
  end if;
  delete from public.report_hidden where report_id = p_report;
  select status into st from public.reports where id = p_report;
  perform public.mod_write(uid, v, 'unhide', p_report, p_reason, jsonb_build_object('status', 'hidden'),
    jsonb_build_object('status', st), case when prev is not null then public.mod_last(p_report, 'hide') end);
  return st::text;
end;
$$;

create function public.mod_edit(p_report uuid, p_reason text, p_categories text[], p_description text,
                                p_lat double precision, p_lng double precision)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  uid   uuid := (select auth.uid());
  v     text := public.mod_begin(uid, p_report, p_reason);
  r     public.reports;
  n     public.reports;
  cats  text[];
  extra text[];
  txt   text := nullif(trim(coalesce(p_description, '')), '');
  b     jsonb;
  a     jsonb;
begin
  select * into r from public.reports where id = p_report;
  if r.status = 'archived' then
    raise exception 'not_visible';
  end if;
  cats := public.cv_norm_categories(p_categories, 'kleinmuell' = any (r.categories));
  if cardinality(cats) = 0 then
    raise exception 'category';
  end if;
  if char_length(txt) > 500 then
    raise exception 'note';
  end if;
  if txt is distinct from r.description and public.has_blocked_words(txt) then
    raise exception 'wording';
  end if;
  if p_lat is null or p_lng is null then
    raise exception 'outside';
  end if;
  n := r;
  if p_lat is distinct from r.lat or p_lng is distinct from r.lng then
    n.lat := p_lat;
    n.lng := p_lng;
    n.stadtteil := public.stadtteil_at(p_lat, p_lng);
    if n.stadtteil is null then
      raise exception 'outside';
    end if;
  end if;
  -- Gefahren aus Ergänzungen („Hier liegt noch mehr“) bleiben erhalten
  select coalesce(array_agg(x), '{}') into extra
  from public.report_additions ra, unnest(ra.categories) x where ra.report_id = p_report;
  n.categories := cats;
  n.category := cats[1];
  n.danger := (cats || extra) && public.cv_danger();
  n.deadly := (cats || extra) && public.cv_deadly();
  n.description := txt;

  b := jsonb_build_object('categories', r.categories, 'description', r.description,
                          'lat', r.lat, 'lng', r.lng, 'stadtteil', r.stadtteil);
  a := jsonb_build_object('categories', n.categories, 'description', n.description,
                          'lat', n.lat, 'lng', n.lng, 'stadtteil', n.stadtteil);
  if a = b then
    raise exception 'unchanged';
  end if;
  update public.reports set categories = n.categories, category = n.category, danger = n.danger, deadly = n.deadly,
    description = n.description, lat = n.lat, lng = n.lng, stadtteil = n.stadtteil
  where id = p_report;
  -- Abhakung zählt für das Veedel des Fundorts: mitziehen, außer es ist das eigene Veedel der Person
  if n.stadtteil is distinct from r.stadtteil then
    update public.cleanups c set stadtteil = n.stadtteil
    where c.report_id = p_report and c.stadtteil = r.stadtteil
      and not exists (select 1 from public.profiles p where p.id = c.user_id and p.stadtteil = r.stadtteil);
  end if;
  perform public.mod_write(uid, v, 'edit', p_report, p_reason, b, a);
  return json_build_object('categories', n.categories, 'category', n.category, 'danger', n.danger, 'deadly', n.deadly,
    'description', n.description, 'lat', n.lat, 'lng', n.lng, 'stadtteil', n.stadtteil);
end;
$$;

-- Beseitigung zurücksetzen. cleanup_demote öffnet nur grüne Stellen wieder; ein Depot öffnen wir hier selbst.
create function public.mod_reset(p_report uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  v   text := public.mod_begin(uid, p_report, p_reason);
  st  public.report_status;
  c   uuid;
begin
  select status into st from public.reports where id = p_report;
  select id into c from public.cleanups where report_id = p_report and demoted_at is null and kind <> 'fake';
  if st not in ('cleaned', 'depot') or c is null then
    raise exception 'not_clean';
  end if;
  perform public.cleanup_demote(c);
  update public.reports set status = 'open', cleaned_at = null, marked_at = null
  where id = p_report and status = 'depot';
  perform public.mod_write(uid, v, 'reset', p_report, p_reason,
    jsonb_build_object('status', st), jsonb_build_object('status', 'open'));
end;
$$;

create function public.mod_restore(p_report uuid, p_reason text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  v   text := public.mod_begin(uid, p_report, p_reason);
  st  public.report_status;
  nst public.report_status;
begin
  select status into st from public.reports where id = p_report;
  perform public.restore_demotion(p_report);          -- Fehler: not_open, not_demoted
  -- restore_demotion setzt immer „sauber“; ein noch nicht abgeholtes Depot wird wieder Depot
  update public.reports set status = 'depot', cleaned_at = null
  where id = p_report and exists (select 1 from public.cleanups c where c.report_id = p_report and c.demoted_at is null
                                  and c.disposal = 'depot' and c.picked_up_at is null);
  select status into nst from public.reports where id = p_report;
  perform public.mod_write(uid, v, 'restore', p_report, p_reason, jsonb_build_object('status', st),
    jsonb_build_object('status', nst), public.mod_last(p_report, 'reset'));
  return nst::text;
end;
$$;

-- Hinweise geprüft und verworfen: offene Stelle → Fake-Hinweise, grüne Stelle → „nicht sauber“-Meldungen
create function public.mod_dismiss(p_report uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  v   text := public.mod_begin(uid, p_report, p_reason);
  st  public.report_status;
  n   int := 0;
begin
  select status into st from public.reports where id = p_report;
  if st in ('open', 'marked') then
    delete from public.flags where report_id = p_report and reason = 'fake';
    get diagnostics n = row_count;
  elsif st = 'cleaned' then
    delete from public.cleanup_disputes d using public.cleanups c
    where c.id = d.cleanup_id and c.report_id = p_report and c.demoted_at is null;
    get diagnostics n = row_count;
  end if;
  if n = 0 then
    raise exception 'nothing';
  end if;
  perform public.mod_write(uid, v, 'dismiss', p_report, p_reason, jsonb_build_object('status', st, 'hinweise', n), null);
end;
$$;

-- ---------------------------------------------------------------------
-- 6. Foto entfernen und endgültig löschen: nur die Edge Function „moderate“ (service_role). Sie bestimmt das Konto
--    aus dem geprüften Zugangsschlüssel und löscht die Dateien über die Storage-API.
--    Reihenfolge: prüfen → Datei löschen → Verweis lösen. Scheitert etwas, kann man es einfach wiederholen.
-- ---------------------------------------------------------------------
create function public.mod_report_photos(p_report uuid)
returns text[]
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(array_agg(p order by p), '{}') from (
    select photo_path as p from public.reports where id = p_report
    union select before_photo_path from public.cleanups where report_id = p_report
    union select after_photo_path from public.cleanups where report_id = p_report
    union select photo_path from public.report_additions where report_id = p_report
    union select d.photo_path from public.cleanup_disputes d join public.cleanups c on c.id = d.cleanup_id
          where c.report_id = p_report
  ) x where p is not null;
$$;

create function public.mod_photo_check(p_actor uuid, p_report uuid, p_photo text, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.mod_begin(p_actor, p_report, p_reason);
  if p_photo is null or not (p_photo = any (public.mod_report_photos(p_report))) then
    raise exception 'photo';
  end if;
end;
$$;

create function public.mod_photo_done(p_actor uuid, p_report uuid, p_photo text, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v text := public.mod_begin(p_actor, p_report, p_reason);
  k text[] := '{}';
begin
  if p_photo is null then
    raise exception 'photo';
  end if;
  update public.reports set photo_path = null where id = p_report and photo_path = p_photo;
  if found then k := array_append(k, 'meldung'); end if;
  update public.cleanups set photo_removed_at = now(),
    before_photo_path = nullif(before_photo_path, p_photo), after_photo_path = nullif(after_photo_path, p_photo)
  where report_id = p_report and (before_photo_path = p_photo or after_photo_path = p_photo);
  if found then k := array_append(k, 'beseitigung'); end if;
  -- Ergänzung nur aus diesem Foto: ganz löschen (wie beim Konto-Löschen)
  delete from public.report_additions
  where report_id = p_report and photo_path = p_photo and cardinality(categories) = 0 and note is null;
  if found then k := array_append(k, 'ergaenzung'); end if;
  update public.report_additions set photo_path = null where report_id = p_report and photo_path = p_photo;
  if found then k := array_append(k, 'ergaenzung'); end if;
  update public.cleanup_disputes d set photo_path = null from public.cleanups c
  where c.id = d.cleanup_id and c.report_id = p_report and d.photo_path = p_photo;
  if found then k := array_append(k, 'nicht_sauber'); end if;
  if cardinality(k) = 0 then
    raise exception 'photo';
  end if;
  perform public.mod_write(p_actor, v, 'photo', p_report, p_reason, jsonb_build_object('foto', k), null);
end;
$$;

-- Was geht beim endgültigen Löschen mit? Punkte: einzeln gezählte Beseitigungen und Team-Anteile dieser Stelle
create function public.mod_delete_counts(p_report uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'cleanups', (select count(*) from public.cleanups where report_id = p_report and kind <> 'fake'),
    'points',   (select count(*) from public.cleanups where report_id = p_report and counts and demoted_at is null)
              + (select count(distinct sh.route_id) from public.team_route_shares sh
                 join public.cleanups c on c.team_route_id = sh.route_id and c.report_id = sh.report_id
                      and c.demoted_at is null
                 where sh.report_id = p_report),
    'photos',   cardinality(public.mod_report_photos(p_report)));
$$;

create function public.mod_delete_preview(p_report uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'forbidden';
  end if;
  if not exists (select 1 from public.reports where id = p_report) then
    raise exception 'not_found';
  end if;
  return public.mod_delete_counts(p_report);
end;
$$;

create function public.mod_delete_check(p_actor uuid, p_report uuid, p_reason text)
returns text[]
language plpgsql
security definer
set search_path = public
as $$
begin
  if public.mod_begin(p_actor, p_report, p_reason) <> 'admin' then
    raise exception 'forbidden';
  end if;
  return public.mod_report_photos(p_report);
end;
$$;

create function public.mod_delete_done(p_actor uuid, p_report uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v text := public.mod_begin(p_actor, p_report, p_reason);
  n jsonb;
  c uuid;
  f text[];
begin
  if v <> 'admin' then
    raise exception 'forbidden';
  end if;
  f := public.mod_report_photos(p_report);   -- für den zweiten Durchgang: seit mod_delete_check kann ein Foto dazugekommen sein
  n := public.mod_delete_counts(p_report);
  -- Team-Punkte stehen als Summe bei den Konten: erst zurücksetzen (rechnet neu), dann löschen
  select id into c from public.cleanups where report_id = p_report and demoted_at is null;
  if c is not null then
    perform public.cleanup_demote(c);
  end if;
  update public.moderation_log set before = null, after = null where report_id = p_report;
  delete from public.reports where id = p_report;
  perform public.mod_write(p_actor, v, 'delete', p_report, p_reason, n, null);
  return n || jsonb_build_object('files', f);
end;
$$;

-- ---------------------------------------------------------------------
-- 7. Prüfliste (Admin und Moderatoren)
-- ---------------------------------------------------------------------
-- Angaben zum Bereich „Moderation“ im Fenster einer Stelle, die normale Nutzer nicht bekommen
create function public.mod_info(p_report uuid)
returns json
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  v   text := public.mod_role(uid);
begin
  return (select json_build_object(
    'own',      v <> 'admin' and public.mod_is_own(uid, r.id),
    'status',   r.status,
    'fakes',    (select count(*) from public.flags f where f.report_id = r.id and f.reason = 'fake'),
    'disputes', (select count(*) from public.cleanup_disputes d join public.cleanups c on c.id = d.cleanup_id
                 where c.report_id = r.id and c.demoted_at is null),
    'demoted',  exists (select 1 from public.cleanups c where c.report_id = r.id and c.demoted_at is not null)
                and not exists (select 1 from public.cleanups c where c.report_id = r.id and c.demoted_at is null),
    'photos',   public.mod_report_photos(r.id))
    from public.reports r where r.id = p_report);
end;
$$;

create function public.mod_queue()
returns json
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  v   text := public.mod_role(uid);
begin
  return coalesce((select json_agg(q order by q.art_nr, q.seit desc) from (
    select case when r.status = 'cleaned' then 1 when r.status = 'hidden' then 3 else 2 end as art_nr,
           case when r.status = 'cleaned' then 'dispute' when r.status = 'hidden' then 'hidden' else 'fake' end as art,
           r.id, r.lat, r.lng, r.stadtteil, r.categories, r.category, r.danger, r.deadly, r.description,
           r.created_at, r.status, r.photo_path, r.mark_count, r.cleaned_at,
           public.mod_report_photos(r.id) as photos,
           v <> 'admin' and public.mod_is_own(uid, r.id) as own,
           h.prev_status, h.duplicate_of,
           case when h.report_id is not null then
             (select l.reason from public.moderation_log l where l.report_id = r.id and l.action = 'hide'
              order by l.id desc limit 1) end as reason,
           (select json_agg(d.note) from public.cleanup_disputes d join public.cleanups c on c.id = d.cleanup_id
            where c.report_id = r.id and c.demoted_at is null and d.note is not null) as notes,
           case when r.status = 'cleaned' then dd.n else ff.n end as hinweise,
           coalesce(case when r.status = 'cleaned' then dd.t when r.status = 'hidden' then h.created_at end,
                    ff.t, r.created_at) as seit
    from public.reports r
    left join public.report_hidden h on h.report_id = r.id
    left join lateral (select count(*) as n, max(d.created_at) as t
                       from public.cleanup_disputes d join public.cleanups c on c.id = d.cleanup_id
                       where c.report_id = r.id and c.demoted_at is null) dd on true
    left join lateral (select count(*) as n, max(f.created_at) as t
                       from public.flags f where f.report_id = r.id and f.reason = 'fake') ff on true
    where r.status = 'hidden' or (r.status = 'cleaned' and dd.n > 0) or (r.status in ('open', 'marked') and ff.n > 0)
    order by 1, seit desc
    limit 200) q), '[]'::json);
end;
$$;

-- ---------------------------------------------------------------------
-- 8. Protokoll, Moderatoren, Schalter
-- ---------------------------------------------------------------------
-- Admin sieht alles, Moderatoren nur eigene Einträge
create function public.mod_log(p_before bigint default null)
returns json
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  v   text := public.mod_role(uid);
begin
  return coalesce((select json_agg(q order by q.id desc) from (
    select l.id, l.created_at, l.action, l.report_id, l.reason, l.before, l.after, l.actor_role,
           p.display_name as actor, t.display_name as target,
           exists (select 1 from public.moderation_log u where u.undoes = l.id) as undone
    from public.moderation_log l
    left join public.profiles p on p.id = l.actor_id
    left join public.profiles t on t.id = l.target_id
    where (v = 'admin' or l.actor_id = uid) and (p_before is null or l.id < p_before)
    order by l.id desc limit 50) q), '[]'::json);
end;
$$;

-- Nur Admin: Konten mit Rolle, je Moderator Zahl der Aktionen und wie viele der Admin rückgängig gemacht hat; Schalter
create function public.staff_list()
returns json
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'forbidden';
  end if;
  return json_build_object(
    'community_reset_enabled', public.setting_on('community_reset_enabled'),
    'staff', (select json_agg(json_build_object(
        'user_id', s.user_id, 'role', s.role, 'name', p.display_name, 'since', s.created_at,
        'actions', (select count(*) from public.moderation_log l where l.actor_id = s.user_id),
        'undone',  (select count(*) from public.moderation_log l where l.actor_id = s.user_id and exists (
                      select 1 from public.moderation_log u
                      where u.undoes = l.id and u.actor_role = 'admin' and u.actor_id <> s.user_id)))
        order by s.role, s.created_at)
      from public.staff_roles s left join public.profiles p on p.id = s.user_id));
end;
$$;

create function public.staff_guard()
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'forbidden';
  end if;
  if not public.login_is_fresh() then
    raise exception 'reauth';
  end if;
end;
$$;

-- Konto über die E-Mail-Adresse finden (Anzeigenamen sind nicht eindeutig). Die Adresse wird nicht gespeichert.
-- Name und Anmeldedatum zeigt die Seite vor dem Ernennen an: Adressen sind zurzeit nicht bestätigt.
create function public.staff_find(p_email text)
returns json
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  j json;
begin
  perform public.staff_guard();
  select json_build_object('user_id', u.id, 'name', p.display_name, 'since', u.created_at, 'role', s.role) into j
  from auth.users u join public.profiles p on p.id = u.id left join public.staff_roles s on s.user_id = u.id
  where lower(u.email) = lower(trim(p_email))
  limit 1;
  if j is null then
    raise exception 'not_found';
  end if;
  return j;
end;
$$;

create function public.staff_add(p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.staff_guard();
  if not exists (select 1 from public.profiles where id = p_user) then
    raise exception 'not_found';
  end if;
  insert into public.staff_roles (user_id, role) values (p_user, 'moderator') on conflict do nothing;
  if not found then
    raise exception 'already';
  end if;
  perform public.mod_write((select auth.uid()), 'admin', 'staff_add', null, null, null, null, null, p_user);
end;
$$;

-- Entfernt nur Moderatoren. Ein Admin lässt sich über die Anwendung nie entfernen, auch nicht selbst.
create function public.staff_remove(p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.staff_guard();
  if exists (select 1 from public.staff_roles where user_id = p_user and role = 'admin') then
    raise exception 'admin';
  end if;
  delete from public.staff_roles where user_id = p_user;
  if not found then
    raise exception 'not_found';
  end if;
  perform public.mod_write((select auth.uid()), 'admin', 'staff_remove', null, null, null, null, null, p_user);
end;
$$;

create function public.admin_set_community_reset(p_on boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  alt boolean := public.setting_on('community_reset_enabled');
begin
  if not public.is_admin() then
    raise exception 'forbidden';
  end if;
  if p_on is null or p_on = alt then
    raise exception 'unchanged';
  end if;
  update public.app_settings set value = p_on where key = 'community_reset_enabled';
  perform public.mod_write((select auth.uid()), 'admin', 'setting', null, null,
    jsonb_build_object('community_reset_enabled', alt), jsonb_build_object('community_reset_enabled', p_on));
end;
$$;

-- ---------------------------------------------------------------------
-- 9. Vorhandene Funktionen: Schalter beim Zurückstufen, Speicherfristen
-- ---------------------------------------------------------------------
-- Alter Zähler aus schema.sql (blendet ab 3 Hinweisen aus und zählt auch verworfene mit, so könnte ein einzelnes Konto
-- ausblenden). Live schon entfernt (geprüft 18.12.2026), hier für jede Datenbank aus dem Repo. Ausblenden entscheidet
-- allein flag_fake (zwei verschiedene Konten).
drop trigger if exists flag_after_insert on public.flags;
drop function if exists public.on_flag_insert();

-- Unverändert aus 20261205_15, dazu: Vermerk „von Hand ausgeblendet“ löschen
create or replace function public.restore_report(p_report uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  n_clean int;
  n_flag  int;
begin
  delete from public.cleanups where report_id = p_report and kind = 'fake';
  get diagnostics n_clean = row_count;
  delete from public.flags where report_id = p_report and reason = 'fake';
  get diagnostics n_flag = row_count;
  if n_clean = 0 and n_flag = 0 then
    raise exception 'not_fake';
  end if;
  update public.reports set status = 'open', cleaned_at = null, marked_at = null,
                            flag_count = (select count(*) from public.flags where report_id = p_report)
  where id = p_report and status = 'hidden';
  delete from public.report_hidden where report_id = p_report;
end;
$$;

-- Unverändert aus 20261205_16 bis auf den Schalter
create or replace function public.dispute_cleanup(p_report uuid, p_photo text, p_note text default null)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  r   record;
  c   record;
  txt text := nullif(trim(coalesce(p_note, '')), '');
  n   int;
begin
  if uid is null then
    raise exception 'login';
  end if;
  perform pg_advisory_xact_lock(hashtext('dispute:' || uid::text));

  if (select count(*) from public.cleanup_disputes
      where user_id = uid and created_at > now() - interval '24 hours') >= 10 then
    raise exception 'limit';
  end if;

  select id, status, reporter_id into r from public.reports where id = p_report for update;
  if r.id is null or r.status <> 'cleaned' then
    raise exception 'not_clean';
  end if;
  select id, user_id, team_route_id into c from public.cleanups
  where report_id = p_report and demoted_at is null and kind <> 'fake';
  if c.id is null then
    raise exception 'not_clean';
  end if;

  if uid = c.user_id or uid = r.reporter_id
     or (c.team_route_id is not null and exists (select 1 from public.team_route_members m
                                                 where m.route_id = c.team_route_id and m.user_id = uid)) then
    raise exception 'own';
  end if;
  if exists (select 1 from public.cleanup_disputes d where d.cleanup_id = c.id and d.user_id = uid) then
    raise exception 'already';
  end if;

  if txt is not null and char_length(txt) > 500 then
    raise exception 'note';
  end if;
  if public.has_blocked_words(txt) then
    raise exception 'wording';
  end if;
  if not public.photo_ok(p_photo, uid) then
    raise exception 'photo';
  end if;

  insert into public.cleanup_disputes (cleanup_id, user_id, photo_path, note)
  values (c.id, uid, p_photo, txt);

  -- Zählen nur Konten, die mitstimmen dürfen (andere kommen oben gar nicht bis hierher)
  select count(distinct d.user_id) into n from public.cleanup_disputes d where d.cleanup_id = c.id;
  -- Schalter (Admin-Ansicht): aus = nur Admin und Moderatoren setzen zurück, der Hinweis steht in der Prüfliste
  if n >= 2 and public.setting_on('community_reset_enabled') then
    perform public.cleanup_demote(c.id);
    return 'demoted';
  end if;
  return 'pending';
end;
$$;

-- Unverändert aus 20261205_16 bis auf die beiden Absätze vor „messages“
create or replace function public.purge_old_data()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Beseitigt vor mehr als 7 Tagen: archivieren, Texte löschen (auch Ergänzungen und „Nicht sauber“), Punkte bleiben
  update cleanups c set note = null
  from reports r
  where r.id = c.report_id and r.status = 'cleaned' and r.cleaned_at < now() - interval '7 days';
  update report_additions a set note = null
  from reports r
  where r.id = a.report_id and r.status = 'cleaned' and r.cleaned_at < now() - interval '7 days' and a.note is not null;
  update cleanup_disputes d set note = null
  from cleanups c join reports r on r.id = c.report_id
  where c.id = d.cleanup_id and r.status = 'cleaned' and r.cleaned_at < now() - interval '7 days' and d.note is not null;

  update reports set status = 'archived', description = null
  where status = 'cleaned' and cleaned_at < now() - interval '7 days';

  -- Depots höchstens 12 Monate
  update cleanups c set note = null
  from reports r
  where r.id = c.report_id and r.status = 'depot' and c.created_at < now() - interval '12 months';
  update report_additions a set note = null
  from reports r
  where r.id = a.report_id and r.status = 'depot' and a.note is not null and exists (
    select 1 from cleanups c where c.report_id = r.id and c.demoted_at is null and c.created_at < now() - interval '12 months');
  update reports r set status = 'archived', description = null
  where r.status = 'depot' and exists (
    select 1 from cleanups c where c.report_id = r.id and c.demoted_at is null and c.created_at < now() - interval '12 months');

  -- Wer ein Depot abgeholt hat: nur für die Tagesgrenze nötig, nach Ablauf des Tages löschen
  update cleanups set picked_up_by = null
  where picked_up_by is not null
    and picked_up_at < date_trunc('day', now() at time zone 'Europe/Berlin') at time zone 'Europe/Berlin';

  -- Konto bei Ergänzungen: nur für die Tagesgrenze (24 h) nötig, nach 2 Tagen löschen
  update report_additions set user_id = null
  where user_id is not null and created_at < now() - interval '2 days';

  -- Konto bei „Nicht sauber“: nötig, solange abgestimmt wird (Stelle grün, Beseitigung gültig) und für die
  -- Tagesgrenze; danach (zurückgestuft oder Stelle nicht mehr grün) nach 2 Tagen löschen
  update cleanup_disputes d set user_id = null
  from cleanups c join reports r on r.id = c.report_id
  where c.id = d.cleanup_id and d.user_id is not null and d.created_at < now() - interval '2 days'
    and (c.demoted_at is not null or r.status <> 'cleaned');

  -- Fake-Hinweise: nur nötig, solange die Meldung offen, markiert oder ausgeblendet ist (zwei Konten, Wiederherstellen)
  -- und für die Tagesgrenze; danach (beseitigt, Depot, archiviert) nach 2 Tagen löschen
  delete from flags f
  using reports r
  where r.id = f.report_id and r.status in ('cleaned', 'depot', 'archived') and f.created_at < now() - interval '2 days';

  -- Nie beseitigt: nach 12 Monaten ganz löschen (daran hängen keine Punkte; Ergänzungen, Fake-Hinweise und
  -- zurückgestufte Beseitigungen gehen mit). Ausnahme: eine zurückgestufte Beseitigung hat Punkte gezählt;
  -- sie bleibt für die Paar-Regel erhalten (sonst wäre das Paar wieder frei).
  delete from reports
  where status in ('open', 'marked', 'hidden') and created_at < now() - interval '12 months'
    and not exists (select 1 from cleanups c where c.report_id = reports.id and c.counts);

  -- Ausgeblendet und älter als 12 Monate, aber mit gezählter Beseitigung (bleibt für Punkte und Paar-Regel):
  -- Texte löschen und archivieren
  update cleanups c set note = null
  from reports r
  where r.id = c.report_id and r.status = 'hidden' and r.created_at < now() - interval '12 months' and c.note is not null;
  update report_additions a set note = null
  from reports r
  where r.id = a.report_id and r.status = 'hidden' and r.created_at < now() - interval '12 months' and a.note is not null;
  update cleanup_disputes d set note = null
  from cleanups c join reports r on r.id = c.report_id
  where c.id = d.cleanup_id and r.status = 'hidden' and r.created_at < now() - interval '12 months' and d.note is not null;
  update reports set status = 'archived', description = null
  where status = 'hidden' and created_at < now() - interval '12 months';
  delete from report_hidden h using reports r where r.id = h.report_id and r.status = 'archived';

  -- Protokoll der Moderation: Beschreibungstexte nur so lange wie bei der Meldung selbst, Einträge 12 Monate
  update moderation_log l set before = l.before - 'description', after = l.after - 'description'
  where (l.before ? 'description' or l.after ? 'description')
    and not exists (select 1 from reports r where r.id = l.report_id and r.status <> 'archived');
  delete from moderation_log where created_at < now() - interval '12 months';

  delete from messages where created_at < now() - interval '12 months';
end;
$$;

-- ---------------------------------------------------------------------
-- 10. Rechte. Supabase gibt neuen Funktionen von selbst Rechte für anon, authenticated und service_role:
--     erst alles entziehen, dann gezielt vergeben.
-- ---------------------------------------------------------------------
revoke execute on function
  public.report_is_visible(uuid), public.is_admin(), public.is_staff(), public.setting_on(text), public.login_is_fresh(),
  public.mod_role(uuid), public.mod_is_own(uuid, uuid), public.mod_begin(uuid, uuid, text),
  public.mod_write(uuid, text, text, uuid, text, jsonb, jsonb, bigint, uuid), public.mod_last(uuid, text),
  public.my_staff_role(), public.mod_hide(uuid, text, uuid), public.mod_unhide(uuid, text),
  public.mod_edit(uuid, text, text[], text, double precision, double precision),
  public.mod_reset(uuid, text), public.mod_restore(uuid, text), public.mod_dismiss(uuid, text),
  public.mod_report_photos(uuid), public.mod_photo_check(uuid, uuid, text, text), public.mod_photo_done(uuid, uuid, text, text),
  public.mod_delete_counts(uuid), public.mod_delete_preview(uuid), public.mod_delete_check(uuid, uuid, text),
  public.mod_delete_done(uuid, uuid, text), public.mod_info(uuid), public.mod_queue(), public.mod_log(bigint),
  public.staff_list(), public.staff_guard(), public.staff_find(text), public.staff_add(uuid), public.staff_remove(uuid),
  public.admin_set_community_reset(boolean)
  from public, anon, authenticated, service_role;

-- Die Lese-Regel von cleanups braucht sie für alle; verrät nur „auf der Karte ja/nein“ zu einer bekannten ID
grant execute on function public.report_is_visible(uuid) to anon, authenticated, service_role;
-- Jede dieser Funktionen prüft die Rolle selbst
grant execute on function
  public.my_staff_role(), public.mod_hide(uuid, text, uuid), public.mod_unhide(uuid, text),
  public.mod_edit(uuid, text, text[], text, double precision, double precision),
  public.mod_reset(uuid, text), public.mod_restore(uuid, text), public.mod_dismiss(uuid, text),
  public.mod_delete_preview(uuid), public.mod_info(uuid), public.mod_queue(), public.mod_log(bigint),
  public.staff_list(), public.staff_find(text), public.staff_add(uuid), public.staff_remove(uuid),
  public.admin_set_community_reset(boolean)
  to authenticated;
-- Nur die Edge Function „moderate“
grant execute on function
  public.mod_photo_check(uuid, uuid, text, text), public.mod_photo_done(uuid, uuid, text, text),
  public.mod_delete_check(uuid, uuid, text), public.mod_delete_done(uuid, uuid, text)
  to service_role;
