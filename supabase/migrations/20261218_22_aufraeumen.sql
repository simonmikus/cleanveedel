-- Clean Veedel – tägliches Aufräumen (Entscheidung Simon, 18.12.2026)
--
-- 1. Verwaiste Fotos: Dateien, die zu keiner Meldung, Abhakung, Ergänzung und keinem „Hier ist nicht sauber“ (mehr)
--    gehören, frühestens 3 Tage nach dem Hochladen. 3 Tage, weil assets/route.js ein schon hochgeladenes Foto beim
--    neuen Versuch wieder verwendet (bis zu 24 Stunden nach Ablauf der Route, also rund 36 Stunden).
--    Dateien lassen sich nicht per SQL löschen. Ablauf: pg_cron → pg_net → Edge Function "cleanup-photos" →
--    photo_cleanup_start() liefert die Liste → Storage-API löscht.
--    Die Edge Function braucht keinen Schlüssel: Sie nimmt nichts entgegen, löscht nur, was ohnehin weg soll, und
--    läuft höchstens einmal in 20 Stunden.
-- 2. Konten, deren E-Mail-Adresse 30 Tage nach der letzten Bestätigungsmail nicht bestätigt ist.
--
-- Neue Spalte mit Fotopfad? Dann orphan_photos() ergänzen. Bis dahin bricht die Funktion ab, statt zu löschen.
begin;

create extension if not exists pg_net;

create table public.housekeeping (
  job      text primary key,
  last_run timestamptz not null,
  files    int not null default 0
);
alter table public.housekeeping enable row level security;
revoke all on public.housekeeping from public, anon, authenticated, service_role;

create function public.orphan_photos(p_limit int)
returns setof text
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if (select array_agg(table_name || '.' || column_name order by table_name || '.' || column_name collate "C")
      from information_schema.columns
      where table_schema = 'public' and column_name like '%photo%path%')
     is distinct from array['cleanup_disputes.photo_path', 'cleanups.after_photo_path', 'cleanups.before_photo_path',
                            'report_additions.photo_path', 'reports.photo_path'] then
    raise exception 'unknown_photo_column';
  end if;
  return query
    select o.name::text
    from storage.objects o
    where o.bucket_id = 'photos' and o.created_at < now() - interval '3 days'
      and not exists (select 1 from reports r where r.photo_path = o.name)
      and not exists (select 1 from cleanups c where c.before_photo_path = o.name)
      and not exists (select 1 from cleanups c where c.after_photo_path = o.name)
      and not exists (select 1 from report_additions a where a.photo_path = o.name)
      and not exists (select 1 from cleanup_disputes d where d.photo_path = o.name)
    order by o.created_at
    limit p_limit;
end;
$$;

-- Für die Edge Function: belegt den Lauf (höchstens einer in 20 Stunden) und gibt die Dateinamen zurück.
-- Scheitert das Löschen, stehen die Dateien beim nächsten Lauf wieder in der Liste.
create function public.photo_cleanup_start()
returns text[]
language plpgsql
security definer
set search_path = public
as $$
declare v_files text[];
begin
  insert into housekeeping as h (job, last_run) values ('photos', now())
  on conflict (job) do update set last_run = now(), files = 0 where h.last_run < now() - interval '20 hours';
  if not found then return '{}'; end if;
  select coalesce(array_agg(f), '{}') into v_files from orphan_photos(500) f;
  update housekeeping set files = cardinality(v_files) where job = 'photos';
  return v_files;
end;
$$;

-- Nie bestätigte Konten. Wer angemeldet war oder etwas eingetragen hat, bleibt in jedem Fall.
create function public.purge_unconfirmed_accounts()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare n int;
begin
  delete from auth.users u
  where u.email_confirmed_at is null and u.phone_confirmed_at is null and u.last_sign_in_at is null
    and u.created_at < now() - interval '30 days'
    and (u.confirmation_sent_at is null or u.confirmation_sent_at < now() - interval '30 days')
    and not exists (select 1 from reports r where r.reporter_id = u.id)
    and not exists (select 1 from cleanups c where c.user_id = u.id)
    and not exists (select 1 from staff_roles s where s.user_id = u.id);
  get diagnostics n = row_count;
  return n;
end;
$$;

revoke execute on function public.orphan_photos(int), public.photo_cleanup_start(), public.purge_unconfirmed_accounts()
  from public, anon, authenticated, service_role;
grant execute on function public.photo_cleanup_start() to service_role;

-- Nach purge-old-data (3:00 UTC), damit Fotos gerade gelöschter Meldungen gleich mitgehen
select cron.schedule('unconfirmed-accounts', '40 3 * * *', 'select public.purge_unconfirmed_accounts()');
select cron.schedule('photo-cleanup', '50 3 * * *', $$select net.http_post(
  url := 'https://ifnouiasuwgcgjztgcrb.supabase.co/functions/v1/cleanup-photos', body := '{}'::jsonb, timeout_milliseconds := 30000)$$);

commit;
