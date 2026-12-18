-- Clean Veedel – Nachbesserung zum täglichen Aufräumen (unabhängige Prüfung, 18.12.2026)
--
-- 1. Ergebnis jedes Laufs in housekeeping (last_ok, deleted, failed), sichtbar für den Admin über staff_list().
-- 2. Nach einem gescheiterten Lauf Sperre nur 1 Stunde statt 20.
-- 3. Ein einzelnes Konto, das sich nicht löschen lässt, hält die anderen nicht mehr auf; frisch angefordertes
--    „Passwort vergessen“ schiebt die Löschung 2 Tage auf.
-- 4. Wächter für neue Fotospalten erkennt mehr Namen, Views stören nicht mehr.
-- 5. purge_old_data(): 12-Monats-Grenze auch für wieder geöffnete Stellen mit gezählter Beseitigung.
-- Reihenfolge live: erst diese Migration, dann die neue Edge Function "cleanup-photos" (ruft photo_cleanup_done auf).
begin;

alter table public.housekeeping
  add column last_ok timestamptz,
  add column deleted int not null default 0,
  add column failed  int not null default 0;
-- Der erste Lauf (18.12.2026) hat nachweislich geklappt; Konten: Zählung ab jetzt
update public.housekeeping set last_ok = last_run, deleted = files where job = 'photos';
insert into public.housekeeping (job, last_run, last_ok) values ('accounts', now(), now());

create or replace function public.orphan_photos(p_limit int)
returns setof text
language plpgsql
volatile
security definer
set search_path = public
as $$
begin
  -- Neue Text- oder JSON-Spalte, die nach Foto klingt? Erst hier ergänzen, bis dahin nichts löschen.
  if (select array_agg(c.relname || '.' || a.attname order by (c.relname || '.' || a.attname) collate "C")
      from pg_attribute a join pg_class c on c.oid = a.attrelid
      where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and a.attnum > 0 and not a.attisdropped
        and a.attname ~* '(photo|foto|image|img|bild|picture)'
        and a.atttypid in ('text'::regtype, 'varchar'::regtype, 'json'::regtype, 'jsonb'::regtype, 'text[]'::regtype, 'varchar[]'::regtype))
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
    order by random()   -- damit Dateien, die sich nicht löschen lassen, nicht jede Nacht die Plätze belegen
    limit p_limit;
end;
$$;

create or replace function public.photo_cleanup_start()
returns text[]
language plpgsql
security definer
set search_path = public
as $$
declare v_files text[];
begin
  insert into housekeeping as h (job, last_run) values ('photos', now())
  on conflict (job) do update set last_run = now(), files = 0, deleted = 0, failed = 0
    where h.last_run < now() - interval '20 hours'
       or (h.last_run < now() - interval '1 hour' and (h.last_ok is null or h.last_ok < h.last_run));
  if not found then return null; end if;   -- Sperre: kein Lauf, also auch kein Ergebnis melden
  select coalesce(array_agg(f), '{}') into v_files from orphan_photos(500) f;
  update housekeeping set files = cardinality(v_files) where job = 'photos';
  return v_files;
end;
$$;

-- Ergebnis des Laufs; nur ohne Fehler gilt er als geklappt
create function public.photo_cleanup_done(p_deleted int, p_failed int)
returns void
language sql
security definer
set search_path = public
as $$
  update housekeeping set deleted = p_deleted, failed = p_failed,
    last_ok = case when p_failed = 0 then now() else last_ok end
  where job = 'photos';
$$;

create or replace function public.purge_unconfirmed_accounts()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare v_id uuid; n int := 0; v_failed int := 0;
begin
  for v_id in
    select u.id from auth.users u
    where u.email_confirmed_at is null and u.phone_confirmed_at is null and u.last_sign_in_at is null
      and u.created_at < now() - interval '30 days'
      and (u.confirmation_sent_at is null or u.confirmation_sent_at < now() - interval '30 days')
      and (u.recovery_sent_at is null or u.recovery_sent_at < now() - interval '2 days')
      and not exists (select 1 from reports r where r.reporter_id = u.id)
      and not exists (select 1 from cleanups c where c.user_id = u.id)
      and not exists (select 1 from staff_roles s where s.user_id = u.id)
  loop
    begin
      delete from auth.users where id = v_id and email_confirmed_at is null;
      n := n + 1;
    exception when others then
      v_failed := v_failed + 1;
      raise warning 'unbestätigtes Konto nicht gelöscht: %', sqlstate;
    end;
  end loop;
  insert into housekeeping as h (job, last_run, last_ok, deleted, failed)
  values ('accounts', now(), case when v_failed = 0 then now() end, n, v_failed)
  on conflict (job) do update set last_run = excluded.last_run, last_ok = coalesce(excluded.last_ok, h.last_ok),
    deleted = excluded.deleted, failed = excluded.failed;
  return n;
end;
$$;

-- Wie in _19, dazu 'cleanup': Wann haben beide Aufräum-Läufe zuletzt geklappt? Älter als 3 Tage = nicht in Ordnung.
create or replace function public.staff_list()
returns json
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'forbidden';
  end if;
  return json_build_object(
    'community_reset_enabled', public.setting_on('community_reset_enabled'),
    'cleanup', (select json_build_object('last_ok', min(h.last_ok),
                  'ok', count(h.last_ok) = 2 and min(h.last_ok) > now() - interval '3 days') from public.housekeeping h),
    'staff', (select json_agg(json_build_object(
        'user_id', s.user_id, 'role', s.role, 'name', p.display_name, 'since', s.created_at,
        'actions', (select count(*) from public.moderation_log l where l.actor_id = s.user_id),
        'undone',  (select count(*) from public.moderation_log l where l.actor_id = s.user_id and exists (
                      select 1 from public.moderation_log u
                      where u.undoes = l.id and u.actor_role = 'admin' and u.actor_id <> s.user_id)))
        order by s.role, s.created_at)
      from public.staff_roles s left join public.profiles p on p.id = s.user_id));
end;
$$;

-- Wie in _19, geändert ist nur der Absatz „Älter als 12 Monate …“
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

  -- Älter als 12 Monate und nicht gelöscht, weil eine gezählte Beseitigung daran hängt (bleibt für Punkte und
  -- Paar-Regel): Texte löschen und archivieren. Gilt auch für wieder geöffnete Stellen (neu in _23).
  update cleanups c set note = null
  from reports r
  where r.id = c.report_id and r.status in ('open', 'marked', 'hidden') and r.created_at < now() - interval '12 months' and c.note is not null;
  update report_additions a set note = null
  from reports r
  where r.id = a.report_id and r.status in ('open', 'marked', 'hidden') and r.created_at < now() - interval '12 months' and a.note is not null;
  update cleanup_disputes d set note = null
  from cleanups c join reports r on r.id = c.report_id
  where c.id = d.cleanup_id and r.status in ('open', 'marked', 'hidden') and r.created_at < now() - interval '12 months' and d.note is not null;
  update reports set status = 'archived', description = null
  where status in ('open', 'marked', 'hidden') and created_at < now() - interval '12 months';
  delete from report_hidden h using reports r where r.id = h.report_id and r.status = 'archived';

  -- Protokoll der Moderation: Beschreibungstexte nur so lange wie bei der Meldung selbst, Einträge 12 Monate
  update moderation_log l set before = l.before - 'description', after = l.after - 'description'
  where (l.before ? 'description' or l.after ? 'description')
    and not exists (select 1 from reports r where r.id = l.report_id and r.status <> 'archived');
  delete from moderation_log where created_at < now() - interval '12 months';

  delete from messages where created_at < now() - interval '12 months';
end;
$$;

revoke execute on function public.photo_cleanup_done(int, int) from public, anon, authenticated, service_role;
grant execute on function public.photo_cleanup_done(int, int) to service_role;

commit;
