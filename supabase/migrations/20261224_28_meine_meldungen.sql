-- Clean Veedel – Migration 28 (24.12.2026): „Deine Meldungen“ (Zahlen) und „Meine Orte“ (Übergabe Version 7, Teil B)
-- Nur lesende Funktionen. Keine neue Tabelle, Leseregeln (RLS) bleiben unverändert.
--
-- my_report_stats(): nur Zahlen zu den eigenen Meldungen (reports.reporter_id = eigenes Konto),
--   nie wer gezweifelt, abgehakt oder ausgeblendet hat.
--   Lebensgefahr = deadly, Gefahr = danger ohne deadly, Müll = Rest. Jede Meldung zählt genau einmal.
--   Mit Foto = eigenes Meldefoto: Datei im Storage gehört dem meldenden Konto (wie active_users, Migration _20).
--   Ein Ergänzungsfoto eines anderen Kontos (Migration _15) zählt nicht.
--   Angezweifelt = offene/markierte Meldung mit Fake-Hinweis (nur reason 'fake', die anderen löscht mod_dismiss nicht).
--   Ausgeblendet = Status hidden oder archiviert mit letzter Moderationsaktion „hide“ (wie my_cleaned_reports).
-- my_places(): eigene Meldungen und selbst weggeräumte Stellen, auch archivierte, ohne Text, Fotos oder IDs.
--   Weggeräumt = cleanups ohne kind 'fake' und ohne demoted_at (wie my_profile). Ausgeblendete fehlen.
--   Archivierte Stellen ohne gültige Abhakung fehlen ebenfalls (nach 12 Monaten archiviert, Zustand unklar).
--   Kein Parameter für eine Person: es gibt nur die eigenen Orte (auth.uid()).
-- cv_report_hidden(): security invoker und niemandem freigegeben. Mit Zeilenargument würde PostgREST sie sonst als
--   berechnete Spalte von reports anbieten; ein späteres versehentliches grant bliebe so harmlos (RLS auf moderation_log).
-- Bekannte Grenze: Das Protokoll (moderation_log) wird nach 12 Monaten gelöscht. Danach gilt eine ausgeblendete und
--   archivierte Stelle mit gültiger Abhakung wieder als nicht ausgeblendet.
--
-- Rechte (Regel seit Migration 26): nur authenticated darf ausführen, ausdrücklich freigegeben.

begin;

create or replace function public.cv_report_hidden(r public.reports)
returns boolean
language sql
stable
security invoker
set search_path = public
as $$
  select r.status = 'hidden' or (r.status = 'archived' and coalesce(
    (select l.action from moderation_log l where l.report_id = r.id and l.action in ('hide', 'unhide') order by l.id desc limit 1),
    'unhide') = 'hide');
$$;

create or replace function public.my_report_stats()
returns json
language sql
stable
security definer
set search_path = public
as $$
  with mine as (
    select r.*,
           case when r.deadly then 'leben' when r.danger then 'gefahr' else 'muell' end as art,
           exists (select 1 from storage.objects o
                   where o.bucket_id = 'photos' and o.name = r.photo_path and o.owner_id = r.reporter_id::text) as foto,
           cv_report_hidden(r) as versteckt
    from reports r
    where r.reporter_id = (select auth.uid())
  ), gueltig as (
    select m.id, c.user_id, c.disposal
    from mine m
    join cleanups c on c.report_id = m.id and c.kind <> 'fake' and c.demoted_at is null
    where not m.versteckt
  )
  select json_build_object(
    'zeilen', (select json_object_agg(a.art, json_build_object(
                 'foto',  (select count(*) from mine m where m.art = a.art and m.foto),
                 'ohne',  (select count(*) from mine m where m.art = a.art and not m.foto)))
               from (values ('muell'), ('gefahr'), ('leben')) a(art)),
    'weggeraeumt',  (select count(distinct g.id) from gueltig g
                     where g.user_id <> (select auth.uid()) and g.disposal is distinct from 'depot'),
    'depot',        (select count(distinct g.id) from gueltig g where g.disposal = 'depot'),
    'angezweifelt', (select count(*) from mine m
                     where m.status in ('open', 'marked') and exists (select 1 from flags f where f.report_id = m.id and f.reason = 'fake')),
    'ausgeblendet', (select count(*) from mine m where m.versteckt));
$$;

create or replace function public.my_places()
returns json
language sql
stable
security definer
set search_path = public
as $$
  with me as (select (select auth.uid()) as uid),
  meine as (
    select r.id, r.reporter_id = me.uid as gemeldet,
           (select max(c.created_at) from cleanups c
            where c.report_id = r.id and c.user_id = me.uid and c.kind <> 'fake' and c.demoted_at is null) as weg_am,
           exists (select 1 from cleanups c
                   where c.report_id = r.id and c.kind <> 'fake' and c.demoted_at is null) as hat_abhakung
    from reports r, me
    where (r.reporter_id = me.uid
           or exists (select 1 from cleanups c
                      where c.report_id = r.id and c.user_id = me.uid and c.kind <> 'fake' and c.demoted_at is null))
      and not cv_report_hidden(r)
  ), orte as (
    select r.lat, r.lng, r.stadtteil, r.categories, r.danger, r.deadly,
           case when r.status = 'archived' then 'cleaned' else r.status::text end as status,
           m.gemeldet, m.weg_am is not null as weggeraeumt,
           case when m.gemeldet then r.created_at end as gemeldet_am, m.weg_am as weggeraeumt_am,
           greatest(r.created_at, m.weg_am) as zuletzt
    from meine m join reports r on r.id = m.id
    where r.status <> 'archived' or m.hat_abhakung
    order by greatest(r.created_at, m.weg_am) desc
    limit 2000
  )
  select coalesce(json_agg(orte order by zuletzt desc), '[]'::json) from orte;
$$;

revoke all on function public.cv_report_hidden(public.reports), public.my_report_stats(), public.my_places() from public, anon, authenticated;
grant execute on function public.my_report_stats(), public.my_places() to authenticated;

commit;
