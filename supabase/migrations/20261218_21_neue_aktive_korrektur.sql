-- Clean Veedel – Korrektur „neue Aktive“ (Fund der unabhängigen Prüfung, 18.12.2026)
-- Fehler in _20: Für „früher schon aktiv“ wurden Fotomeldungen über die ganze Zeit zusammengezählt. Wer vor 200 und vor
-- 100 Tagen je eine Stelle gemeldet hatte (nie aktiv), galt als früher aktiv und fehlte später bei den neuen Aktiven.
-- Jetzt zählt nur, wer damals wirklich zwei Meldungen mit eigenem Foto innerhalb von 30 Tagen hatte.
begin;

-- Beseitigungen mit Foto, allein oder als Teilnehmende einer abgeschlossenen Team-Route
create function public.active_by_cleanup(p_from timestamptz, p_to timestamptz)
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
    and c.created_at >= p_from and c.created_at < p_to;
$$;

-- Gültige Meldungen mit eigenem Foto (Datei gehört dem meldenden Konto), ohne ausgeblendete
create function public.photo_reports(p_from timestamptz, p_to timestamptz)
returns table (reporter_id uuid, created_at timestamptz)
language sql
stable
security definer
set search_path = public
as $$
  select r.reporter_id, r.created_at
  from public.reports r
  where r.reporter_id is not null and r.status <> 'hidden'
    and r.created_at >= p_from and r.created_at < p_to
    and exists (select 1 from storage.objects o
                where o.bucket_id = 'photos' and o.name = r.photo_path and o.owner_id = r.reporter_id::text);
$$;

-- Die Regel für einen Zeitraum (unverändert, nutzt jetzt die beiden Bausteine)
create or replace function public.active_users(p_from timestamptz, p_to timestamptz)
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select u from public.active_by_cleanup(p_from, p_to) as u
  union
  select f.reporter_id from public.photo_reports(p_from, p_to) f group by f.reporter_id having count(*) >= 2;
$$;

-- Wer war vor p_to irgendwann aktiv?
create function public.was_active_before(p_to timestamptz)
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select u from public.active_by_cleanup('-infinity', p_to) as u
  union
  select x.reporter_id
  from (select f.reporter_id, f.created_at - lag(f.created_at) over (partition by f.reporter_id order by f.created_at) as abstand
        from public.photo_reports('-infinity', p_to) f) x
  where x.abstand <= interval '30 days';
$$;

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
                     select v from public.was_active_before(now() - interval '7 days') as v
                   ) n),
    'goal_party', exists (select 1 from milestones
                          where key = 'active_200' and reached_at > now() - interval '14 days'),
    'reported',   (select count(*) from reports where status <> 'hidden'),
    'cleaned',    (select count(*) from cleanups where kind <> 'fake' and demoted_at is null)
  );
$$;

revoke execute on function public.active_by_cleanup(timestamptz, timestamptz), public.photo_reports(timestamptz, timestamptz),
  public.active_users(timestamptz, timestamptz), public.was_active_before(timestamptz)
  from public, anon, authenticated, service_role;

commit;
