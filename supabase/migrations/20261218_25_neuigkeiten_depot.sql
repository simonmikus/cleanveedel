-- Clean Veedel – Nachbesserung der Benachrichtigung (unabhängige Prüfung, 18.12.2026)
--
-- 1. Abgeholtes Depot: Es zählt, wann es abgeholt wurde, nicht wann es angelegt wurde (Feld „abgeholt“).
-- 2. Von der Moderation ausgeblendete Stellen, die purge_old_data() nach 12 Monaten archiviert, tauchen nicht wieder auf.
-- 3. „stand“ liegt 10 Sekunden zurück: Was beim Laden gerade noch gespeichert wird, gilt beim nächsten Mal als neu.
begin;

create or replace function public.my_cleaned_reports()
returns json
language sql
stable
security definer
set search_path = public
as $$
  with me as (
    select p.id, coalesce(p.news_seen_at, '-infinity') as seen from profiles p where p.id = (select auth.uid())
  ), alle as (
    select coalesce(c.picked_up_at, c.created_at) as at, r.stadtteil, r.status = 'depot' as depot,
           c.picked_up_at is not null as abgeholt, me.seen
    from me
    join reports r on r.reporter_id = me.id and r.status in ('cleaned', 'depot', 'archived')
    join cleanups c on c.report_id = r.id and c.user_id <> me.id and c.kind <> 'fake' and c.demoted_at is null
    where r.status <> 'archived' or coalesce(
      (select l.action from moderation_log l where l.report_id = r.id and l.action in ('hide', 'unhide') order by l.id desc limit 1),
      'unhide') <> 'hide'
  ), items as (
    select at, stadtteil, depot, abgeholt, at > seen as neu
    from alle
    where at > now() - interval '30 days'
    order by at desc
    limit 20
  )
  select json_build_object(
    'stand', now() - interval '10 seconds',
    'neu',   (select count(*) from items where neu),
    'items', coalesce((select json_agg(items order by at desc) from items), '[]'::json));
$$;

commit;
