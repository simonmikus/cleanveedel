-- Clean Veedel – Team-Routen mit Einladungslink (Entscheidung Simon, 03.12.2026; ersetzt „Stufe 2 nicht bauen“)
--
--   * Jede gespeicherte Route bekommt einen zufälligen Token (zwei gen_random_uuid(), 244 Zufallsbits).
--     In der Datenbank liegt nur sha256(Token). Der Token steht im Link hinter „#“ und geht so nie an einen
--     Webserver. Er gilt, solange die Route läuft (wie die Reservierung: Tagesende, höchstens 12 Stunden).
--   * Mit dem Link sieht man die Route (auch ohne Konto, ohne dass etwas gespeichert wird).
--     Mit Konto kann man beitreten (höchstens 20 Personen pro Route).
--   * Abhaken darf nur der Host (Trigger, gilt auch bei direktem API-Aufruf), je Stelle so lange wie ihre Reservierung.
--   * Punkte verteilt nur die Datenbank, erst beim Abschluss (team_route_settle):
--       - Jede abgehakte Stelle mit Fotos, die nach den bisherigen Regeln punkten kann, bringt 1 Punkt.
--       - Diesen Punkt teilen sich alle Teilnehmenden mit Konto (Host eingeschlossen), außer der Person,
--         die die Stelle gemeldet hat, und außer Personen, die mit dieser meldenden Person schon gepunktet
--         haben (allein oder im Team, in beide Richtungen). Kann niemand punkten, bringt die Stelle keinen Punkt.
--       - Meldung ohne Konto: erst ab 12 Stunden nach der Meldung (wie bisher).
--       - Pro Person Anteile zusammenzählen, auf ganze Punkte abrunden. Den Rest bekommt der Host.
--         Beispiel: 7 Punkte, 3 Personen → Host 3, die anderen je 2 (Entscheidung Simon: pro Stelle, Rest an Host;
--         bewusst so belassen, obwohl ein Host mit Zweitkonten Restpunkte erzeugen kann, 03.12.2026).
--     Beseitigungen einer Team-Route zählen daher nicht direkt als Punkt (cleanups.counts = false);
--     „Ecken“, Veedel-Rangliste und „aktiv“ zählen sie weiter, jede Stelle einmal.
--   * Aktiv: Teilnehmende einer abgeschlossenen Route mit mindestens einer Beseitigung mit Fotos zählen
--     30 Tage lang als aktiv, auch mit 0 Punkten.
--   * Dauerhaft bleiben nur: Punkte und Zahl der Team-Routen je Person (team_totals) und welche Person mit
--     welcher meldenden Person schon gepunktet hat (team_pairs), ohne Route und ohne Zeit. Route, Teilnahme
--     und Anteile werden 31 Tage nach dem Abschluss gelöscht (gebraucht für „aktiv“, 30 Tage).
--   * Vergisst der Host den Abschluss, schließt ein Zeitplan die Route 2 Stunden nach Ablauf ab. Bis dahin
--     gehören Stellen, die der Host abhakt, weiter zur Route (Punkte werden geteilt).
--
-- Setzt 20261203_12 voraus. Test: supabase/tests/team_routen_test.sql
-- Unabhängig geprüft (03.12.2026); umgesetzt: Paar-Regel in beide Richtungen, Sperre gegen gleichzeitiges
-- Abhaken und Abschließen, Host-Konto löschen behält Punkte der anderen (laufende Route wird vorher abgeschlossen), Sperre je Stelle nur so lange wie
-- ihre Reservierung, Speicherfristen, Rundung, nur eigene Reservierungen der Route freigeben, ausgeblendete
-- Stellen nicht zeigen, Team-Routen ohne Beseitigung nicht zählen.

-- ---------------------------------------------------------------------
-- 1. Tabellen (alle ohne Rechte für Browser; Zugriff nur über die Funktionen unten)
-- ---------------------------------------------------------------------
create table public.team_routes (
  id          uuid primary key default gen_random_uuid(),
  host_id     uuid references public.profiles (id) on delete set null,   -- Konto gelöscht: Route bleibt für die anderen
  token_hash  bytea unique,                 -- sha256 des Tokens, nach dem Abschluss gelöscht
  expires_at  timestamptz not null,
  finished_at timestamptz,
  created_at  timestamptz not null default now()
);
create index team_routes_host_idx on public.team_routes (host_id) where finished_at is null;
create index team_routes_finished_idx on public.team_routes (finished_at);

-- Stellen der Route (nur solange sie läuft, beim Abschluss gelöscht). until_at = Ende der Reservierung je Stelle.
create table public.team_route_reports (
  route_id  uuid not null references public.team_routes (id) on delete cascade,
  report_id uuid not null references public.reports (id) on delete cascade,
  pos       int not null,
  until_at  timestamptz not null,
  primary key (route_id, report_id)
);
create index team_route_reports_report_idx on public.team_route_reports (report_id);

-- Teilnahme (für „aktiv“ 30 Tage; 31 Tage nach dem Abschluss gelöscht)
create table public.team_route_members (
  route_id  uuid not null references public.team_routes (id) on delete cascade,
  user_id   uuid not null references public.profiles (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (route_id, user_id)
);
create index team_route_members_user_idx on public.team_route_members (user_id);

-- Anteile je Stelle und Person (Nachvollziehbarkeit; 31 Tage nach dem Abschluss gelöscht)
create table public.team_route_shares (
  route_id    uuid not null references public.team_routes (id) on delete cascade,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  report_id   uuid not null,
  reporter_id uuid references public.profiles (id) on delete set null,   -- Konto gelöscht: ID nicht weiter speichern
  share       numeric not null check (share > 0 and share <= 1),
  primary key (route_id, user_id, report_id)
);

-- Ganze Punkte je Route und Person (für die Antwort an den Host; 31 Tage nach dem Abschluss gelöscht)
create table public.team_route_points (
  route_id uuid not null references public.team_routes (id) on delete cascade,
  user_id  uuid not null references public.profiles (id) on delete cascade,
  punkte   int not null check (punkte >= 0),
  primary key (route_id, user_id)
);

-- Dauerhaft: Summe der Team-Punkte und Zahl der Team-Routen je Person
create table public.team_totals (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  punkte  int not null default 0 check (punkte >= 0),
  routen  int not null default 0 check (routen >= 0)
);

-- Dauerhaft: Person hat mit dieser meldenden Person im Team gepunktet (Paar-Regel), ohne Route und Zeit
create table public.team_pairs (
  user_id     uuid not null references public.profiles (id) on delete cascade,
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  primary key (user_id, reporter_id)
);

alter table public.team_routes        enable row level security;
alter table public.team_route_reports enable row level security;
alter table public.team_route_members enable row level security;
alter table public.team_route_shares  enable row level security;
alter table public.team_route_points  enable row level security;
alter table public.team_totals        enable row level security;
alter table public.team_pairs         enable row level security;
revoke all on public.team_routes, public.team_route_reports, public.team_route_members,
  public.team_route_shares, public.team_route_points, public.team_totals, public.team_pairs
  from anon, authenticated;

-- Beseitigung gehört zu welcher Team-Route? Setzt nur der Trigger (keine Spaltenrechte für Browser).
alter table public.cleanups
  add column team_route_id uuid references public.team_routes (id) on delete set null;
create index cleanups_team_route_idx on public.cleanups (team_route_id) where team_route_id is not null;

-- ---------------------------------------------------------------------
-- 2. Hilfsfunktionen
-- ---------------------------------------------------------------------
-- Laufende Route zu einem Token (abgeschlossene, abgelaufene und solche ohne Host nicht)
create function public.team_route_by_token(p_token text)
returns public.team_routes
language sql
stable
security definer
set search_path = public
as $$
  select t.* from public.team_routes t
  where p_token is not null and length(p_token) = 64
    and t.token_hash = sha256(convert_to(p_token, 'UTF8'))
    and t.finished_at is null and t.expires_at > now() and t.host_id is not null;
$$;

-- Route abschließen und Punkte verteilen. Nur intern (finish_team_route, release_reservations, Zeitplan).
create function public.team_route_settle(p_route uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  rt   record;
  s    record;
  elig uuid[];
  n    int;
  pot  int := 0;
begin
  -- Sperren in derselben Reihenfolge wie beim Abhaken (on_cleanup_insert nimmt zuerst die Konto-Sperre),
  -- sonst könnten sich Abhaken und Abschluss gegenseitig blockieren (Deadlock)
  select * into rt from public.team_routes where id = p_route;
  if rt.id is null or rt.finished_at is not null then
    return;
  end if;
  if rt.host_id is not null then
    perform pg_advisory_xact_lock(hashtext('cleanup:' || rt.host_id::text));
  end if;
  -- wartet auf gerade laufendes Abhaken dieser Route (check_team_route hält „for share“)
  select * into rt from public.team_routes where id = p_route for update;
  if rt.id is null or rt.finished_at is not null then
    return;
  end if;
  update public.team_routes set finished_at = now(), token_hash = null where id = p_route;

  -- Stellen in der Reihenfolge des Abhakens (wichtig für die Paar-Regel innerhalb der Route)
  for s in
    select c.created_at as cleaned, x.id as rid, x.reporter_id, x.created_at as reported
    from public.cleanups c join public.reports x on x.id = c.report_id
    where c.team_route_id = p_route and c.kind in ('fotos', 'nachher')
    order by c.created_at, c.id
  loop
    -- Meldung ohne Konto: erst ab 12 Stunden (wie beim Abhaken allein)
    if s.reporter_id is null and s.reported > s.cleaned - interval '12 hours' then
      continue;
    end if;
    select array_agg(m.user_id) into elig
    from public.team_route_members m
    where m.route_id = p_route
      and m.user_id is distinct from s.reporter_id
      and (s.reporter_id is null or not (
            exists (select 1 from public.cleanups c2 join public.reports x2 on x2.id = c2.report_id
                    where c2.user_id = m.user_id and c2.counts and x2.reporter_id = s.reporter_id)
         or exists (select 1 from public.team_pairs tp
                    where tp.user_id = m.user_id and tp.reporter_id = s.reporter_id)));
    n := coalesce(cardinality(elig), 0);
    if n = 0 then
      continue;
    end if;
    pot := pot + 1;
    insert into public.team_route_shares (route_id, user_id, report_id, reporter_id, share)
    select p_route, u, s.rid, s.reporter_id, 1.0 / n from unnest(elig) u;
    if s.reporter_id is not null then
      insert into public.team_pairs (user_id, reporter_id)
      select u, s.reporter_id from unnest(elig) u
      on conflict do nothing;
    end if;
  end loop;

  -- Ganze Punkte je Person: abrunden (vorher auf 12 Stellen runden, damit ⅓ + ⅓ + ⅓ = 1 bleibt)
  insert into public.team_route_points (route_id, user_id, punkte)
  select p_route, m.user_id, floor(round(coalesce(sum(sh.share), 0), 12))::int
  from public.team_route_members m
  left join public.team_route_shares sh on sh.route_id = p_route and sh.user_id = m.user_id
  where m.route_id = p_route
  group by m.user_id;
  -- Rest an den Host (ist das Host-Konto gelöscht, verfällt der Rest)
  if rt.host_id is not null then
    update public.team_route_points
    set punkte = punkte + greatest(0, pot - (select coalesce(sum(punkte), 0) from public.team_route_points where route_id = p_route))
    where route_id = p_route and user_id = rt.host_id;
  end if;

  -- Dauerhafte Summen: Punkte; Team-Route zählt nur mit mindestens zwei Personen und einer Beseitigung mit Fotos
  insert into public.team_totals (user_id, punkte, routen)
  select tp.user_id, tp.punkte,
         case when (select count(*) from public.team_route_members where route_id = p_route) >= 2
                and exists (select 1 from public.cleanups c where c.team_route_id = p_route and c.kind in ('fotos', 'nachher'))
              then 1 else 0 end
  from public.team_route_points tp where tp.route_id = p_route
    and (tp.punkte > 0 or (select count(*) from public.team_route_members where route_id = p_route) >= 2
                          and exists (select 1 from public.cleanups c where c.team_route_id = p_route and c.kind in ('fotos', 'nachher')))
  on conflict (user_id) do update
    set punkte = team_totals.punkte + excluded.punkte, routen = team_totals.routen + excluded.routen;

  -- Nur die noch laufenden Reservierungen dieser Route freigeben (abgelaufene räumt der Zeitplan; sonst
  -- könnte der Abschluss mit einem fremden Konto kollidieren, das gerade eine abgelaufene Stelle abhakt),
  -- dann die Stellen der Route löschen
  delete from public.reservations r
  using public.team_route_reports tr
  where tr.route_id = p_route and r.report_id = tr.report_id and r.user_id = rt.host_id
    and r.expires_at > now();
  delete from public.team_route_reports where route_id = p_route;
end;
$$;

-- Zeitplan: abgelaufene Routen einzeln abschließen (ein Fehler hält die anderen nicht auf),
-- Routen 31 Tage nach dem Abschluss löschen (Teilnahme, Anteile, Punkte je Route; Summen bleiben)
create function public.team_routes_maintain()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  rid uuid;
begin
  -- 2 Stunden Nachfrist: unterwegs bleibt alles im Browser, abgehakt wird am Ende (auch kurz nach Ablauf)
  for rid in select id from public.team_routes where finished_at is null and expires_at <= now() - interval '2 hours' loop
    begin
      perform public.team_route_settle(rid);
    exception when others then
      raise warning 'team_route_settle % fehlgeschlagen: %', rid, sqlerrm;
    end;
  end loop;
  -- Rückfall, falls ein Abschluss dauerhaft scheitert: Link und Stellen nach 2 Tagen löschen,
  -- die ganze Route nach 31 Tagen (Speicherfristen der Datenschutzerklärung gelten auch dann)
  update public.team_routes set token_hash = null
  where finished_at is null and expires_at < now() - interval '2 days' and token_hash is not null;
  delete from public.team_route_reports tr using public.team_routes t
  where t.id = tr.route_id and t.finished_at is null and t.expires_at < now() - interval '2 days';
  delete from public.team_routes where finished_at is null and expires_at < now() - interval '31 days';
  delete from public.team_routes where finished_at < now() - interval '31 days';
end;
$$;

-- Löscht der Host sein Konto, wird seine laufende Route vorher abgeschlossen. Sonst würden seine
-- Beseitigungen mit dem Konto gelöscht, bevor die anderen ihre Punkte bekommen.
create function public.team_route_host_deleted()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  rid uuid;
begin
  for rid in select id from public.team_routes where host_id = old.id and finished_at is null loop
    perform public.team_route_settle(rid);
  end loop;
  return old;
end;
$$;

create trigger profile_team_route_settle
  before delete on public.profiles
  for each row execute function public.team_route_host_deleted();

-- ---------------------------------------------------------------------
-- 3. Funktionen für die Seite
-- ---------------------------------------------------------------------
-- Route speichern: Stellen reservieren (Regeln wie reserve_reports) und Einladungslink erzeugen.
-- Eine laufende Route desselben Kontos wird vorher abgeschlossen (eine Route pro Konto).
create function public.create_team_route(p_ids uuid[])
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  uid     uuid := (select auth.uid());
  v_token text;
  v_until timestamptz;
  v_route uuid;
  v_rows  json;
  v_ids   uuid[];
  v_untils timestamptz[];
  old     uuid;
begin
  if uid is null then
    raise exception 'login';
  end if;
  -- Gleichzeitige Aufrufe desselben Kontos nacheinander (sonst zwei laufende Routen); dieselbe Sperre wie
  -- reserve_reports, innerhalb einer Transaktion wiedereintrittsfähig
  perform pg_advisory_xact_lock(hashtext('reserve:' || uid::text));
  for old in select id from public.team_routes where host_id = uid and finished_at is null loop
    perform public.team_route_settle(old);
  end loop;

  -- Reservieren mit den bisherigen Regeln (höchstens 20, Tagesende/12 Stunden, 40 pro Tag …)
  select coalesce(array_agg(r.rid), '{}'::uuid[]), coalesce(array_agg(r.until_at), '{}'::timestamptz[]),
         coalesce(json_agg(json_build_object('rid', r.rid, 'until_at', r.until_at)), '[]'::json), max(r.until_at)
  into v_ids, v_untils, v_rows, v_until
  from public.reserve_reports(p_ids) r;
  if v_until is null then
    return json_build_object('ids', v_rows);   -- keine Stelle frei: keine Route
  end if;

  v_token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  insert into public.team_routes (host_id, token_hash, expires_at)
  values (uid, sha256(convert_to(v_token, 'UTF8')), v_until)
  returning id into v_route;
  insert into public.team_route_reports (route_id, report_id, pos, until_at)
  select v_route, x.rid, coalesce(array_position(p_ids, x.rid), 0), x.until_at
  from unnest(v_ids, v_untils) as x (rid, until_at);
  insert into public.team_route_members (route_id, user_id) values (v_route, uid);

  return json_build_object('route_id', v_route, 'token', v_token, 'until', v_until, 'ids', v_rows);
end;
$$;

-- Route zum Link ansehen (mit und ohne Konto). Verrät nicht, wer Host oder Teilnehmende sind.
create function public.team_route_info(p_token text)
returns json
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  rt  public.team_routes;
  uid uuid := (select auth.uid());
begin
  rt := public.team_route_by_token(p_token);
  if rt.id is null then
    raise exception 'token';
  end if;
  return json_build_object(
    'expires_at', rt.expires_at,
    'members',    (select count(*) from public.team_route_members where route_id = rt.id),
    'is_host',    uid is not null and rt.host_id = uid,
    'is_member',  uid is not null and exists (select 1 from public.team_route_members
                                              where route_id = rt.id and user_id = uid),
    -- nur Stellen, die auch auf der Karte öffentlich sind (keine ausgeblendeten)
    'spots', coalesce((
      select json_agg(json_build_object(
               'id', x.id, 'pos', tr.pos, 'lat', x.lat, 'lng', x.lng, 'category', x.category,
               'stadtteil', x.stadtteil, 'photo', x.photo_path is not null,
               'done', x.status not in ('open', 'marked')) order by tr.pos)
      from public.team_route_reports tr join public.reports x on x.id = tr.report_id
      where tr.route_id = rt.id and x.status in ('open', 'marked', 'depot', 'cleaned')), '[]'::json)
  );
end;
$$;

-- Beitreten (nur mit Konto)
create function public.join_team_route(p_token text)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  rt  public.team_routes;
  uid uuid := (select auth.uid());
begin
  if uid is null then
    raise exception 'login';
  end if;
  rt := public.team_route_by_token(p_token);
  if rt.id is null then
    raise exception 'token';
  end if;
  -- gleichzeitige Beitritte nacheinander; danach erneut prüfen (Route könnte inzwischen abgeschlossen sein)
  perform 1 from public.team_routes where id = rt.id and finished_at is null and expires_at > now() for update;
  if not found then
    raise exception 'token';
  end if;
  if not exists (select 1 from public.team_route_members where route_id = rt.id and user_id = uid)
     and (select count(*) from public.team_route_members where route_id = rt.id) >= 20 then
    raise exception 'full';
  end if;
  insert into public.team_route_members (route_id, user_id) values (rt.id, uid) on conflict do nothing;
  return public.team_route_info(p_token);
end;
$$;

-- Route abschließen (nur Host). Gibt die eigenen Punkte aus dieser Route zurück.
create function public.finish_team_route(p_route uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
begin
  if uid is null then
    raise exception 'login';
  end if;
  if not exists (select 1 from public.team_routes where id = p_route and host_id = uid) then
    raise exception 'not_host';
  end if;
  perform public.team_route_settle(p_route);
  return coalesce((select punkte from public.team_route_points where route_id = p_route and user_id = uid), 0);
end;
$$;

-- Reservierungen freigeben schließt eine laufende Route des Kontos ab (sonst sperrte die Route Stellen,
-- die auf der Karte schon frei aussehen). Reservieren geht nur noch über create_team_route.
create or replace function public.release_reservations()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  old uuid;
begin
  if (select auth.uid()) is null then
    raise exception 'login';
  end if;
  perform pg_advisory_xact_lock(hashtext('reserve:' || (select auth.uid())::text));
  for old in select id from public.team_routes where host_id = (select auth.uid()) and finished_at is null loop
    perform public.team_route_settle(old);
  end loop;
  delete from public.reservations where user_id = (select auth.uid());
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Abhaken
-- ---------------------------------------------------------------------
-- 4a. Paar-Regel auch nach Team-Punkten: unverändert aus 20261202_8, nur die Bedingung für counts ergänzt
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

  if new.kind is null or new.kind not in ('fotos', 'nachher', 'ohne_foto', 'fake') then
    raise exception 'kind';
  end if;

  -- Höchstens 20 Beseitigungen pro Person und Tag (alle Arten)
  if (select count(*) from public.cleanups
      where user_id = new.user_id and created_at > now() - interval '1 day') >= 20 then
    raise exception 'limit';
  end if;

  -- Ohne Foto und Fake: zusammen höchstens 10 pro Person und Tag
  if new.kind in ('ohne_foto', 'fake') and (
    select count(*) from public.cleanups
    where user_id = new.user_id and kind in ('ohne_foto', 'fake')
      and created_at > now() - interval '1 day') >= 10 then
    raise exception 'limit_nofoto';
  end if;

  select photo_key::text, stadtteil into key, home from public.profiles where id = new.user_id;
  if key is null then
    raise exception 'photo';
  end if;

  select id, status, stadtteil, reporter_id, created_at, photo_path into r
  from public.reports where id = new.report_id for update;
  if r.id is null or r.status not in ('open', 'marked') then
    raise exception 'not_open';
  end if;

  if new.kind in ('ohne_foto', 'fake') then
    -- Nur Meldungen ohne Foto dürfen ohne Foto abgehakt werden
    if r.photo_path is not null then
      raise exception 'needs_photo';
    end if;
    new.before_photo_path := null;
    new.after_photo_path  := null;
    if new.kind = 'fake' then
      new.disposal := null;
    elsif new.disposal is null then
      raise exception 'disposal';
    end if;

  else
    if new.disposal is null then
      raise exception 'disposal';
    end if;

    if new.kind = 'nachher' then
      -- Das Meldefoto ist das Vorher-Foto. Es muss wirklich hochgeladen sein.
      if r.photo_path is null
         or not exists (select 1 from storage.objects o
                        where o.bucket_id = 'photos' and o.name = r.photo_path) then
        raise exception 'no_report_photo';
      end if;
      new.before_photo_path := r.photo_path;
    else
      -- fotos: eigenes Vorher-Foto, wirklich hochgeladen, im eigenen Ordner
      if split_part(new.before_photo_path, '/', 1) <> key
         or not exists (select 1 from storage.objects o where o.bucket_id = 'photos'
                        and o.name = new.before_photo_path and o.owner_id = new.user_id::text)
         or exists (select 1 from public.reports x where x.photo_path = new.before_photo_path) then
        raise exception 'photo';
      end if;
    end if;

    -- Nachher-Foto: immer eigenes, wirklich hochgeladen, im eigenen Ordner, kein Meldefoto
    if new.after_photo_path is null
       or new.after_photo_path = new.before_photo_path
       or split_part(new.after_photo_path, '/', 1) <> key
       or not exists (select 1 from storage.objects o where o.bucket_id = 'photos'
                      and o.name = new.after_photo_path and o.owner_id = new.user_id::text)
       or exists (select 1 from public.reports x where x.photo_path = new.after_photo_path) then
      raise exception 'photo';
    end if;
  end if;

  -- Punkte-Veedel: nur das eigene (Profil) oder das des Fundorts, sonst Fundort
  if new.stadtteil is null
     or (new.stadtteil is distinct from home and new.stadtteil is distinct from r.stadtteil) then
    new.stadtteil := coalesce(r.stadtteil, home);
  end if;

  -- Bringt diese Beseitigung einen Punkt?
  --  * nur mit Fotos (fotos oder nachher)
  --  * nie für die eigene Meldung
  --  * Meldung ohne Konto: erst, wenn sie mindestens 12 Stunden alt ist
  --  * pro Paar aus Melder und Beseitiger nur einmal, auch wenn das Paar schon im Team gepunktet hat
  new.counts := case
    when new.kind not in ('fotos', 'nachher') then false
    when r.reporter_id = new.user_id then false
    when r.reporter_id is null then r.created_at <= now() - interval '12 hours'
    else not exists (
      select 1 from public.cleanups c join public.reports x on x.id = c.report_id
      where c.user_id = new.user_id and c.counts and x.reporter_id = r.reporter_id)
    and not exists (
      select 1 from public.team_pairs tp
      where tp.user_id = new.user_id and tp.reporter_id = r.reporter_id)
  end;

  update public.reports
  set status     = case
                     when new.kind = 'fake'       then 'hidden'
                     when new.disposal = 'depot'  then 'depot'
                     else 'cleaned'
                   end::public.report_status,
      cleaned_at = case when new.kind = 'fake' or new.disposal = 'depot' then null else now() end,
      marked_at  = null
  where id = new.report_id;

  new.created_at := now();
  new.picked_up_at := null;
  return new;
end;
$$;

-- 4b. Stellen einer laufenden Route nur durch den Host; Punkte erst beim Abschluss.
--     Trigger-Name nach cleanup_before_insert und cleanup_reservation_check: Postgres ruft BEFORE-Trigger
--     in alphabetischer Reihenfolge auf, counts ist hier schon gesetzt.
--     „for share“: Läuft gleichzeitig der Abschluss, wartet dieser auf das Abhaken (sonst ginge der Punkt
--     verloren); ist die Route danach schon abgeschlossen, zählt das Abhaken wie allein.
create function public.check_team_route()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  rt record;
begin
  -- Host: Stelle gehört zur Route, solange diese nicht abgeschlossen ist (auch kurz nach Ablauf,
  -- abgehakt wird am Ende). Andere: gesperrt nur, solange die Reservierung der Stelle läuft.
  select t.id, t.host_id, (tr.until_at > now() and t.expires_at > now()) as gesperrt into rt
  from public.team_routes t join public.team_route_reports tr on tr.route_id = t.id
  where tr.report_id = new.report_id and t.finished_at is null and t.host_id is not null
  order by t.created_at desc
  limit 1
  for share of t;
  if rt.id is null or (rt.host_id <> new.user_id and not rt.gesperrt) then
    new.team_route_id := null;
    return new;
  end if;
  if rt.host_id <> new.user_id then
    raise exception 'route';
  end if;
  new.team_route_id := rt.id;
  new.counts := false;   -- Punkte verteilt team_route_settle beim Abschluss
  return new;
end;
$$;

create trigger cleanup_team_route
  before insert on public.cleanups
  for each row execute function public.check_team_route();

-- ---------------------------------------------------------------------
-- 5. Zahlen: aktiv mit Teilnehmenden, Profil mit Team-Punkten
-- ---------------------------------------------------------------------
create or replace function public.get_stats()
returns json
language sql
stable
security definer
set search_path = public
as $$
  select json_build_object(
    'open',       (select count(*) from reports where status in ('open', 'marked')),
    'clean_week', (select count(*) from cleanups
                   where kind <> 'fake' and created_at > now() - interval '7 days'),
    -- aktiv = mindestens eine bestätigte Beseitigung (mit Fotos) in 30 Tagen,
    -- selbst oder als Teilnehmende einer abgeschlossenen Team-Route
    'active',     (select count(*) from (
                     select user_id from cleanups
                     where kind in ('fotos', 'nachher') and created_at > now() - interval '30 days'
                     union
                     select m.user_id from team_route_members m
                     join team_routes t on t.id = m.route_id and t.finished_at is not null
                     where exists (select 1 from cleanups c where c.team_route_id = t.id
                                   and c.kind in ('fotos', 'nachher') and c.created_at > now() - interval '30 days')
                   ) a),
    'reported',   (select count(*) from reports where status <> 'hidden'),
    'cleaned',    (select count(*) from cleanups where kind <> 'fake')
  );
$$;

create or replace function public.refresh_veedel_aktive()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  heute date := (now() at time zone 'Europe/Berlin')::date;
  ab    timestamptz := ((heute - 30)::timestamp) at time zone 'Europe/Berlin';
  bis   timestamptz := (heute::timestamp) at time zone 'Europe/Berlin';
begin
  -- 30 volle Kalendertage bis gestern; heutige Beseitigungen zählen erst morgen
  delete from veedel_aktive where true;
  insert into veedel_aktive (stadtteil, aktive, stand)
  select p.stadtteil, count(*), heute
  from profiles p
  where p.stadtteil is not null
    and (exists (select 1 from cleanups c
                 where c.user_id = p.id and c.kind in ('fotos', 'nachher')
                   and c.created_at >= ab and c.created_at < bis)
      or exists (select 1 from team_route_members m
                 join team_routes t on t.id = m.route_id and t.finished_at is not null
                 join cleanups c on c.team_route_id = t.id
                 where m.user_id = p.id and c.kind in ('fotos', 'nachher')
                   and c.created_at >= ab and c.created_at < bis))
  group by p.stadtteil;
end;
$$;

create or replace function public.my_profile()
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
    where c.user_id = me.uid and c.kind <> 'fake'
  ),
  team as (
    select coalesce((select tt.punkte from team_totals tt where tt.user_id = me.uid), 0) as punkte,
           coalesce((select tt.routen from team_totals tt where tt.user_id = me.uid), 0) as routen
    from me
  )
  select json_build_object(
    'display_name', p.display_name,
    'stadtteil',    p.stadtteil,
    'honor',        p.honor,
    'photo_key',    p.photo_key,
    'ecken',        (select count(*) from mine),
    'punkte',       (select count(*) from mine where zaehlt) + (select punkte from team),
    'team_punkte',  (select punkte from team),
    'team_routen',  (select routen from team),
    'disposal',     coalesce((select json_object_agg(disposal, n)
                              from (select disposal, count(*) n from mine group by disposal) d), '{}'::json),
    'veedel',       coalesce((select json_agg(json_build_object('name', stadtteil, 'punkte', n) order by n desc)
                              from (select stadtteil, count(*) n from mine where zaehlt group by stadtteil) v), '[]'::json)
  )
  from profiles p, me
  where p.id = me.uid;
$$;

-- ---------------------------------------------------------------------
-- 6. Zeitplan
-- ---------------------------------------------------------------------
select cron.schedule('team-routes', '*/15 * * * *', $$select public.team_routes_maintain()$$);

-- ---------------------------------------------------------------------
-- 7. Rechte
-- ---------------------------------------------------------------------
revoke execute on function public.team_route_by_token(text), public.team_route_settle(uuid),
  public.team_routes_maintain(), public.team_route_host_deleted(), public.create_team_route(uuid[]), public.team_route_info(text),
  public.join_team_route(text), public.finish_team_route(uuid), public.check_team_route(),
  public.release_reservations(), public.on_cleanup_insert(), public.get_stats(),
  public.refresh_veedel_aktive(), public.my_profile() from public, anon, authenticated;
-- Reservieren nur noch über create_team_route (jede Route hat einen Link)
revoke execute on function public.reserve_reports(uuid[]) from public, anon, authenticated;
grant execute on function public.team_route_info(text) to anon, authenticated;
grant execute on function public.create_team_route(uuid[]), public.join_team_route(text),
  public.finish_team_route(uuid), public.release_reservations(), public.my_profile() to authenticated;
grant execute on function public.get_stats() to anon, authenticated;
