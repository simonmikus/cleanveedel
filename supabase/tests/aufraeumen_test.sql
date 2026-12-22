-- Clean Veedel – Test für das tägliche Aufräumen (Migrationen 20261218_22 und _23)
-- Im SQL Editor als postgres ausführen. Nimmt am Ende ALLES zurück (rollback), löscht keine echten Dateien.
-- Ergebnis: Zeile 'aufraeumen test ok' oder Abbruch mit 'aufraeumen test failed: …'.
begin;

do $$
declare
  u uuid[] := array(select gen_random_uuid() from generate_series(1, 13));
  k text; r uuid; c uuid; f text[]; bad text := ''; i int; n0 int; n1 int; sp text; ad uuid := gen_random_uuid();
  namen text[] := array['melde', 'vorher', 'nachher', 'zusatz', 'streit', 'waise', 'jung', 'geloescht'];
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select id, 'test-auf-' || id || '@example.invalid', '{"display_name":"Testauf"}', 'authenticated', 'authenticated' from unnest(u) as id;
  select photo_key::text into k from profiles where id = u[1];
  insert into storage.objects (bucket_id, name, owner_id, created_at)
  select 'photos', k || '/' || n || '.jpg', u[1]::text, now() - case when n = 'jung' then interval '2 days 23 hours' else interval '3 days 1 minute' end
  from unnest(namen) n;

  -- Verweise in allen fünf Spalten (ohne Trigger, hier geht es nur um das Aufräumen)
  set local session_replication_role = replica;
  insert into reports (lat, lng, category, categories, photo_path, status) values (50.95, 6.92, 'sonstiges', '{sonstiges}', k || '/melde.jpg', 'archived') returning id into r;
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (r, u[1], 'fotos', 'muellsack', k || '/vorher.jpg', k || '/nachher.jpg') returning id into c;
  insert into report_additions (report_id, user_id, categories, photo_path) values (r, u[1], '{glas}', k || '/zusatz.jpg');
  insert into cleanup_disputes (cleanup_id, user_id, photo_path) values (c, u[2], k || '/streit.jpg');
  insert into reports (lat, lng, category, categories, photo_path) values (50.96, 6.93, 'sonstiges', '{sonstiges}', k || '/geloescht.jpg') returning id into r;
  set local session_replication_role = origin;

  -- 1. Nur die Waise; nach dem Löschen der Meldung auch deren Foto
  f := array(select x from orphan_photos(100000) x where split_part(x, '/', 1) = k order by x);
  if f <> array[k || '/waise.jpg'] then bad := bad || E'\n  1: ' || array_to_string(f, ', '); end if;
  delete from reports where id = r;
  f := array(select x from orphan_photos(100000) x where split_part(x, '/', 1) = k order by x);
  if f <> array[k || '/geloescht.jpg', k || '/waise.jpg'] then bad := bad || E'\n  1b: ' || array_to_string(f, ', '); end if;
  if (select count(*) from orphan_photos(1)) <> 1 then bad := bad || E'\n  1: Höchstzahl wirkt nicht'; end if;

  -- 2. Höchstens ein Lauf in 20 Stunden
  delete from housekeeping where job = 'photos';
  f := photo_cleanup_start();
  if not (k || '/waise.jpg' = any (f)) or k || '/melde.jpg' = any (f) then bad := bad || E'\n  2: erster Lauf falsch'; end if;
  if (select h.files from housekeeping h where job = 'photos') <> cardinality(f) then bad := bad || E'\n  2: Zahl nicht vermerkt'; end if;
  if photo_cleanup_start() is not null then bad := bad || E'\n  2: zweiter Lauf sofort möglich'; end if;
  -- nach Fehler: 1 Stunde Sperre
  perform photo_cleanup_done(1, 2);
  if (select last_ok is not null or deleted <> 1 or failed <> 2 from housekeeping where job = 'photos') then bad := bad || E'\n  2: Fehler gilt als geklappt'; end if;
  update housekeeping set last_run = now() - interval '50 minutes' where job = 'photos';
  if photo_cleanup_start() is not null then bad := bad || E'\n  2: nach Fehler schon nach 50 Minuten'; end if;
  update housekeeping set last_run = now() - interval '70 minutes' where job = 'photos';
  if photo_cleanup_start() is null then bad := bad || E'\n  2: nach Fehler kein Lauf nach 70 Minuten'; end if;
  perform photo_cleanup_done(3, 0);
  if (select last_ok is null from housekeeping where job = 'photos') then bad := bad || E'\n  2: Erfolg nicht vermerkt'; end if;
  update housekeeping set last_run = now() - interval '19 hours', last_ok = now() - interval '19 hours' where job = 'photos';
  if photo_cleanup_start() is not null then bad := bad || E'\n  2: Lauf nach 19 Stunden möglich'; end if;
  update housekeeping set last_run = now() - interval '21 hours', last_ok = now() - interval '21 hours' where job = 'photos';
  if photo_cleanup_start() is null then bad := bad || E'\n  2: kein Lauf nach 21 Stunden'; end if;

  -- 3. Unbekannte Fotospalte: abbrechen statt löschen
  foreach sp in array array['test_photo_path text', 'image_path text', 'bilder jsonb', 'fotos text[]'] loop
    begin
      execute 'alter table flags add column ' || sp;
      perform orphan_photos(1);
      bad := bad || E'\n  3: unbekannte Fotospalte übersehen: ' || sp;
      execute 'alter table flags drop column ' || split_part(sp, ' ', 1);
    exception when raise_exception then
      if sqlerrm <> 'unknown_photo_column' then raise; end if;
    end;
  end loop;
  create view test_aufraeumen_view as select photo_path from reports;
  perform orphan_photos(1);   -- eine View darf nicht stören

  -- 4. Konten: 1 bestätigt | 2 unbestätigt, alt → weg | 3 unbestätigt, 29 Tage | 4 neue Mail vor 5 Tagen
  --    5 war angemeldet | 6 hat gemeldet | 7 alt, ohne Mailzeit → weg | 8 hat abgehakt | 9 bestätigt, sonst nichts
  --    10 gestern „Passwort vergessen“ | 11 das vor 3 Tagen → weg | 12 Moderator | 13 lässt sich nicht löschen
  update auth.users set created_at = now() - interval '31 days', confirmation_sent_at = now() - interval '31 days',
    email_confirmed_at = null, last_sign_in_at = null where id = any (u);
  update auth.users set email_confirmed_at = now() where id in (u[1], u[9]);
  update auth.users set created_at = now() - interval '29 days', confirmation_sent_at = null where id = u[3];
  update auth.users set confirmation_sent_at = now() - interval '5 days' where id = u[4];
  update auth.users set last_sign_in_at = now() - interval '31 days' where id = u[5];
  update auth.users set confirmation_sent_at = null where id = u[7];
  update auth.users set recovery_sent_at = now() - interval '1 day' where id = u[10];
  update auth.users set recovery_sent_at = now() - interval '3 days' where id = u[11];
  insert into staff_roles (user_id, role) values (u[12], 'moderator');
  create table test_aufraeumen_fk (u uuid references auth.users (id));
  insert into test_aufraeumen_fk values (u[13]);
  set local session_replication_role = replica;
  insert into reports (lat, lng, category, categories, reporter_id) values (50.97, 6.94, 'sonstiges', '{sonstiges}', u[6]) returning id into r;
  insert into cleanups (report_id, user_id, kind, disposal) values (r, u[8], 'ohne_foto', 'muellsack');
  set local session_replication_role = origin;
  select count(*) into n0 from auth.users;
  i := purge_unconfirmed_accounts();
  select count(*) into n1 from auth.users;
  if n0 - n1 <> i then bad := bad || E'\n  4: Zahl ' || i || ' statt ' || (n0 - n1); end if;
  foreach i in array array[1, 3, 4, 5, 6, 8, 9, 10, 12, 13] loop
    if not exists (select 1 from auth.users where id = u[i]) then bad := bad || E'\n  4: Konto ' || i || ' fehlt'; end if;
  end loop;
  foreach i in array array[2, 7, 11] loop
    if exists (select 1 from auth.users where id = u[i]) or exists (select 1 from profiles where id = u[i]) then
      bad := bad || E'\n  4: Konto ' || i || ' steht noch'; end if;
  end loop;

  if (select failed <> 1 or deleted <> n0 - n1 or last_ok >= last_run from housekeeping where job = 'accounts') then
    bad := bad || E'\n  4: Ergebnis falsch vermerkt'; end if;
  drop table test_aufraeumen_fk;
  i := purge_unconfirmed_accounts();
  if i <> 1 or (select last_ok < last_run from housekeeping where job = 'accounts') then bad := bad || E'\n  4: Erfolg nicht vermerkt'; end if;
  if exists (select 1 from pg_constraint where contype = 'f' and confdeltype::text not in ('c', 'n')
             and confrelid in ('auth.users'::regclass, 'public.profiles'::regclass) and connamespace = 'public'::regnamespace) then
    bad := bad || E'\n  4: Fremdschlüssel ohne on delete verhindert das Löschen von Konten'; end if;

  -- Anzeige für den Admin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  values (ad, 'test-auf-ad@example.invalid', '{"display_name":"Testauf"}', 'authenticated', 'authenticated');
  insert into staff_roles (user_id, role) values (ad, 'admin');
  perform set_config('request.jwt.claims', json_build_object('sub', ad, 'role', 'authenticated')::text, true);
  update housekeeping set last_ok = now() - interval '2 days';
  if not (staff_list()->'cleanup'->>'ok')::boolean then bad := bad || E'\n  4: Anzeige warnt zu früh'; end if;
  update housekeeping set last_ok = now() - interval '4 days' where job = 'accounts';
  if (staff_list()->'cleanup'->>'ok')::boolean then bad := bad || E'\n  4: Anzeige warnt nicht'; end if;
  perform set_config('request.jwt.claims', '', true);

  -- 5. Rechte und Zeitpläne
  select bad || coalesce(string_agg(E'\n  5: ' || rolle || ' darf ' || fn, ''), '') into bad
  from unnest(array['anon', 'authenticated', 'service_role']) rolle,
       unnest(array['public.orphan_photos(integer)', 'public.photo_cleanup_start()', 'public.photo_cleanup_done(integer,integer)', 'public.purge_unconfirmed_accounts()']) fn
  where has_function_privilege(rolle, fn, 'execute') and not (rolle = 'service_role' and fn like 'public.photo_cleanup_%');
  if not has_function_privilege('service_role', 'public.photo_cleanup_start()', 'execute') then bad := bad || E'\n  5: service_role darf nicht starten'; end if;
  if has_any_column_privilege('anon', 'public.housekeeping', 'select, insert, update')
     or has_any_column_privilege('authenticated', 'public.housekeeping', 'select, insert, update')
     or not (select relrowsecurity from pg_class where oid = 'public.housekeeping'::regclass) then bad := bad || E'\n  5: housekeeping erreichbar'; end if;
  if not has_function_privilege('service_role', 'public.photo_cleanup_done(integer,integer)', 'execute') then bad := bad || E'\n  5: service_role darf Ergebnis nicht melden'; end if;
  if (select count(*) from cron.job where (jobname, schedule) in (('photo-cleanup', '50 3 * * *'), ('unconfirmed-accounts', '40 3 * * *'))) <> 2 then bad := bad || E'\n  5: Zeitplan fehlt'; end if;

  if bad <> '' then raise exception 'aufraeumen test failed: %', bad; end if;
end;
$$;

select 'aufraeumen test ok' as ergebnis;
rollback;
