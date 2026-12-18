-- Clean Veedel – Test für „Deine Stelle ist sauber“ (Migrationen 20261218_24 und _25)
-- Im SQL Editor als postgres ausführen. Nimmt am Ende ALLES zurück (rollback).
-- Ergebnis: Zeile 'neuigkeiten test ok' oder Abbruch mit 'neuigkeiten test failed: …'.
begin;

do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); bad text := ''; j json; r uuid; i int; n int; id8 uuid;
  -- 1 sauber | 2 Depot | 3 archiviert vor 29 Tagen | 4 vor 31 Tagen | 5 selbst abgehakt | 6 Fake | 7 zurückgestuft
  -- 8 ausgeblendet | 9 von b gemeldet | 10 ohne Konto gemeldet | 11 nur markiert
  st text[] := array['cleaned','depot','archived','archived','cleaned','cleaned','cleaned','hidden','cleaned','cleaned','marked'];
  tage int[] := array[1, 2, 29, 31, 3, 3, 3, 3, 3, 3, 0];
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select x, 'test-neu-' || x || '@example.invalid', '{"display_name":"Testneu"}', 'authenticated', 'authenticated' from unnest(array[a, b]) x;
  set local session_replication_role = replica;
  for i in 1 .. 11 loop
    insert into reports (lat, lng, category, categories, stadtteil, status, reporter_id)
    values (50.95, 6.90 + i * 0.001, 'sonstiges', '{sonstiges}', 'Teststadt' || i, st[i]::report_status,
            case i when 9 then b when 10 then null else a end) returning id into r;
    if i = 8 then id8 := r; end if;
    if i < 11 then
      insert into cleanups (report_id, user_id, kind, disposal, created_at, demoted_at)
      values (r, case i when 5 then a when 9 then a else b end, (case i when 6 then 'fake' else 'ohne_foto' end)::text,
              case when i = 6 then null when i = 2 then 'depot' else 'tuete' end, now() - make_interval(days => tage[i]),
              case i when 7 then now() end);
    end if;
  end loop;
  set local session_replication_role = origin;

  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  set local role authenticated;
  j := my_cleaned_reports();
  reset role;
  if (select string_agg(x->>'stadtteil', ',') from json_array_elements(j->'items') x) is distinct from 'Teststadt1,Teststadt2,Teststadt3' then
    bad := bad || E'\n  1: Liste falsch: ' || j; end if;
  if (j->>'neu')::int <> 3 then bad := bad || E'\n  1: neu ' || (j->>'neu'); end if;
  if (j->'items'->0->>'at')::timestamptz <> now() - interval '1 day' then bad := bad || E'\n  1: Zeitpunkt falsch'; end if;
  if (j->'items'->0->>'depot')::boolean or not (j->'items'->1->>'depot')::boolean then bad := bad || E'\n  1: Depot falsch'; end if;
  -- Nie, wer es war, und keine IDs
  if (select string_agg(k, ',' order by k) from json_object_keys(j->'items'->0) k) <> 'abgeholt,at,depot,neu,stadtteil' then bad := bad || E'\n  1: verrät zu viel'; end if;
  if j::text like '%' || b || '%' then bad := bad || E'\n  1: verrät das Konto'; end if;

  -- 2. Gesehen: nur bis zum angezeigten Stand, nie in die Zukunft, nie zurück, nur das eigene Profil
  set local role authenticated;
  perform mark_news_seen(now() - interval '36 hours');
  n := (my_cleaned_reports()->>'neu')::int;
  if n <> 1 then bad := bad || E'\n  2: nach Teil-Stand ' || n || ' neu statt 1'; end if;
  perform mark_news_seen(now() + interval '1 year');
  if (my_cleaned_reports()->>'neu')::int <> 0 then bad := bad || E'\n  2: gesehen wirkt nicht'; end if;
  perform mark_news_seen(now() - interval '10 days');
  if (my_cleaned_reports()->>'neu')::int <> 0 then bad := bad || E'\n  2: Stand lässt sich zurückdrehen'; end if;
  reset role;
  if (select news_seen_at from profiles where id = a) <> now() then bad := bad || E'\n  2: Stand liegt in der Zukunft'; end if;
  if (select news_seen_at from profiles where id = b) is not null then bad := bad || E'\n  2: fremdes Profil geändert'; end if;
  if json_array_length(my_cleaned_reports()->'items') <> 3 then bad := bad || E'\n  2: Liste nach dem Ansehen leer'; end if;

  -- 2b. Depot abgeholt: zählt ab dem Abholen, auch wenn es vor über 30 Tagen angelegt und längst angesehen wurde
  set local session_replication_role = replica;
  insert into reports (lat, lng, category, categories, stadtteil, status, reporter_id)
  values (50.97, 6.90, 'sonstiges', '{sonstiges}', 'Abgeholt', 'cleaned', a) returning id into r;
  insert into cleanups (report_id, user_id, kind, disposal, created_at, picked_up_at)
  values (r, b, 'ohne_foto', 'depot', now() - interval '40 days', now() - interval '1 hour');
  update profiles set news_seen_at = now() - interval '2 hours' where id = a;
  j := my_cleaned_reports();
  if (j->>'neu')::int <> 1 or j->'items'->0->>'stadtteil' <> 'Abgeholt' or not (j->'items'->0->>'abgeholt')::boolean
     or (j->'items'->0->>'depot')::boolean or (j->'items'->0->>'at')::timestamptz <> now() - interval '1 hour' then
    bad := bad || E'\n  2b: abgeholtes Depot falsch: ' || (j->'items'->0)::text; end if;
  if (j->'items'->1->>'abgeholt')::boolean then bad := bad || E'\n  2b: nicht abgeholte Stelle als abgeholt'; end if;
  if (j->>'stand')::timestamptz <> now() - interval '10 seconds' then bad := bad || E'\n  2b: stand ohne Puffer'; end if;
  -- 2c. Ausgeblendet und danach archiviert: bleibt weg; wieder eingeblendet: zählt
  update reports set status = 'archived' where id = r;
  insert into moderation_log (actor_role, action, report_id) values ('admin', 'hide', r), ('admin', 'edit', r);
  if my_cleaned_reports()::text like '%"Abgeholt"%' then bad := bad || E'\n  2c: ausgeblendete Stelle taucht auf'; end if;
  insert into moderation_log (actor_role, action, report_id) values ('admin', 'unhide', r), ('admin', 'edit', r),
    ('admin', 'hide', gen_random_uuid());   -- andere Stelle
  if my_cleaned_reports()::text not like '%"Abgeholt"%' then bad := bad || E'\n  2c: wieder eingeblendete Stelle fehlt'; end if;
  set local session_replication_role = origin;

  -- 3. Höchstens 20
  set local session_replication_role = replica;
  for i in 1 .. 25 loop
    insert into reports (lat, lng, category, categories, status, reporter_id) values (50.96, 6.90 + i * 0.001, 'sonstiges', '{sonstiges}', 'cleaned', a) returning id into r;
    insert into cleanups (report_id, user_id, kind, disposal) values (r, b, 'ohne_foto', 'tuete');
  end loop;
  set local session_replication_role = origin;
  if json_array_length(my_cleaned_reports()->'items') <> 20 then bad := bad || E'\n  3: mehr als 20'; end if;

  -- 4. Rechte
  perform set_config('request.jwt.claims', '', true);
  if json_array_length(my_cleaned_reports()->'items') <> 0 then bad := bad || E'\n  4: ohne Anmeldung nicht leer'; end if;
  if has_function_privilege('anon', 'public.my_cleaned_reports()', 'execute') or has_function_privilege('anon', 'public.mark_news_seen(timestamptz)', 'execute') then
    bad := bad || E'\n  4: anon darf aufrufen'; end if;
  if has_column_privilege('authenticated', 'public.profiles', 'news_seen_at', 'select, update') or has_column_privilege('anon', 'public.profiles', 'news_seen_at', 'select, update') then
    bad := bad || E'\n  4: Spalte über die API erreichbar'; end if;

  if bad <> '' then raise exception 'neuigkeiten test failed: %', bad; end if;
end;
$$;

select 'neuigkeiten test ok' as ergebnis;
rollback;
