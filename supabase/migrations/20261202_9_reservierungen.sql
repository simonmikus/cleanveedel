-- Clean Veedel – Reservierungen für Routen (Stufe 1, Entscheidung Simon 02.12.2026)
--
-- Wer eine Route speichert, reserviert deren Stellen:
--   * gültig bis Tagesende (Berliner Zeit), höchstens 12 Stunden ab der ERSTEN Reservierung
--     derselben Stelle durch dasselbe Konto (Verlängern durch erneutes Speichern geht nicht);
--     danach kann dieses Konto die Stelle 24 Stunden lang nicht erneut reservieren
--   * eine Route pro Konto: neue Reservierungen ersetzen die alten, höchstens 20 Stellen,
--     höchstens 40 verschiedene Stellen in 24 Stunden
--   * Ablaufzeit auf die volle Stunde abgerundet (verrät nicht die genaue Uhrzeit des Speicherns)
--   * andere Konten können reservierte Stellen nicht abhaken (Trigger) und nicht reservieren
--   * ohne Konto als weggeräumt markieren (grau) bleibt erlaubt
--   * öffentlich sichtbar: nur Stelle und Ablaufzeit, nie das Konto
-- Weg, Standort und Fotos der Route bleiben im Browser und kommen nie in die Datenbank.
--
-- Setzt 20261202_8_abhaken_varianten voraus. Tests: supabase/tests/reservierung_test.sql

create table public.reservations (
  report_id  uuid primary key references public.reports (id) on delete cascade,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index reservations_user_idx on public.reservations (user_id);

-- Wann hat welches Konto eine Stelle zuerst reserviert? Verhindert endloses Verlängern.
-- Nicht lesbar, wird nach 36 Stunden gelöscht.
create table public.reservation_log (
  user_id   uuid not null references public.profiles (id) on delete cascade,
  report_id uuid not null references public.reports (id) on delete cascade,
  first_at  timestamptz not null default now(),
  primary key (user_id, report_id)
);
alter table public.reservation_log enable row level security;
revoke all on public.reservation_log from anon, authenticated;

alter table public.reservations enable row level security;
revoke all on public.reservations from anon, authenticated;
-- Lesen: nur Stelle und Ablaufzeit, nur gültige Reservierungen. Schreiben nur über die Funktionen unten.
grant select (report_id, expires_at) on public.reservations to anon, authenticated;
create policy "Gültige Reservierungen sind lesbar" on public.reservations
  for select using (expires_at > now());

-- ---------------------------------------------------------------------
-- Route speichern: Stellen reservieren. Gibt die Stellen zurück, die jetzt
-- für dieses Konto reserviert sind (schon von anderen reservierte fehlen).
-- ---------------------------------------------------------------------
create function public.reserve_reports(p_ids uuid[])
returns table (rid uuid, until_at timestamptz)
language plpgsql
security definer
set search_path = public
as $$
declare
  uid   uuid := (select auth.uid());
  v_mid timestamptz;
begin
  if uid is null then
    raise exception 'login';
  end if;
  -- NULL und doppelte Einträge entfernen (NULL würde sonst "= any" und "not ... any" aushebeln)
  p_ids := array(select distinct x from unnest(coalesce(p_ids, '{}'::uuid[])) x where x is not null);
  if cardinality(p_ids) > 20 then
    raise exception 'too_many';
  end if;
  perform pg_advisory_xact_lock(hashtext('reserve:' || uid::text));

  v_mid := (date_trunc('day', now() at time zone 'Europe/Berlin') + interval '1 day') at time zone 'Europe/Berlin';

  -- Erste Reservierung je Stelle merken (alte Einträge nach 36 Stunden vergessen)
  delete from public.reservation_log l where l.user_id = uid and l.first_at <= now() - interval '36 hours';
  insert into public.reservation_log (user_id, report_id)
  select uid, x.id from public.reports x
  where x.id = any (p_ids) and x.status in ('open', 'marked')
  on conflict do nothing;
  if (select count(*) from public.reservation_log l
      where l.user_id = uid and l.first_at > now() - interval '24 hours') > 40 then
    raise exception 'too_many_day';
  end if;

  -- Eine Route pro Konto: eigene Reservierungen außerhalb der neuen Liste freigeben
  delete from public.reservations r where r.user_id = uid and not (r.report_id = any (p_ids));
  -- Abgelaufene Reservierungen anderer auf diesen Stellen entfernen
  delete from public.reservations r where r.report_id = any (p_ids) and r.expires_at <= now();

  -- Höchstens 12 Stunden ab der ersten Reservierung, höchstens bis Tagesende, volle Stunde
  insert into public.reservations (report_id, user_id, expires_at)
  select x.id, uid, least(v_mid, date_trunc('hour', l.first_at + interval '12 hours'))
  from public.reports x
  join public.reservation_log l on l.user_id = uid and l.report_id = x.id
  where x.id = any (p_ids) and x.status in ('open', 'marked')
    and least(v_mid, date_trunc('hour', l.first_at + interval '12 hours')) > now()
  on conflict (report_id) do update
    set expires_at = excluded.expires_at
    where reservations.user_id = uid;

  -- Absicherung: nie mehr als 20 eigene Reservierungen
  if (select count(*) from public.reservations r where r.user_id = uid) > 20 then
    raise exception 'too_many';
  end if;

  return query
    select r.report_id, r.expires_at from public.reservations r
    where r.user_id = uid and r.expires_at > now();
end;
$$;

-- Route beenden oder abbrechen: alle eigenen Reservierungen freigeben
create function public.release_reservations()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'login';
  end if;
  delete from public.reservations where user_id = (select auth.uid());
end;
$$;

-- Eigene gültige Reservierungen (z. B. nach einem Gerätewechsel)
create function public.my_reservations()
returns table (rid uuid, until_at timestamptz)
language sql
stable
security definer
set search_path = public
as $$
  select report_id, expires_at from public.reservations
  where user_id = (select auth.uid()) and expires_at > now();
$$;

-- ---------------------------------------------------------------------
-- Abhaken: von anderen reservierte Stellen sperren, eigene Reservierung freigeben
-- ---------------------------------------------------------------------
create function public.check_reservation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from public.reservations r
             where r.report_id = new.report_id and r.user_id <> new.user_id and r.expires_at > now()) then
    raise exception 'reserved';
  end if;
  -- Die Stelle ist danach erledigt: Reservierung (eigene oder abgelaufene) entfernen.
  -- Scheitert das Abhaken später, wird auch das zurückgenommen.
  delete from public.reservations where report_id = new.report_id;
  return new;
end;
$$;

create trigger cleanup_reservation_check
  before insert on public.cleanups
  for each row execute function public.check_reservation();

-- Abgelaufene Reservierungen alle 15 Minuten löschen (gelesen werden sie ohnehin nicht mehr),
-- das Protokoll nach 36 Stunden
select cron.schedule('purge-reservations', '*/15 * * * *',
  $$delete from public.reservations where expires_at <= now();
    delete from public.reservation_log where first_at <= now() - interval '36 hours'$$);

-- Rechte
revoke execute on function public.reserve_reports(uuid[]), public.release_reservations(),
  public.my_reservations(), public.check_reservation() from public, anon, authenticated;
grant execute on function public.reserve_reports(uuid[]), public.release_reservations(),
  public.my_reservations() to authenticated;
