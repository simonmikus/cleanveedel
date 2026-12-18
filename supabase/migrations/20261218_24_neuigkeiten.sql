-- Clean Veedel – Benachrichtigung „Deine Stelle ist sauber“ (Wunsch Simon, 18.12.2026)
--
-- Wer mit Konto gemeldet hat, sieht 30 Tage lang, dass und wann ein anderes Konto die Stelle abgehakt hat. Nur in der
-- Anwendung (Zahl am Profil-Knopf, Liste im Profil), keine Mail. Nie, wer es war.
-- Nichts wird doppelt gespeichert: Die Liste kommt aus cleanups. Wird eine Abhakung zurückgestuft oder die Stelle
-- ausgeblendet, verschwindet der Hinweis von selbst. Neu gespeichert wird nur, wann die Person zuletzt nachgesehen hat.
begin;

-- Rechte auf profiles gelten je Spalte: Diese Spalte ist über die API weder lesbar noch änderbar
alter table public.profiles add column news_seen_at timestamptz;
create index reports_reporter_idx on public.reports (reporter_id) where reporter_id is not null;

create function public.my_cleaned_reports()
returns json
language sql
stable
security definer
set search_path = public
as $$
  with me as (
    select p.id, coalesce(p.news_seen_at, '-infinity') as seen from profiles p where p.id = (select auth.uid())
  ), items as (
    select c.created_at as at, r.stadtteil, r.status = 'depot' as depot, c.created_at > me.seen as neu
    from me
    join reports r on r.reporter_id = me.id and r.status in ('cleaned', 'depot', 'archived')
    join cleanups c on c.report_id = r.id and c.user_id <> me.id and c.kind <> 'fake' and c.demoted_at is null
    where c.created_at > now() - interval '30 days'
    order by c.created_at desc
    limit 20
  )
  select json_build_object(
    'stand', now(),
    'neu',   (select count(*) from items where neu),
    'items', coalesce((select json_agg(items order by at desc) from items), '[]'::json));
$$;

-- p_until = „stand“ der angezeigten Liste: Was danach dazukam, bleibt neu
create function public.mark_news_seen(p_until timestamptz)
returns void
language sql
security definer
set search_path = public
as $$
  update profiles set news_seen_at = greatest(news_seen_at, least(p_until, now())) where id = (select auth.uid());
$$;

revoke execute on function public.my_cleaned_reports(), public.mark_news_seen(timestamptz)
  from public, anon, authenticated, service_role;
grant execute on function public.my_cleaned_reports(), public.mark_news_seen(timestamptz) to authenticated;

commit;
