-- Clean Veedel – Tests für „Hier ist nicht sauber“ / Zurückstufen (Migration 20261205_16)
-- Ausführen nach den Migrationen _14 bis _16 im SQL Editor (als postgres). Legt Testkonten, Testmeldungen,
-- Test-Fotoeinträge und eine Team-Route an und nimmt am Ende ALLES wieder zurück (rollback).
-- Ergebnis: Zeile 'zurueckstufen test ok' oder Abbruch mit 'zurueckstufen test failed: …'.
begin;

do $$
declare
  m  uuid := gen_random_uuid();   -- meldet
  h  uuid := gen_random_uuid();   -- räumt auf
  v1 uuid := gen_random_uuid();   -- meldet „nicht sauber“
  v2 uuid := gen_random_uuid();
  v3 uuid := gen_random_uuid();
  v4 uuid := gen_random_uuid();   -- Tagesgrenze
  g1 uuid := gen_random_uuid();   -- räumt für die Tagesgrenze auf
  g2 uuid := gen_random_uuid();
  th uuid := gen_random_uuid();   -- Host der Team-Route
  tm uuid := gen_random_uuid();   -- Teilnehmer
  rr uuid := gen_random_uuid();   -- meldet die Stelle der Team-Route
  u  uuid;
  kh text; k1 text; k2 text; k3 text; k4 text; kth text;
  rx uuid; ry uuid; rz uuid; rt uuid; x uuid;
  many uuid[] := '{}';
  route json; tok text; rid uuid;
  s0 json; s1 json; rank0 bigint; rank1 bigint; p0 int; p1 int; a0 int; a1 int;
  t text;
  bad text := '';
  i int;
  lat0 double precision := 50.9480; lng0 double precision := 6.9200;   -- Ehrenfeld/Neustadt-Nord, je ca. 110 m auseinander
  jwt_h text; jwt_m text; jwt_1 text; jwt_2 text; jwt_3 text; jwt_4 text; jwt_th text; jwt_tm text; jwt_rr text;
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select x2, 'test-zs-' || x2 || '@example.invalid', '{"display_name":"Testzs"}', 'authenticated', 'authenticated'
  from unnest(array[m, h, v1, v2, v3, v4, g1, g2, th, tm, rr]) x2;
  select photo_key::text into kh  from profiles where id = h;
  select photo_key::text into k1  from profiles where id = v1;
  select photo_key::text into k2  from profiles where id = v2;
  select photo_key::text into k3  from profiles where id = v3;
  select photo_key::text into k4  from profiles where id = v4;
  select photo_key::text into kth from profiles where id = th;
  jwt_h  := json_build_object('sub', h,  'role', 'authenticated')::text;
  jwt_m  := json_build_object('sub', m,  'role', 'authenticated')::text;
  jwt_1  := json_build_object('sub', v1, 'role', 'authenticated')::text;
  jwt_2  := json_build_object('sub', v2, 'role', 'authenticated')::text;
  jwt_3  := json_build_object('sub', v3, 'role', 'authenticated')::text;
  jwt_4  := json_build_object('sub', v4, 'role', 'authenticated')::text;
  jwt_th := json_build_object('sub', th, 'role', 'authenticated')::text;
  jwt_tm := json_build_object('sub', tm, 'role', 'authenticated')::text;
  jwt_rr := json_build_object('sub', rr, 'role', 'authenticated')::text;

  insert into storage.objects (bucket_id, name, owner_id)
  select 'photos', kh || '/' || n || '.jpg', h::text from unnest(array['vx', 'nx', 'vy', 'ny']) n;
  insert into storage.objects (bucket_id, name, owner_id)
  select 'photos', k1 || '/' || n || '.jpg', v1::text from unnest(array['d_x', 'd_y', 'd_z', 'd_t', 'vx2', 'nx2']) n;
  insert into storage.objects (bucket_id, name, owner_id)
  select 'photos', k2 || '/' || n || '.jpg', v2::text from unnest(array['d_x', 'd_x_b', 'd_y', 'd_z']) n;
  insert into storage.objects (bucket_id, name, owner_id)
  select 'photos', k3 || '/' || n || '.jpg', v3::text from unnest(array['d_t', 'add']) n;
  insert into storage.objects (bucket_id, name, owner_id)
  select 'photos', k4 || '/d_' || i2 || '.jpg', v4::text from generate_series(1, 11) i2;
  insert into storage.objects (bucket_id, name, owner_id)
  select 'photos', kth || '/' || n || '.jpg', th::text from unnest(array['vt', 'nt']) n;

  -- ================= X: Grundfall =================
  insert into reports (lat, lng, categories, reporter_id) values (lat0, lng0, array['plastik'], m) returning id into rx;
  s0 := get_stats();
  select coalesce(sum(ecken), 0) into rank0 from veedel_ranking();
  perform set_config('request.jwt.claims', jwt_h, true);
  p0 := (my_profile()->>'punkte')::int;
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (rx, h, 'fotos', 'muellsack', kh || '/vx.jpg', kh || '/nx.jpg');
  p1 := (my_profile()->>'punkte')::int;
  if p1 <> p0 + 1 then bad := bad || E'\n  0: Vorbereitung, Beseitigung bringt keinen Punkt'; end if;
  s1 := get_stats();
  select coalesce(sum(ecken), 0) into rank1 from veedel_ranking();
  if (s1->>'clean_week')::int <> (s0->>'clean_week')::int + 1 or (s1->>'active')::int <> (s0->>'active')::int + 1
     or rank1 <> rank0 + 1 then bad := bad || E'\n  0: Vorbereitung, Zahlen steigen nicht'; end if;

  -- 1. Nur mit Konto, nur über die Funktion
  perform set_config('request.jwt.claims', '', true);
  begin
    perform dispute_cleanup(rx, k1 || '/d_x.jpg');
    bad := bad || E'\n  1: ohne Konto angenommen';
  exception when others then if sqlerrm <> 'login' then bad := bad || E'\n  1: falscher Fehler ' || sqlerrm; end if; end;
  set local role anon;
  begin
    perform dispute_cleanup(rx, k1 || '/d_x.jpg');
    bad := bad || E'\n  1b: anon darf dispute_cleanup aufrufen';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  1b: falscher Fehler ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claims', jwt_1, true);
  set local role authenticated;
  begin
    insert into cleanup_disputes (cleanup_id, user_id, photo_path)
    select id, v1, k1 || '/d_x.jpg' from cleanups where report_id = rx;
    bad := bad || E'\n  1c: direktes Eintragen erlaubt';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  1c: falscher Fehler ' || sqlerrm;
  end;
  begin
    update cleanups set demoted_at = now() where report_id = rx;
    bad := bad || E'\n  1d: demoted_at direkt änderbar';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  1d: falscher Fehler ' || sqlerrm;
  end;
  reset role;

  -- 2. Wer abgehakt oder gemeldet hat, stimmt nicht mit (auch nicht über die API)
  perform set_config('request.jwt.claims', jwt_h, true);
  set local role authenticated;
  begin
    perform dispute_cleanup(rx, kh || '/vy.jpg');
    bad := bad || E'\n  2: Beseitiger durfte mitstimmen';
  exception when others then if sqlerrm <> 'own' then bad := bad || E'\n  2: falscher Fehler ' || sqlerrm; end if; end;
  reset role;
  perform set_config('request.jwt.claims', jwt_m, true);
  begin
    perform dispute_cleanup(rx, kh || '/vy.jpg');
    bad := bad || E'\n  2b: Melder durfte mitstimmen';
  exception when others then if sqlerrm <> 'own' then bad := bad || E'\n  2b: falscher Fehler ' || sqlerrm; end if; end;

  -- 3. Erstes Konto: bleibt grün
  perform set_config('request.jwt.claims', jwt_1, true);
  begin
    perform dispute_cleanup(rx, null);
    bad := bad || E'\n  3: ohne Foto angenommen';
  exception when others then if sqlerrm <> 'photo' then bad := bad || E'\n  3: falscher Fehler ' || sqlerrm; end if; end;
  begin
    perform dispute_cleanup(rx, kh || '/vy.jpg');   -- fremdes Foto
    bad := bad || E'\n  3b: fremdes Foto angenommen';
  exception when others then if sqlerrm <> 'photo' then bad := bad || E'\n  3b: falscher Fehler ' || sqlerrm; end if; end;
  set local role authenticated;
  t := dispute_cleanup(rx, k1 || '/d_x.jpg', 'Liegt wieder alles da');
  reset role;
  if t <> 'pending' or (select status from reports where id = rx) <> 'cleaned' then bad := bad || E'\n  3c: nach erstem Konto nicht mehr grün (' || t || ')'; end if;
  begin
    perform dispute_cleanup(rx, k1 || '/d_y.jpg');
    bad := bad || E'\n  3d: zweimal dasselbe Konto';
  exception when others then if sqlerrm <> 'already' then bad := bad || E'\n  3d: falscher Fehler ' || sqlerrm; end if; end;

  -- Öffentlich lesbar: Foto und Text, nicht das Konto
  perform set_config('request.jwt.claims', '', true);
  set local role anon;
  if not exists (select 1 from cleanup_disputes where photo_path = k1 || '/d_x.jpg') then bad := bad || E'\n  3e: nicht lesbar'; end if;
  begin
    perform user_id from cleanup_disputes limit 1;
    bad := bad || E'\n  3f: user_id öffentlich lesbar';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  3f: falscher Fehler ' || sqlerrm;
  end;
  reset role;

  -- 4. Zweites Konto: zurückgestuft
  perform set_config('request.jwt.claims', jwt_2, true);
  begin
    perform dispute_cleanup(rx, k1 || '/d_y.jpg');   -- Foto von v1
    bad := bad || E'\n  4: fremdes Foto angenommen';
  exception when others then if sqlerrm <> 'photo' then bad := bad || E'\n  4: falscher Fehler ' || sqlerrm; end if; end;
  begin
    perform dispute_cleanup(rx, k2 || '/d_x_b.jpg', 'du penner');
    bad := bad || E'\n  4b: Wortfilter greift nicht';
  exception when others then if sqlerrm <> 'wording' then bad := bad || E'\n  4b: falscher Fehler ' || sqlerrm; end if; end;
  t := dispute_cleanup(rx, k2 || '/d_x.jpg');
  if t <> 'demoted' then bad := bad || E'\n  4c: nicht zurückgestuft (' || t || ')'; end if;
  if (select status from reports where id = rx) <> 'open' or (select cleaned_at from reports where id = rx) is not null then
    bad := bad || E'\n  4d: Meldung nicht wieder offen';
  end if;
  if not exists (select 1 from cleanups where report_id = rx and demoted_at is not null and after_photo_path = kh || '/nx.jpg') then
    bad := bad || E'\n  4e: alte Beseitigung nicht erhalten';
  end if;
  perform set_config('request.jwt.claims', jwt_h, true);
  if (my_profile()->>'punkte')::int <> p0 then bad := bad || E'\n  4f: Punkte nicht abgezogen'; end if;
  s1 := get_stats();
  select coalesce(sum(ecken), 0) into rank1 from veedel_ranking();
  if (s1->>'clean_week')::int <> (s0->>'clean_week')::int or (s1->>'active')::int <> (s0->>'active')::int
     or (s1->>'cleaned')::int <> (s0->>'cleaned')::int or rank1 <> rank0 then
    bad := bad || E'\n  4g: Rangliste/Ecken/aktiv nicht angepasst ' || s0::text || ' → ' || s1::text;
  end if;
  perform set_config('request.jwt.claims', jwt_3, true);
  begin
    perform dispute_cleanup(rx, k3 || '/d_t.jpg');
    bad := bad || E'\n  4h: offene Stelle angefochten';
  exception when others then if sqlerrm <> 'not_clean' then bad := bad || E'\n  4h: falscher Fehler ' || sqlerrm; end if; end;

  -- 5. Danach: erweitern, Zurückgestufter wartet 24 h, andere hakt neu ab; Foto der Anfechtung nicht wiederverwendbar
  perform add_to_report(rx, array['flaschen'], null, k3 || '/add.jpg');
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (rx, h, 'ohne_foto', 'tuete');
    bad := bad || E'\n  5: Zurückgestufter durfte sofort neu abhaken';
  exception when others then if sqlerrm <> 'demoted_wait' then bad := bad || E'\n  5: falscher Fehler ' || sqlerrm; end if; end;
  begin
    insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
    values (rx, v1, 'fotos', 'tuete', k1 || '/vx2.jpg', k1 || '/d_x.jpg');
    bad := bad || E'\n  5b: Foto der Anfechtung als Nachher-Foto angenommen';
  exception when others then if sqlerrm <> 'photo' then bad := bad || E'\n  5b: falscher Fehler ' || sqlerrm; end if; end;
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (rx, v1, 'fotos', 'tuete', k1 || '/vx2.jpg', k1 || '/nx2.jpg');
  if (select status from reports where id = rx) <> 'cleaned'
     or (select count(*) from cleanups where report_id = rx) <> 2
     or (select count(*) from cleanups where report_id = rx and demoted_at is null) <> 1 then
    bad := bad || E'\n  5c: neu abhaken hat nicht geklappt';
  end if;
  begin
    perform restore_demotion(rx);
    bad := bad || E'\n  5d: Wiederherstellen trotz neuer Beseitigung';
  exception when others then if sqlerrm <> 'not_open' then bad := bad || E'\n  5d: falscher Fehler ' || sqlerrm; end if; end;

  -- ================= Y: Wiederherstellen =================
  insert into reports (lat, lng, categories, reporter_id) values (lat0 + 0.001, lng0, array['papier'], m) returning id into ry;
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (ry, h, 'fotos', 'tuete', kh || '/vy.jpg', kh || '/ny.jpg');
  if (select counts from cleanups where report_id = ry) then bad := bad || E'\n  6: Paar-Regel nach Zurückstufen freigegeben'; end if;
  perform set_config('request.jwt.claims', jwt_1, true); perform dispute_cleanup(ry, k1 || '/d_y.jpg');
  perform set_config('request.jwt.claims', jwt_2, true); perform dispute_cleanup(ry, k2 || '/d_y.jpg');
  if (select status from reports where id = ry) <> 'open' then bad := bad || E'\n  6b: Y nicht zurückgestuft'; end if;
  perform set_config('request.jwt.claims', '', true);
  perform restore_demotion(ry);
  if (select status from reports where id = ry) <> 'cleaned'
     or exists (select 1 from cleanups where report_id = ry and demoted_at is not null)
     or exists (select 1 from cleanup_disputes d join cleanups c on c.id = d.cleanup_id where c.report_id = ry) then
    bad := bad || E'\n  6c: restore_demotion';
  end if;
  begin
    perform restore_demotion(ry);
    bad := bad || E'\n  6d: zweimal wiederhergestellt';
  exception when others then if sqlerrm <> 'not_open' then bad := bad || E'\n  6d: falscher Fehler ' || sqlerrm; end if; end;

  -- ================= Z: 24-Stunden-Sperre läuft ab =================
  insert into reports (lat, lng, categories, reporter_id) values (lat0 + 0.002, lng0, array['glas'], m) returning id into rz;
  insert into cleanups (report_id, user_id, kind, disposal) values (rz, h, 'ohne_foto', 'tuete');
  perform set_config('request.jwt.claims', jwt_1, true); perform dispute_cleanup(rz, k1 || '/d_z.jpg');
  perform set_config('request.jwt.claims', jwt_2, true); perform dispute_cleanup(rz, k2 || '/d_z.jpg');
  update cleanups set demoted_at = now() - interval '25 hours' where report_id = rz and demoted_at is not null;
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (rz, h, 'ohne_foto', 'tuete');
  exception when others then bad := bad || E'\n  7: nach 24 h nicht wieder abhakbar: ' || sqlerrm; end;

  -- ================= Team-Route =================
  insert into reports (lat, lng, categories, reporter_id) values (lat0 + 0.003, lng0, array['kippen'], rr) returning id into rt;
  perform set_config('request.jwt.claims', jwt_th, true);
  route := create_team_route(array[rt]);
  tok := route->>'token'; rid := (route->>'route_id')::uuid;
  perform set_config('request.jwt.claims', jwt_tm, true);
  perform join_team_route(tok);
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (rt, th, 'fotos', 'tuete', kth || '/vt.jpg', kth || '/nt.jpg');
  perform set_config('request.jwt.claims', jwt_th, true);
  if finish_team_route(rid) <> 1 then bad := bad || E'\n  8: Vorbereitung, Host hat nicht 1 Punkt'; end if;
  if (select punkte from team_totals where user_id = th) <> 1 or (select routen from team_totals where user_id = th) <> 1
     or (select routen from team_totals where user_id = tm) <> 1 then bad := bad || E'\n  8: Vorbereitung, team_totals'; end if;
  a0 := (get_stats()->>'active')::int;
  foreach u in array array[tm, th, rr] loop
    perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
    begin
      perform dispute_cleanup(rt, k3 || '/d_t.jpg');
      bad := bad || E'\n  8b: Beteiligte durften mitstimmen';
    exception when others then if sqlerrm <> 'own' then bad := bad || E'\n  8b: falscher Fehler ' || sqlerrm; end if; end;
  end loop;
  perform set_config('request.jwt.claims', jwt_1, true); perform dispute_cleanup(rt, k1 || '/d_t.jpg');
  perform set_config('request.jwt.claims', jwt_3, true); t := dispute_cleanup(rt, k3 || '/d_t.jpg');
  if t <> 'demoted' then bad := bad || E'\n  8c: Team-Stelle nicht zurückgestuft'; end if;
  if (select punkte from team_totals where user_id = th) <> 0 or (select routen from team_totals where user_id = th) <> 0
     or (select routen from team_totals where user_id = tm) <> 0 then
    bad := bad || E'\n  8d: Team-Punkte/Routen nicht abgezogen';
  end if;
  a1 := (get_stats()->>'active')::int;
  if a1 <> a0 - 2 then bad := bad || E'\n  8e: aktiv ' || a0 || ' → ' || a1 || ' statt −2 (Host und Teilnehmer)'; end if;
  perform set_config('request.jwt.claims', jwt_th, true);
  if (my_profile()->>'team_routen')::int <> 0 then bad := bad || E'\n  8f: Profil zeigt Team-Route noch'; end if;
  perform set_config('request.jwt.claims', '', true);
  perform restore_demotion(rt);
  if (select punkte from team_totals where user_id = th) <> 1 or (select routen from team_totals where user_id = tm) <> 1
     or (get_stats()->>'active')::int <> a0 then
    bad := bad || E'\n  8g: Wiederherstellen der Team-Stelle';
  end if;

  -- ================= Tagesgrenze 10 =================
  for i in 1..11 loop
    insert into reports (lat, lng, categories, reporter_id) values (lat0 + 0.004 + 0.0011 * i, lng0, array['plastik'], m) returning id into x;
    insert into cleanups (report_id, user_id, kind, disposal) values (x, case when i <= 6 then g1 else g2 end, 'ohne_foto', 'tuete');
    many := many || x;
  end loop;
  perform set_config('request.jwt.claims', jwt_4, true);
  for i in 1..10 loop perform dispute_cleanup(many[i], k4 || '/d_' || i || '.jpg'); end loop;
  begin
    perform dispute_cleanup(many[11], k4 || '/d_11.jpg');
    bad := bad || E'\n  9: 11. Meldung angenommen';
  exception when others then if sqlerrm <> 'limit' then bad := bad || E'\n  9: falscher Fehler ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', '', true);

  if bad <> '' then
    raise exception 'zurueckstufen test failed:%', bad;
  end if;
  raise notice 'zurueckstufen test ok';
end;
$$;

rollback;

select 'zurueckstufen test ok' as ergebnis;
