-- Clean Veedel – Neue Regel „Aktiv“, neue Aktive, Feier bei 200 (Entscheidung Simon, 18.12.2026, Übergabe Version 5, C2–C4)
-- Aktiv ist, wer im Zeitraum mindestens eine Beseitigung mit Foto hat (auch als Teilnehmende einer abgeschlossenen
-- Team-Route) ODER mindestens zwei Stellen mit eigenem Foto gemeldet hat. Ausgeblendete Meldungen (auch Fake) zählen nicht.
-- Die Regel steht nur noch an einer Stelle: active_users(). Nach außen geht nur die Anzahl, nie IDs.
begin;

-- ---------------------------------------------------------------------
-- 1. Die Regel: wer ist im Zeitraum [p_from, p_to) aktiv?
-- ---------------------------------------------------------------------
-- „Eigenes Foto“: Die Datei gehört dem meldenden Konto. photo_path allein reicht nicht, denn das Foto kann
-- über „Meldung erweitern“ von einem anderen Konto stammen (Migration _15).
create function public.active_users(p_from timestamptz, p_to timestamptz)
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select c.user_id
  from public.cleanups c
  where c.kind in ('fotos', 'nachher') and c.demoted_at is null
    and c.created_at >= p_from and c.created_at < p_to
  union
  select m.user_id
  from public.team_route_members m
  join public.team_routes t on t.id = m.route_id and t.finished_at is not null
  join public.cleanups c on c.team_route_id = t.id
  where c.kind in ('fotos', 'nachher') and c.demoted_at is null
    and c.created_at >= p_from and c.created_at < p_to
  union
  select r.reporter_id
  from public.reports r
  where r.reporter_id is not null and r.status <> 'hidden'
    and r.created_at >= p_from and r.created_at < p_to
    and exists (select 1 from storage.objects o
                where o.bucket_id = 'photos' and o.name = r.photo_path and o.owner_id = r.reporter_id::text)
  group by r.reporter_id
  having count(*) >= 2;
$$;

-- ---------------------------------------------------------------------
-- 2. Erreichtes Ziel merken (für die Feier, 14 Tage ab dem ersten Erreichen, genau einmal)
-- ---------------------------------------------------------------------
create table public.milestones (
  key         text primary key,
  reached_at  timestamptz not null default now()
);
alter table public.milestones enable row level security;
revoke all on public.milestones from public, anon, authenticated, service_role;

create function public.check_active_goal()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from public.milestones where key = 'active_200') then
    return;
  end if;
  if (select count(*) from public.active_users(now() - interval '30 days', 'infinity')) >= 200 then
    insert into public.milestones (key) values ('active_200') on conflict (key) do nothing;
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- 3. Zahlen für die Startseite: neu new_active und goal_party
-- ---------------------------------------------------------------------
-- new_active: jetzt aktiv und vor den letzten 7 Tagen noch nie. Deshalb nie negativ. Wer früher nur über eine
-- Team-Route aktiv war, deren Daten nach 31 Tagen gelöscht sind, kann dabei einmal als neu gelten.
create or replace function public.get_stats()
returns json
language sql
stable
security definer
set search_path = public
as $$
  with aktiv as materialized (
    select u from public.active_users(now() - interval '30 days', 'infinity') as u
  )
  select json_build_object(
    'open',       (select count(*) from reports where status in ('open', 'marked')),
    'clean_week', (select count(*) from cleanups
                   where kind <> 'fake' and demoted_at is null and created_at > now() - interval '7 days'),
    'active',     (select count(*) from aktiv),
    'new_active', (select count(*) from (
                     select u from aktiv
                     except
                     select v from public.active_users('-infinity', now() - interval '7 days') as v
                   ) n),
    'goal_party', exists (select 1 from milestones
                          where key = 'active_200' and reached_at > now() - interval '14 days'),
    'reported',   (select count(*) from reports where status <> 'hidden'),
    'cleaned',    (select count(*) from cleanups where kind <> 'fake' and demoted_at is null)
  );
$$;

-- ---------------------------------------------------------------------
-- 4. Aktive je Veedel (täglich): gleiche Regel
-- ---------------------------------------------------------------------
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
  join public.active_users(ab, bis) as u on u = p.id
  where p.stadtteil is not null
  group by p.stadtteil;
end;
$$;

-- ---------------------------------------------------------------------
-- 5. Rechte und Zeitplan
-- ---------------------------------------------------------------------
revoke execute on function public.active_users(timestamptz, timestamptz), public.check_active_goal(),
  public.refresh_veedel_aktive() from public, anon, authenticated, service_role;
revoke execute on function public.get_stats() from public;
grant execute on function public.get_stats() to anon, authenticated;

select cron.schedule('active-goal', '*/15 * * * *', 'select public.check_active_goal()');
select public.refresh_veedel_aktive();
select public.check_active_goal();

commit;
