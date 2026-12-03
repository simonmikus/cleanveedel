-- Clean Veedel – Veedel-Rangliste mit Zahl der Aktiven (Wunsch Simon, 03.12.2026, CLAUDE.md Aufgabe 8)
--
--   * ecken  = bestätigte Beseitigungen (mit Fotos: fotos, nachher) der letzten 30 Tage für dieses Veedel
--              (wie bisher; Sortierung danach)
--   * aktive = Personen, die dieses Veedel im Profil als eigenes gewählt haben (profiles.stadtteil) und
--              in den letzten 30 Tagen mindestens eine bestätigte Beseitigung hatten (wie „aktiv“ in get_stats)
--   * Ausgeliefert werden nur Veedel-Name und zwei Zahlen, nie Namen oder IDs.
--     RLS von profiles bleibt unverändert. Keine Mindestzahl bei „aktive“ (Entscheidung Simon).
--   * Datenschutz (unabhängige Prüfung): „aktive“ wird nur einmal täglich mit Tagesgrenzen berechnet
--     (Tabelle veedel_aktive, pg_cron 03:10 Uhr Berlin ≈ 02:10 UTC). Sonst würde die Zahl im selben Moment
--     springen wie eine einzelne, öffentlich sichtbare Beseitigung, und man könnte sie einer Person aus dem
--     Veedel zuordnen.
--   * Alle Veedel mit mindestens einer Beseitigung (bisher höchstens 10); die Seite zeigt die ersten 3
--     und klappt den Rest auf.
--
-- Der Rückgabetyp ändert sich, daher drop + create (create or replace geht dafür nicht).
-- Die alte Seite liest nur stadtteil und ecken und läuft mit der neuen Funktion weiter.
-- Ausführen im SQL Editor nach 20261203_10. Test: supabase/tests/rangliste_test.sql

-- ---------------------------------------------------------------------
-- 1. Tageszahl der Aktiven je Veedel (kein Zugriff über die API)
-- ---------------------------------------------------------------------
create table public.veedel_aktive (
  stadtteil text primary key references public.stadtteile (name) on delete cascade,
  aktive    integer not null check (aktive > 0),
  stand     date not null
);
alter table public.veedel_aktive enable row level security;
revoke all on public.veedel_aktive from anon, authenticated;

create function public.refresh_veedel_aktive()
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
    and exists (select 1 from cleanups c
                where c.user_id = p.id and c.kind in ('fotos', 'nachher')
                  and c.created_at >= ab and c.created_at < bis)
  group by p.stadtteil;
end;
$$;

-- ---------------------------------------------------------------------
-- 2. Rangliste
-- ---------------------------------------------------------------------
drop function public.veedel_ranking();

create function public.veedel_ranking()
returns table (stadtteil text, ecken bigint, aktive bigint)
language sql
stable
security definer
set search_path = public
as $$
  with rang as (
    select stadtteil, count(*) as ecken
    from cleanups
    where kind in ('fotos', 'nachher') and created_at > now() - interval '30 days' and stadtteil is not null
    group by stadtteil
  )
  select r.stadtteil, r.ecken, coalesce(a.aktive, 0)::bigint as aktive
  from rang r
  left join veedel_aktive a on a.stadtteil = r.stadtteil
  order by r.ecken desc, r.stadtteil;
$$;

-- ---------------------------------------------------------------------
-- 3. Rechte und Zeitplan
-- ---------------------------------------------------------------------
revoke execute on function public.veedel_ranking(), public.refresh_veedel_aktive() from public, anon, authenticated;
grant execute on function public.veedel_ranking() to anon, authenticated;

select cron.schedule('veedel-aktive', '10 2 * * *', 'select public.refresh_veedel_aktive()');
select public.refresh_veedel_aktive();   -- gleich einmal füllen
