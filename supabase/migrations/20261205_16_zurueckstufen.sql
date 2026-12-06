-- Clean Veedel – Beseitigung zurückstufen („Hier ist nicht sauber“) (Entscheidung Simon, 04.12.2026)
--
--   * Bei einer beseitigten Stelle (status cleaned, also innerhalb der 7 Tage bis zur Archivierung) kann jedes
--     Konto melden, dass sie nicht sauber ist: Pflicht-Foto der Stelle, wie sie jetzt aussieht, optional Text
--     (Wortfilter). Höchstens 10 solcher Meldungen pro Konto in 24 Stunden. Eintragen nur über dispute_cleanup().
--   * Nicht mitstimmen dürfen: wer abgehakt hat, bei Team-Routen alle Teilnehmenden der Route, und wer die
--     Meldung erstellt hat (Fehler 'own'). Jedes Konto nur einmal je Beseitigung (Fehler 'already').
--   * Nach der ersten Meldung bleibt die Stelle grün („wird geprüft“). Mit der zweiten Meldung eines anderen
--     Kontos wird zurückgestuft:
--       - Die Beseitigung bekommt demoted_at (bleibt mit Fotos erhalten, wird nicht gelöscht).
--       - Die Meldung ist wieder offen (status open; Gefahr bleibt über reports.danger gelb).
--       - Punkte dieser Beseitigung fallen weg: Profilpunkte zählen nur Beseitigungen ohne demoted_at.
--         Team-Route: Anteile dieser Stelle zählen nicht mehr, Punkte je Person werden neu berechnet
--         (team_route_recount), die Differenz wird von team_totals abgezogen. Das gilt in beide Richtungen
--         (restore_demotion rechnet wieder hinzu).
--       - Sie zählt nicht mehr für Rangliste, „Ecken sauber“ und „aktiv“ (alle Zählungen filtern demoted_at).
--         Teilnehmende einer Team-Route sind durch diese Route nicht mehr aktiv, wenn sie sonst keine gültige
--         Beseitigung im Zeitraum haben. Zählt die Route danach nicht mehr als Team-Route (keine Beseitigung mit
--         Fotos übrig), sinkt auch „an X Team-Routen teilgenommen“.
--       - Die Paar-Regel (Melder/Beseitiger) bleibt bestehen: eine zurückgestufte Beseitigung gibt das Paar
--         nicht wieder frei (vorsichtig, gegen Ausprobieren).
--   * Danach kann die Meldung wie jede offene erweitert und neu abgehakt werden. Wer zurückgestuft wurde,
--     darf dieselbe Stelle erst nach 24 Stunden erneut abhaken (Fehler 'demoted_wait').
--   * Dafür darf es pro Meldung mehrere Beseitigungen geben, aber höchstens eine gültige (ohne demoted_at).
--   * Wiederherstellen nur im SQL Editor: select public.restore_demotion('<report-id>');
--     Geht nur, solange die Meldung offen ist und noch nicht neu abgehakt wurde. Löscht die
--     „Nicht sauber“-Meldungen dieser Beseitigung (sonst würde eine weitere sofort wieder zurückstufen).
--
-- Außerdem:
--   * Fake-Hinweise (flags, Migration _15) zählen beim Abhaken zur Grenze „ohne Foto und Fake: 10 pro Tag“.
--   * Fotos dürfen nirgends doppelt vorkommen (photo_in_use, jetzt auch „Nicht sauber“-Fotos).
--   * Speicherfristen: Texte von Ergänzungen und „Nicht sauber“ werden mit dem Archivieren der Meldung gelöscht
--     (wie die Beschreibung). Das Konto bei Ergänzungen nach 2 Tagen, bei „Nicht sauber“ 2 Tage nachdem die
--     Abstimmung vorbei ist (zurückgestuft oder Meldung nicht mehr grün). Fake-Hinweise (flags) 2 Tage, nachdem
--     die Meldung beseitigt, Depot oder archiviert ist (vorher blieben sie bei archivierten Meldungen für immer).
--
-- Setzt 20261205_15 voraus. Test: supabase/tests/zurueckstufen_test.sql

-- ---------------------------------------------------------------------
-- 1. Mehrere Beseitigungen pro Meldung, höchstens eine gültige
-- ---------------------------------------------------------------------
alter table public.cleanups add column demoted_at timestamptz;

alter table public.cleanups drop constraint cleanups_report_id_key;
create unique index cleanups_report_active_uq on public.cleanups (report_id) where demoted_at is null;
create index cleanups_report_idx on public.cleanups (report_id);

-- Bei „nur Nachher-Foto“ ist das Meldefoto das Vorher-Foto. Nach dem Zurückstufen wird es beim neuen Abhaken
-- wieder Vorher-Foto. Deshalb nur unter den gültigen Beseitigungen eindeutig; dass kein fremdes oder schon
-- benutztes Foto genommen wird, prüft on_cleanup_insert (photo_in_use).
drop index public.cleanups_before_photo_uq;
create unique index cleanups_before_photo_uq on public.cleanups (before_photo_path) where demoted_at is null;

-- Team-Route zählt als Team-Route (für team_totals.routen)? Merkt sich der Abschluss, damit ein Zurückstufen
-- die Zahl richtig ändern kann.
alter table public.team_routes add column counted boolean;
update public.team_routes t set counted =
  (select count(*) from public.team_route_members m where m.route_id = t.id) >= 2
  and exists (select 1 from public.cleanups c where c.team_route_id = t.id and c.kind in ('fotos', 'nachher'))
where t.finished_at is not null;

grant select (id, demoted_at) on public.cleanups to anon, authenticated;

-- ---------------------------------------------------------------------
-- 2. „Nicht sauber“-Meldungen
-- ---------------------------------------------------------------------
create table public.cleanup_disputes (
  id          uuid primary key default gen_random_uuid(),
  cleanup_id  uuid not null references public.cleanups (id) on delete cascade,
  user_id     uuid references public.profiles (id) on delete set null,   -- nicht lesbar, später gelöscht
  photo_path  text not null unique,
  note        text check (char_length(note) between 1 and 500),
  created_at  timestamptz not null default now(),
  unique (cleanup_id, user_id)
);
create index cleanup_disputes_user_idx on public.cleanup_disputes (user_id, created_at) where user_id is not null;

alter table public.cleanup_disputes enable row level security;
revoke all on public.cleanup_disputes from anon, authenticated;
grant select (id, cleanup_id, photo_path, note, created_at) on public.cleanup_disputes to anon, authenticated;
create policy "Nicht-sauber-Meldungen sichtbarer Stellen sind lesbar" on public.cleanup_disputes
  for select using (exists (select 1 from public.cleanups c join public.reports r on r.id = c.report_id
                            where c.id = cleanup_id));

create or replace function public.photo_in_use(p text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.reports where photo_path = p)
      or exists (select 1 from public.cleanups where before_photo_path = p or after_photo_path = p)
      or exists (select 1 from public.report_additions where photo_path = p)
      or exists (select 1 from public.cleanup_disputes where photo_path = p);
$$;

-- ---------------------------------------------------------------------
-- 3. Team-Routen: Abschluss ohne zurückgestufte Stellen, Neuberechnung
-- ---------------------------------------------------------------------
-- Unverändert aus 20261203_13 bis auf: zurückgestufte Beseitigungen zählen nicht; counted wird gesetzt.
create or replace function public.team_route_settle(p_route uuid)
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
  q    boolean;
begin
  select * into rt from public.team_routes where id = p_route;
  if rt.id is null or rt.finished_at is not null then
    return;
  end if;
  if rt.host_id is not null then
    perform pg_advisory_xact_lock(hashtext('cleanup:' || rt.host_id::text));
  end if;
  select * into rt from public.team_routes where id = p_route for update;
  if rt.id is null or rt.finished_at is not null then
    return;
  end if;

  q := (select count(*) from public.team_route_members where route_id = p_route) >= 2
       and exists (select 1 from public.cleanups c where c.team_route_id = p_route
                   and c.kind in ('fotos', 'nachher') and c.demoted_at is null);
  update public.team_routes set finished_at = now(), token_hash = null, counted = q where id = p_route;

  for s in
    select c.created_at as cleaned, x.id as rid, x.reporter_id, x.created_at as reported
    from public.cleanups c join public.reports x on x.id = c.report_id
    where c.team_route_id = p_route and c.kind in ('fotos', 'nachher') and c.demoted_at is null
    order by c.created_at, c.id
  loop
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

  insert into public.team_route_points (route_id, user_id, punkte)
  select p_route, m.user_id, floor(round(coalesce(sum(sh.share), 0), 12))::int
  from public.team_route_members m
  left join public.team_route_shares sh on sh.route_id = p_route and sh.user_id = m.user_id
  where m.route_id = p_route
  group by m.user_id;
  if rt.host_id is not null then
    update public.team_route_points
    set punkte = punkte + greatest(0, pot - (select coalesce(sum(punkte), 0) from public.team_route_points where route_id = p_route))
    where route_id = p_route and user_id = rt.host_id;
  end if;

  insert into public.team_totals (user_id, punkte, routen)
  select tp.user_id, tp.punkte, case when q then 1 else 0 end
  from public.team_route_points tp where tp.route_id = p_route and (tp.punkte > 0 or q)
  on conflict (user_id) do update
    set punkte = team_totals.punkte + excluded.punkte, routen = team_totals.routen + excluded.routen;

  delete from public.reservations r
  using public.team_route_reports tr
  where tr.route_id = p_route and r.report_id = tr.report_id and r.user_id = rt.host_id
    and r.expires_at > now();
  delete from public.team_route_reports where route_id = p_route;
end;
$$;

-- Punkte einer abgeschlossenen Route neu berechnen, nachdem eine ihrer Beseitigungen zurückgestuft
-- (oder wiederhergestellt) wurde. Gleiche Regeln wie beim Abschluss: Anteile je Person zusammenzählen,
-- abrunden, Rest an den Host. Die Differenz zu vorher wird auf team_totals übertragen.
-- Laufende Routen: nichts zu tun, der Abschluss lässt zurückgestufte Beseitigungen ohnehin weg.
create function public.team_route_recount(p_route uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  rt    record;
  pot   int;
  q     boolean;
  u     record;
  users uuid[];
  alt   int[];
  neu   int[];
  i     int;
  delta int;
begin
  select * into rt from public.team_routes where id = p_route for update;
  if rt.id is null or rt.finished_at is null then
    return;
  end if;

  -- Zu verteilende Punkte: Summe der noch vorhandenen Anteile an Stellen, deren Beseitigung noch gilt
  -- (je Stelle zusammen 1). Anteile gelöschter Konten sind weg und gehen so nicht als Rest an den Host.
  select floor(round(coalesce(sum(sh.share), 0), 9))::int into pot
  from public.team_route_shares sh
  where sh.route_id = p_route
    and exists (select 1 from public.cleanups c where c.team_route_id = p_route and c.report_id = sh.report_id
                and c.kind in ('fotos', 'nachher') and c.demoted_at is null);

  select array_agg(tp.user_id order by tp.user_id), array_agg(tp.punkte order by tp.user_id),
         array_agg(floor(round(coalesce((
           select sum(sh.share) from public.team_route_shares sh
           where sh.route_id = p_route and sh.user_id = tp.user_id
             and exists (select 1 from public.cleanups c where c.team_route_id = p_route and c.report_id = sh.report_id
                         and c.kind in ('fotos', 'nachher') and c.demoted_at is null)), 0), 12))::int order by tp.user_id)
  into users, alt, neu
  from public.team_route_points tp where tp.route_id = p_route;

  if users is not null then
    -- Rest an den Host
    i := array_position(users, rt.host_id);
    if i is not null then
      neu[i] := neu[i] + greatest(0, pot - (select sum(x) from unnest(neu) x));
    end if;
    for i in 1 .. cardinality(users) loop
      delta := neu[i] - alt[i];
      continue when delta = 0;
      update public.team_route_points set punkte = neu[i] where route_id = p_route and user_id = users[i];
      update public.team_totals set punkte = greatest(0, punkte + delta) where user_id = users[i];
      if not found and delta > 0 then
        insert into public.team_totals (user_id, punkte, routen) values (users[i], delta, 0);
      end if;
    end loop;
  end if;

  -- Zählt die Route noch als Team-Route?
  q := (select count(*) from public.team_route_members where route_id = p_route) >= 2
       and exists (select 1 from public.cleanups c where c.team_route_id = p_route
                   and c.kind in ('fotos', 'nachher') and c.demoted_at is null);
  if q is distinct from coalesce(rt.counted, false) then
    for u in select m.user_id from public.team_route_members m where m.route_id = p_route loop
      update public.team_totals set routen = greatest(0, routen + case when q then 1 else -1 end)
      where user_id = u.user_id;
      if not found and q then
        insert into public.team_totals (user_id, punkte, routen) values (u.user_id, 0, 1);
      end if;
    end loop;
    update public.team_routes set counted = q where id = p_route;
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Zurückstufen
-- ---------------------------------------------------------------------
-- Intern: Beseitigung zurückstufen, Meldung wieder öffnen, Team-Punkte neu rechnen
create function public.cleanup_demote(p_cleanup uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  c record;
begin
  update public.cleanups set demoted_at = now()
  where id = p_cleanup and demoted_at is null
  returning id, report_id, team_route_id into c;
  if c.id is null then
    return;
  end if;
  update public.reports set status = 'open', cleaned_at = null, marked_at = null
  where id = c.report_id and status = 'cleaned';
  if c.team_route_id is not null then
    perform public.team_route_recount(c.team_route_id);
  end if;
end;
$$;

create function public.dispute_cleanup(p_report uuid, p_photo text, p_note text default null)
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
  if n >= 2 then
    perform public.cleanup_demote(c.id);
    return 'demoted';
  end if;
  return 'pending';
end;
$$;

-- Wiederherstellen (nur im SQL Editor): select public.restore_demotion('<report-id>');
create function public.restore_demotion(p_report uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  c record;
begin
  perform 1 from public.reports where id = p_report and status in ('open', 'marked') for update;
  if not found or exists (select 1 from public.cleanups where report_id = p_report and demoted_at is null) then
    raise exception 'not_open';       -- schon neu abgehakt, ausgeblendet oder archiviert
  end if;
  select id, team_route_id into c from public.cleanups
  where report_id = p_report and demoted_at is not null
  order by demoted_at desc limit 1;
  if c.id is null then
    raise exception 'not_demoted';
  end if;
  delete from public.cleanup_disputes where cleanup_id = c.id;
  update public.cleanups set demoted_at = null where id = c.id;
  update public.reports set status = 'cleaned', cleaned_at = now(), marked_at = null where id = p_report;
  delete from public.reservations where report_id = p_report;
  if c.team_route_id is not null then
    perform public.team_route_recount(c.team_route_id);
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- 5. Abhaken: wie 20261203_13, ergänzt um Fake-Hinweise in der Tagesgrenze, photo_in_use und 24-h-Sperre
-- ---------------------------------------------------------------------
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

  -- Ohne Foto und Fake (auch Fake-Hinweise bei Meldungen mit Foto): zusammen höchstens 10 pro Person und Tag
  if new.kind in ('ohne_foto', 'fake') and (
    (select count(*) from public.cleanups
     where user_id = new.user_id and kind in ('ohne_foto', 'fake')
       and created_at > now() - interval '1 day')
    + (select count(*) from public.flags
       where user_id = new.user_id and reason = 'fake' and created_at > now() - interval '1 day')) >= 10 then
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

  -- Wer an dieser Stelle zurückgestuft wurde, wartet 24 Stunden
  if exists (select 1 from public.cleanups c
             where c.report_id = new.report_id and c.user_id = new.user_id
               and c.demoted_at > now() - interval '24 hours') then
    raise exception 'demoted_wait';
  end if;

  if new.kind in ('ohne_foto', 'fake') then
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
      -- fotos: eigenes Vorher-Foto, wirklich hochgeladen, im eigenen Ordner, noch nirgends benutzt
      if new.before_photo_path is null
         or new.before_photo_path = new.after_photo_path
         or not public.photo_ok(new.before_photo_path, new.user_id) then
        raise exception 'photo';
      end if;
    end if;

    -- Nachher-Foto: immer eigenes, wirklich hochgeladen, im eigenen Ordner, noch nirgends benutzt
    if new.after_photo_path is null
       or new.after_photo_path = new.before_photo_path
       or not public.photo_ok(new.after_photo_path, new.user_id) then
      raise exception 'photo';
    end if;
  end if;

  if new.stadtteil is null
     or (new.stadtteil is distinct from home and new.stadtteil is distinct from r.stadtteil) then
    new.stadtteil := coalesce(r.stadtteil, home);
  end if;

  -- Punkte: wie bisher. Die Paar-Regel zählt auch zurückgestufte Beseitigungen (gibt das Paar nicht frei).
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
  new.demoted_at := null;
  return new;
end;
$$;

-- Depot abgeholt: nur die gültige Beseitigung (sonst bekäme auch eine alte, zurückgestufte die Abholung)
create or replace function public.mark_picked_up(p_report uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  tagesbeginn timestamptz := date_trunc('day', now() at time zone 'Europe/Berlin') at time zone 'Europe/Berlin';
begin
  if uid is null then
    raise exception 'login';
  end if;
  perform pg_advisory_xact_lock(hashtext('pickup:' || uid::text));
  if (select count(distinct report_id) from public.cleanups
      where picked_up_by = uid and picked_up_at >= tagesbeginn) >= 10 then
    raise exception 'limit';
  end if;
  update public.reports set status = 'cleaned', cleaned_at = now()
  where id = p_report and status = 'depot';
  if not found then
    raise exception 'not_depot';
  end if;
  update public.cleanups set picked_up_at = now(), picked_up_by = uid
  where report_id = p_report and demoted_at is null;
end;
$$;

-- ---------------------------------------------------------------------
-- 6. Zahlen: zurückgestufte Beseitigungen zählen nirgends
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
                   where kind <> 'fake' and demoted_at is null and created_at > now() - interval '7 days'),
    'active',     (select count(*) from (
                     select user_id from cleanups
                     where kind in ('fotos', 'nachher') and demoted_at is null
                       and created_at > now() - interval '30 days'
                     union
                     select m.user_id from team_route_members m
                     join team_routes t on t.id = m.route_id and t.finished_at is not null
                     where exists (select 1 from cleanups c where c.team_route_id = t.id
                                   and c.kind in ('fotos', 'nachher') and c.demoted_at is null
                                   and c.created_at > now() - interval '30 days')
                   ) a),
    'reported',   (select count(*) from reports where status <> 'hidden'),
    'cleaned',    (select count(*) from cleanups where kind <> 'fake' and demoted_at is null)
  );
$$;

create or replace function public.veedel_ranking()
returns table (stadtteil text, ecken bigint, aktive bigint)
language sql
stable
security definer
set search_path = public
as $$
  with rang as (
    select stadtteil, count(*) as ecken
    from cleanups
    where kind in ('fotos', 'nachher') and demoted_at is null
      and created_at > now() - interval '30 days' and stadtteil is not null
    group by stadtteil
  )
  select r.stadtteil, r.ecken, coalesce(a.aktive, 0)::bigint as aktive
  from rang r
  left join veedel_aktive a on a.stadtteil = r.stadtteil
  order by r.ecken desc, r.stadtteil;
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
  delete from veedel_aktive where true;
  insert into veedel_aktive (stadtteil, aktive, stand)
  select p.stadtteil, count(*), heute
  from profiles p
  where p.stadtteil is not null
    and (exists (select 1 from cleanups c
                 where c.user_id = p.id and c.kind in ('fotos', 'nachher') and c.demoted_at is null
                   and c.created_at >= ab and c.created_at < bis)
      or exists (select 1 from team_route_members m
                 join team_routes t on t.id = m.route_id and t.finished_at is not null
                 join cleanups c on c.team_route_id = t.id
                 where m.user_id = p.id and c.kind in ('fotos', 'nachher') and c.demoted_at is null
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
    where c.user_id = me.uid and c.kind <> 'fake' and c.demoted_at is null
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
-- 7. Speicherfristen (wie 20261203_12, ergänzt um Ergänzungen und „Nicht sauber“)
-- ---------------------------------------------------------------------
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

  delete from messages where created_at < now() - interval '12 months';
end;
$$;

-- ---------------------------------------------------------------------
-- 8. Rechte
-- ---------------------------------------------------------------------
revoke execute on function public.photo_in_use(text), public.team_route_settle(uuid), public.team_route_recount(uuid),
  public.cleanup_demote(uuid), public.dispute_cleanup(uuid, text, text), public.restore_demotion(uuid),
  public.on_cleanup_insert(), public.mark_picked_up(uuid), public.get_stats(), public.veedel_ranking(),
  public.refresh_veedel_aktive(), public.my_profile(), public.purge_old_data()
  from public, anon, authenticated;
grant execute on function public.dispute_cleanup(uuid, text, text), public.mark_picked_up(uuid), public.my_profile()
  to authenticated;
grant execute on function public.get_stats(), public.veedel_ranking() to anon, authenticated;
