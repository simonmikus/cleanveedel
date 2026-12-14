-- Clean Veedel – Prüfskript der unabhängigen Sicherheitsprüfung vom 14.12.2026 (docs/pruefung-2026-12.md)
-- Gegenstand: Migrationen 20261203_13 bis 20261212_17, geprüft aus Sicht der Rollen authenticated und anon.
-- Anders als die übrigen Tests läuft hier fast alles mit „set local role authenticated“ bzw. „anon“, damit
-- Spaltenrechte, RLS und Funktionsrechte wirklich greifen (so wie bei Aufrufen über die REST-Schnittstelle).
--
-- STAND: NOCH NIE AUSGEFÜHRT (bei der Prüfung gab es keinen SQL-Zugang). Erst nach Simons Okay im SQL Editor
-- (als postgres) ausführen. Legt Testkonten, Testmeldungen, Test-Fotoeinträge und eine Team-Route an und nimmt
-- am Ende ALLES wieder zurück (rollback).
-- Ergebnis: Zeile 'pruefung_2026_12 test ok' oder Abbruch mit 'pruefung_2026_12 test failed: …'.
--
-- Teil 17 (route_points_preview, my_danger_reports) läuft nur, wenn Migration 20261212_17 ausgeführt ist;
-- sonst erscheint der Hinweis „Teil 17 übersprungen“ und der Rest wird trotzdem geprüft.
--
-- Hinweis zum Aufbau: Rollen- und Claims-Wechsel stehen bewusst AUSSERHALB der begin/exception-Blöcke,
-- weil ein Fehler im Block auch ein darin gesetztes „set local“ zurücknimmt.
begin;

do $$
declare
  m   uuid := gen_random_uuid();   -- meldet P (mit Foto), C (wird beseitigt), G (Gefahr)
  m2  uuid := gen_random_uuid();   -- meldet S (Stelle der Team-Route)
  h   uuid := gen_random_uuid();   -- Host der Team-Route, beseitigt C allein
  t   uuid := gen_random_uuid();   -- Teilnehmer der Team-Route
  x1  uuid := gen_random_uuid();   -- fremdes Konto
  x2  uuid := gen_random_uuid();   -- fremdes Konto
  x3  uuid := gen_random_uuid();   -- ergänzt (Tagesgrenze, Foto-Übernahme)
  km text; kh text; k1 text; k2 text; k3 text; kt text;
  jm text; jm2 text; jh text; jt text; j1 text; j2 text; j3 text;
  rp uuid; rc uuid; rs uuid; rn uuid; rq uuid; rg uuid; ra uuid;
  route json; tok text; rid uuid;
  res text; x int; i int; pts int;
  cats0 text[];
  bad text := '';
  lat0 double precision := 50.9380; lng0 double precision := 6.9420;   -- Innenstadt, je ca. 130 m auseinander
begin
  -- ================= Vorbereitung (als postgres) =================
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select u, 'test-pr-' || u || '@example.invalid', '{"display_name":"Testpruef"}', 'authenticated', 'authenticated'
  from unnest(array[m, m2, h, t, x1, x2, x3]) u;
  select photo_key::text into km from profiles where id = m;
  select photo_key::text into kh from profiles where id = h;
  select photo_key::text into kt from profiles where id = t;
  select photo_key::text into k1 from profiles where id = x1;
  select photo_key::text into k2 from profiles where id = x2;
  select photo_key::text into k3 from profiles where id = x3;
  jm  := json_build_object('sub', m,  'role', 'authenticated')::text;
  jm2 := json_build_object('sub', m2, 'role', 'authenticated')::text;
  jh  := json_build_object('sub', h,  'role', 'authenticated')::text;
  jt  := json_build_object('sub', t,  'role', 'authenticated')::text;
  j1  := json_build_object('sub', x1, 'role', 'authenticated')::text;
  j2  := json_build_object('sub', x2, 'role', 'authenticated')::text;
  j3  := json_build_object('sub', x3, 'role', 'authenticated')::text;

  insert into storage.objects (bucket_id, name, owner_id) values
    ('photos', km || '/p.jpg', m::text),   ('photos', km || '/g.jpg', m::text),
    ('photos', kh || '/cv.jpg', h::text),  ('photos', kh || '/cn.jpg', h::text),
    ('photos', kh || '/sv.jpg', h::text),  ('photos', kh || '/sn.jpg', h::text),
    ('photos', kt || '/tv.jpg', t::text),  ('photos', kt || '/tn.jpg', t::text), ('photos', kt || '/td.jpg', t::text),
    ('photos', k1 || '/d1.jpg', x1::text), ('photos', k1 || '/d1b.jpg', x1::text),
    ('photos', k2 || '/d2.jpg', x2::text),
    ('photos', k3 || '/a_res.jpg', x3::text), ('photos', k3 || '/a_frei.jpg', x3::text);

  insert into reports (lat, lng, categories, photo_path, reporter_id)
    values (lat0, lng0, array['plastik'], km || '/p.jpg', m) returning id into rp;               -- P: mit Foto
  insert into reports (lat, lng, categories, reporter_id)
    values (lat0 + 0.0012, lng0, array['glas'], m) returning id into rc;                           -- C: wird beseitigt
  insert into reports (lat, lng, categories, reporter_id)
    values (lat0 + 0.0024, lng0, array['kippen'], m2) returning id into rs;                        -- S: Team-Route
  insert into reports (lat, lng, categories, reporter_id)
    values (lat0 + 0.0036, lng0, array['papier'], null) returning id into rn;                      -- N: ohne Konto, ohne Foto
  insert into reports (lat, lng, categories, reporter_id)
    values (lat0 + 0.0048, lng0, array['sonstiges'], null) returning id into rq;                   -- Q: Ergänzungs-Grenze
  insert into reports (lat, lng, categories, photo_path, reporter_id)
    values (lat0 + 0.0060, lng0, array['scherben'], km || '/g.jpg', m) returning id into rg;      -- G: Gefahr mit Foto
  insert into reports (lat, lng, categories, reporter_id)
    values (lat0 + 0.0072, lng0, array['flaschen'], null) returning id into ra;                    -- A: ohne Konto, bekommt Foto

  -- ================= 1. anon: Spalten, Tabellen, Schreib-Funktionen =================
  perform set_config('request.jwt.claims', '', true);
  set local role anon;
  begin
    perform reporter_id from reports limit 1;
    bad := bad || E'\n  1a: anon liest reports.reporter_id';
  exception when insufficient_privilege then null; end;
  begin
    perform user_id from cleanups limit 1;
    bad := bad || E'\n  1b: anon liest cleanups.user_id';
  exception when insufficient_privilege then null; end;
  begin
    perform user_id from report_additions limit 1;
    bad := bad || E'\n  1c: anon liest report_additions.user_id';
  exception when insufficient_privilege then null; end;
  begin
    perform user_id from cleanup_disputes limit 1;
    bad := bad || E'\n  1d: anon liest cleanup_disputes.user_id';
  exception when insufficient_privilege then null; end;
  begin
    perform token_hash from team_routes limit 1;
    bad := bad || E'\n  1e: anon liest team_routes';
  exception when insufficient_privilege then null; end;
  if (select count(*) from flags) <> 0 then bad := bad || E'\n  1f: anon sieht Fake-Hinweise'; end if;
  begin
    perform add_to_report(rn, array['glas']);
    bad := bad || E'\n  1g: anon darf add_to_report';
  exception when insufficient_privilege then null; end;
  begin
    perform flag_fake(rp);
    bad := bad || E'\n  1h: anon darf flag_fake';
  exception when insufficient_privilege then null; end;
  begin
    perform dispute_cleanup(rc, k1 || '/d1.jpg');
    bad := bad || E'\n  1i: anon darf dispute_cleanup';
  exception when insufficient_privilege then null; end;
  begin
    perform join_team_route(repeat('0', 64));
    bad := bad || E'\n  1j: anon darf join_team_route';
  exception when insufficient_privilege then null; end;
  begin
    perform team_route_info(repeat('0', 64));
    bad := bad || E'\n  1k: ungültiger Token angenommen';
  exception when others then if sqlerrm <> 'token' then bad := bad || E'\n  1k: falscher Fehler ' || sqlerrm; end if; end;
  reset role;

  -- Interne Funktionen: weder anon noch authenticated dürfen sie ausführen
  if exists (
    select 1 from unnest(array[
      'public.team_route_by_token(text)', 'public.team_route_settle(uuid)', 'public.team_route_recount(uuid)',
      'public.team_routes_maintain()', 'public.cleanup_demote(uuid)', 'public.restore_demotion(uuid)',
      'public.restore_report(uuid)', 'public.photo_ok(text,uuid)', 'public.photo_in_use(text)',
      'public.purge_old_data()', 'public.refresh_veedel_aktive()', 'public.reserve_reports(uuid[])',
      'public.mark_report(uuid)', 'public.cv_norm_categories(text[],boolean)']) f,
      unnest(array['anon', 'authenticated']) r
    where has_function_privilege(r, f, 'execute')) then
    bad := bad || E'\n  1l: interne Funktion für anon/authenticated ausführbar';
  end if;
  -- Schreib-Funktionen: nur authenticated, nie anon
  if exists (
    select 1 from unnest(array[
      'public.add_to_report(uuid,text[],text,text)', 'public.flag_fake(uuid)', 'public.dispute_cleanup(uuid,text,text)',
      'public.create_team_route(uuid[])', 'public.join_team_route(text)', 'public.finish_team_route(uuid)',
      'public.release_reservations()', 'public.mark_picked_up(uuid)', 'public.my_profile()']) f
    where has_function_privilege('anon', f, 'execute') or not has_function_privilege('authenticated', f, 'execute')) then
    bad := bad || E'\n  1m: Rechte der Schreib-Funktionen falsch';
  end if;
  -- Jede security-definer-Funktion in public hat ein festes search_path
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.prosecdef
               and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%')) then
    bad := bad || E'\n  1n: security definer ohne search_path: ' ||
      (select string_agg(p.proname, ', ') from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and p.prosecdef
         and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%'));
  end if;

  -- ================= 2. authenticated: verborgene Spalten bleiben verborgen =================
  perform set_config('request.jwt.claims', j1, true);
  set local role authenticated;
  begin
    perform reporter_id from reports limit 1;
    bad := bad || E'\n  2a: Konto liest reports.reporter_id';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from reports where reporter_id = m;
    bad := bad || E'\n  2b: Konto kann nach reporter_id filtern';
  exception when insufficient_privilege then null; end;
  begin
    perform user_id from cleanups limit 1;
    bad := bad || E'\n  2c: Konto liest cleanups.user_id';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from team_route_members limit 1;
    bad := bad || E'\n  2d: Konto liest team_route_members';
  exception when insufficient_privilege then null; end;
  begin
    update team_totals set punkte = 999 where user_id = x1;
    bad := bad || E'\n  2e: Konto schreibt team_totals';
  exception when insufficient_privilege then null; end;
  reset role;

  -- ================= 3. Team-Route: nur der Host hakt ab, Punkte nur beim Abschluss =================
  perform set_config('request.jwt.claims', jh, true);
  set local role authenticated;
  route := create_team_route(array[rs]);
  reset role;
  tok := route->>'token'; rid := (route->>'route_id')::uuid;
  if tok is null or rid is null then
    raise exception 'pruefung_2026_12 test failed: Vorbereitung, Team-Route nicht angelegt (%)', route;
  end if;
  if exists (select 1 from team_routes tr where tr.id = rid and position(tok in tr::text) > 0)
     or (select token_hash from team_routes where id = rid) is distinct from sha256(convert_to(tok, 'UTF8')) then
    bad := bad || E'\n  3a: Token nicht nur als sha256 gespeichert';
  end if;

  perform set_config('request.jwt.claims', jt, true);
  set local role authenticated;
  perform join_team_route(tok);
  -- Teilnehmer darf nicht abhaken (auch nicht direkt über die Tabelle)
  begin
    insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
    values (rs, t, 'fotos', 'muellsack', kt || '/tv.jpg', kt || '/tn.jpg');
    bad := bad || E'\n  3b: Teilnehmer konnte abhaken';
  exception when others then if sqlerrm not in ('reserved', 'route') then bad := bad || E'\n  3b: falscher Fehler ' || sqlerrm; end if; end;
  -- Spalten, die nur die Datenbank setzt, sind für Konten nicht beschreibbar
  begin
    insert into cleanups (report_id, user_id, kind, disposal, team_route_id) values (rs, t, 'ohne_foto', 'tuete', rid);
    bad := bad || E'\n  3c: team_route_id direkt setzbar';
  exception when insufficient_privilege then null; end;
  begin
    insert into cleanups (report_id, user_id, kind, disposal, counts) values (rs, t, 'ohne_foto', 'tuete', true);
    bad := bad || E'\n  3d: counts direkt setzbar';
  exception when insufficient_privilege then null; end;
  begin
    perform finish_team_route(rid);
    bad := bad || E'\n  3e: Teilnehmer konnte abschließen';
  exception when others then if sqlerrm <> 'not_host' then bad := bad || E'\n  3e: falscher Fehler ' || sqlerrm; end if; end;
  reset role;

  -- Fremdes Konto: auch nicht
  perform set_config('request.jwt.claims', j1, true);
  set local role authenticated;
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (rs, x1, 'ohne_foto', 'tuete');
    bad := bad || E'\n  3f: fremdes Konto konnte abhaken';
  exception when others then if sqlerrm not in ('reserved', 'route') then bad := bad || E'\n  3f: falscher Fehler ' || sqlerrm; end if; end;
  -- Auch nicht im Namen des Hosts (RLS: user_id = eigenes Konto)
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (rs, h, 'ohne_foto', 'tuete');
    bad := bad || E'\n  3g: Abhaken im Namen eines anderen Kontos';
  exception when insufficient_privilege then null; end;
  reset role;

  -- Host hakt ab: der Route zugeordnet, zählt nicht direkt
  perform set_config('request.jwt.claims', jh, true);
  set local role authenticated;
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (rs, h, 'fotos', 'muellsack', kh || '/sv.jpg', kh || '/sn.jpg');
  pts := finish_team_route(rid);
  reset role;
  if not exists (select 1 from cleanups where report_id = rs and user_id = h and team_route_id = rid and not counts) then
    bad := bad || E'\n  3h: Beseitigung des Hosts nicht der Route zugeordnet oder zählt direkt';
  end if;
  -- 1 Stelle, 2 Personen: je ½ → abgerundet 0, Rest 1 an den Host
  if pts <> 1 or (select punkte from team_route_points where route_id = rid and user_id = t) is distinct from 0 then
    bad := bad || E'\n  3i: Punkte beim Abschluss falsch (Host ' || pts || ')';
  end if;
  if (select token_hash from team_routes where id = rid) is not null then bad := bad || E'\n  3j: Token-Hash nach Abschluss nicht gelöscht'; end if;
  perform set_config('request.jwt.claims', j2, true);
  set local role authenticated;
  begin
    perform join_team_route(tok);
    bad := bad || E'\n  3k: Beitritt nach Abschluss möglich';
  exception when others then if sqlerrm <> 'token' then bad := bad || E'\n  3k: falscher Fehler ' || sqlerrm; end if; end;
  reset role;

  -- ================= 4. Fake mit Foto: zwei andere Konten, Melder zählt nicht =================
  perform set_config('request.jwt.claims', jm, true);
  set local role authenticated;
  begin
    perform flag_fake(rp);
    bad := bad || E'\n  4a: Melder durfte eigene Meldung als Fake melden';
  exception when others then if sqlerrm <> 'own' then bad := bad || E'\n  4a: falscher Fehler ' || sqlerrm; end if; end;
  reset role;
  perform set_config('request.jwt.claims', j1, true);
  set local role authenticated;
  res := flag_fake(rp);
  if res <> 'noted' then bad := bad || E'\n  4b: erster Hinweis ergibt ' || res; end if;
  begin
    perform flag_fake(rp);
    bad := bad || E'\n  4c: dasselbe Konto zählt doppelt';
  exception when others then if sqlerrm <> 'already' then bad := bad || E'\n  4c: falscher Fehler ' || sqlerrm; end if; end;
  begin
    insert into flags (report_id, user_id, reason) values (rp, x1, 'fake');
    bad := bad || E'\n  4d: direktes Schreiben in flags';
  exception when insufficient_privilege then null; end;
  begin
    update reports set status = 'hidden' where id = rp;
    bad := bad || E'\n  4e: reports.status direkt änderbar';
  exception when insufficient_privilege then null; end;
  reset role;
  if (select status from reports where id = rp) <> 'open' then bad := bad || E'\n  4f: ein Hinweis blendet schon aus'; end if;
  perform set_config('request.jwt.claims', j2, true);
  set local role authenticated;
  res := flag_fake(rp);
  reset role;
  if res <> 'hidden' or (select status from reports where id = rp) <> 'hidden' then
    bad := bad || E'\n  4g: zweites anderes Konto blendet nicht aus';
  end if;

  -- ================= 5. Zurückstufen: zwei andere Konten; Beseitiger, Melder, Team zählen nicht =================
  perform set_config('request.jwt.claims', jh, true);
  set local role authenticated;
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (rc, h, 'fotos', 'muellsack', kh || '/cv.jpg', kh || '/cn.jpg');
  begin
    perform dispute_cleanup(rc, kh || '/cv.jpg');
    bad := bad || E'\n  5a: Beseitiger stimmt mit';
  exception when others then if sqlerrm <> 'own' then bad := bad || E'\n  5a: falscher Fehler ' || sqlerrm; end if; end;
  reset role;
  perform set_config('request.jwt.claims', jm, true);
  set local role authenticated;
  begin
    perform dispute_cleanup(rc, km || '/g.jpg');
    bad := bad || E'\n  5b: Melder stimmt mit';
  exception when others then if sqlerrm <> 'own' then bad := bad || E'\n  5b: falscher Fehler ' || sqlerrm; end if; end;
  reset role;
  -- Team-Route: Teilnehmer stimmt bei der Stelle seiner Route nicht mit
  perform set_config('request.jwt.claims', jt, true);
  set local role authenticated;
  begin
    perform dispute_cleanup(rs, kt || '/td.jpg');
    bad := bad || E'\n  5c: Team-Teilnehmer stimmt mit';
  exception when others then if sqlerrm <> 'own' then bad := bad || E'\n  5c: falscher Fehler ' || sqlerrm; end if; end;
  reset role;
  perform set_config('request.jwt.claims', j1, true);
  set local role authenticated;
  res := dispute_cleanup(rc, k1 || '/d1.jpg');
  if res <> 'pending' then bad := bad || E'\n  5d: erste Meldung ergibt ' || res; end if;
  begin
    perform dispute_cleanup(rc, k1 || '/d1b.jpg');
    bad := bad || E'\n  5e: dasselbe Konto zählt doppelt';
  exception when others then if sqlerrm <> 'already' then bad := bad || E'\n  5e: falscher Fehler ' || sqlerrm; end if; end;
  begin
    insert into cleanup_disputes (cleanup_id, user_id, photo_path)
    select id, x1, k1 || '/d1b.jpg' from cleanups where report_id = rc;
    bad := bad || E'\n  5f: direktes Schreiben in cleanup_disputes';
  exception when insufficient_privilege then null; end;
  begin
    update cleanups set demoted_at = now() where report_id = rc;
    bad := bad || E'\n  5g: demoted_at direkt änderbar';
  exception when insufficient_privilege then null; end;
  begin
    perform cleanup_demote((select id from cleanups where report_id = rc limit 1));
    bad := bad || E'\n  5h: cleanup_demote direkt aufrufbar';
  exception when insufficient_privilege then null; end;
  reset role;
  if (select status from reports where id = rc) <> 'cleaned' then bad := bad || E'\n  5i: eine Meldung stuft schon zurück'; end if;
  perform set_config('request.jwt.claims', j2, true);
  set local role authenticated;
  res := dispute_cleanup(rc, k2 || '/d2.jpg');
  reset role;
  if res <> 'demoted' or (select status from reports where id = rc) <> 'open'
     or not exists (select 1 from cleanups where report_id = rc and user_id = h and demoted_at is not null) then
    bad := bad || E'\n  5j: zweites anderes Konto stuft nicht zurück';
  end if;

  -- ================= 6. Ergänzen: nichts überschrieben, Foto nur unter den Regeln, Tagesgrenze =================
  select categories into cats0 from reports where id = rn;
  -- N ist für h reserviert (wie bei einer laufenden Route): Foto wird nicht Meldefoto
  insert into reservations (report_id, user_id, expires_at) values (rn, h, now() + interval '1 hour');
  perform set_config('request.jwt.claims', j3, true);
  set local role authenticated;
  perform add_to_report(rn, array['gefahr'], 'mehr Glas', k3 || '/a_res.jpg');
  perform add_to_report(ra, '{}', null, k3 || '/a_frei.jpg');
  begin
    insert into report_additions (report_id, categories) values (rn, array['glas']);
    bad := bad || E'\n  6a: direktes Schreiben in report_additions';
  exception when insufficient_privilege then null; end;
  begin
    perform add_to_report(rn, '{}', null, kh || '/sv.jpg');   -- fremdes (und schon benutztes) Foto
    bad := bad || E'\n  6b: fremdes Foto angenommen';
  exception when others then if sqlerrm <> 'photo' then bad := bad || E'\n  6b: falscher Fehler ' || sqlerrm; end if; end;
  begin
    perform add_to_report(rn, array['kleinmuell']);
    bad := bad || E'\n  6c: Altkategorie angenommen';
  exception when others then if sqlerrm <> 'category' then bad := bad || E'\n  6c: falscher Fehler ' || sqlerrm; end if; end;
  for i in 1..18 loop
    perform add_to_report(rq, array['glas']);
  end loop;
  begin
    perform add_to_report(rq, array['glas']);   -- 21. Ergänzung in 24 Stunden
    bad := bad || E'\n  6d: Tagesgrenze 20 nicht wirksam';
  exception when others then if sqlerrm <> 'limit' then bad := bad || E'\n  6d: falscher Fehler ' || sqlerrm; end if; end;
  reset role;
  if (select photo_path from reports where id = rn) is not null then bad := bad || E'\n  6e: Foto trotz fremder Reservierung übernommen'; end if;
  if (select categories from reports where id = rn) is distinct from cats0 then bad := bad || E'\n  6f: Kategorien der Meldung überschrieben'; end if;
  if not (select danger from reports where id = rn) then bad := bad || E'\n  6g: Gefahr nicht gesetzt'; end if;
  if (select photo_path from reports where id = ra) is distinct from k3 || '/a_frei.jpg' then bad := bad || E'\n  6h: Foto ohne Reservierung nicht übernommen'; end if;

  -- ================= 7. Teil Migration 17 (nur wenn ausgeführt) =================
  if to_regprocedure('public.route_points_preview(uuid[])') is null
     or to_regprocedure('public.my_danger_reports()') is null then
    raise notice 'Teil 17 übersprungen: Migration 20261212_17 ist nicht ausgeführt';
  else
    -- Rechte und Aufbau
    if has_function_privilege('anon', 'public.route_points_preview(uuid[])', 'execute')
       or has_function_privilege('anon', 'public.my_danger_reports()', 'execute')
       or has_function_privilege('public', 'public.route_points_preview(uuid[])', 'execute')
       or has_function_privilege('public', 'public.my_danger_reports()', 'execute') then
      bad := bad || E'\n  7a: anon/public darf Funktionen aus 17 ausführen';
    end if;
    if exists (select 1 from pg_proc where oid in ('public.route_points_preview(uuid[])'::regprocedure,
                                                   'public.my_danger_reports()'::regprocedure)
               and (not prosecdef or provolatile <> 's' or not ('search_path=public' = any (coalesce(proconfig, '{}'))))) then
      bad := bad || E'\n  7b: security definer / stable / search_path nicht wie erwartet';
    end if;
    set local role anon;
    begin
      execute 'select public.route_points_preview($1)' using array[rp];
      bad := bad || E'\n  7c: anon darf route_points_preview';
    exception when insufficient_privilege then null; end;
    begin
      execute 'select public.my_danger_reports()';
      bad := bad || E'\n  7d: anon darf my_danger_reports';
    exception when insufficient_privilege then null; end;
    reset role;

    -- Vorschau verrät nichts Fremdes. Zustand jetzt: P ausgeblendet (Fake), G offen mit Foto (Melder m),
    -- A offen mit Foto aus Ergänzung (ohne Konto gemeldet), N ohne Meldefoto und für h reserviert.
    perform set_config('request.jwt.claims', j1, true);
    set local role authenticated;
    execute 'select public.route_points_preview($1)' into x using array[rp];
    if x <> 0 then bad := bad || E'\n  7e: ausgeblendete Meldung zählt'; end if;
    execute 'select public.route_points_preview($1)' into x using array[gen_random_uuid()];
    if x <> 0 then bad := bad || E'\n  7f: nicht vorhandene ID zählt'; end if;
    -- Meldung eines Kontos (G) und ohne Konto (A) sehen gleich aus: verrät nicht, ob/wer gemeldet hat
    execute 'select public.route_points_preview($1)' into x using array[rg];
    execute 'select public.route_points_preview($1)' into i using array[ra];
    if x <> 1 or i <> 1 then bad := bad || E'\n  7g: G/A ergeben ' || x || '/' || i || ' statt 1/1'; end if;
    execute 'select public.route_points_preview($1)' into x using array[rn];
    if x <> 0 then bad := bad || E'\n  7h: reservierte Stelle ohne Foto zählt'; end if;
    -- Fremde Gefahr-Meldungen bleiben unsichtbar
    execute 'select count(*)::int from public.my_danger_reports()' into x;
    if x <> 0 then bad := bad || E'\n  7i: fremde Gefahr-Meldungen sichtbar'; end if;
    begin
      execute 'select public.route_points_preview($1)' using array_fill(rg, array[21]);
      bad := bad || E'\n  7j: mehr als 20 IDs angenommen';
    exception when others then if sqlerrm <> 'too_many' then bad := bad || E'\n  7j: falscher Fehler ' || sqlerrm; end if; end;
    reset role;
    -- Melder sieht seine eigene Gefahr-Meldung, für ihn zählt sie 0 (eigene)
    perform set_config('request.jwt.claims', jm, true);
    set local role authenticated;
    execute 'select count(*)::int from public.my_danger_reports() d where d = $1' into x using rg;
    if x <> 1 then bad := bad || E'\n  7k: eigene Gefahr-Meldung fehlt'; end if;
    execute 'select public.route_points_preview($1)' into x using array[rg];
    if x <> 0 then bad := bad || E'\n  7l: eigene Meldung zählt'; end if;
    reset role;
  end if;

  perform set_config('request.jwt.claims', '', true);
  if bad <> '' then
    raise exception 'pruefung_2026_12 test failed: %', bad;
  end if;
end;
$$;

select 'pruefung_2026_12 test ok' as ergebnis;
rollback;
