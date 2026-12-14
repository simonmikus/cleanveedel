-- Clean Veedel – Test für Punkte-Vorschau und eigene Gefahr-Meldungen (Migration 20261212_17)
-- Ausführen nach der Migration im SQL Editor (als postgres). Legt Testkonten, Testmeldungen und
-- Test-Fotoeinträge an und nimmt am Ende ALLES wieder zurück (rollback).
-- Ergebnis: Zeile 'routenpunkte test ok' oder Abbruch mit 'routenpunkte test failed: …'.
begin;

do $$
declare
  u_rep uuid := gen_random_uuid();   -- meldet A, B, C, D, F
  u_me  uuid := gen_random_uuid();   -- plant die Route, meldet E selbst
  u_oth uuid := gen_random_uuid();   -- reserviert B
  k_rep text; k_me text;
  a uuid; b uuid; c uuid; d uuid; e uuid; f uuid;
  x int;
  bad text := '';
  lat0 double precision := 50.9450; lng0 double precision := 6.9200;   -- Ehrenfeld/Neustadt, je ca. 150 m auseinander
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select id, 'test-rp-' || id || '@example.invalid', '{"display_name":"Testroute"}', 'authenticated', 'authenticated'
  from unnest(array[u_rep, u_me, u_oth]) as id;
  select photo_key::text into k_rep from profiles where id = u_rep;
  select photo_key::text into k_me  from profiles where id = u_me;

  insert into storage.objects (bucket_id, name, owner_id) values
    ('photos', k_rep || '/a.jpg', u_rep::text), ('photos', k_rep || '/b.jpg', u_rep::text),
    ('photos', k_rep || '/d.jpg', u_rep::text), ('photos', k_rep || '/f.jpg', u_rep::text),
    ('photos', k_me  || '/e.jpg', u_me::text),  ('photos', k_me  || '/nachher_f.jpg', u_me::text);

  insert into reports (lat, lng, categories, photo_path, reporter_id) values (lat0,          lng0, array['plastik'], k_rep || '/a.jpg', u_rep) returning id into a;
  insert into reports (lat, lng, categories, photo_path, reporter_id) values (lat0 + 0.0015, lng0, array['glas'],    k_rep || '/b.jpg', u_rep) returning id into b;
  insert into reports (lat, lng, categories, reporter_id)             values (lat0 + 0.0030, lng0, array['kippen'],  u_rep)                    returning id into c;
  insert into reports (lat, lng, categories, photo_path, reporter_id) values (lat0 + 0.0045, lng0, array['scherben', 'gefahr'], k_rep || '/d.jpg', u_rep) returning id into d;
  insert into reports (lat, lng, categories, photo_path, reporter_id) values (lat0 + 0.0060, lng0, array['papier'],  k_me  || '/e.jpg', u_me)  returning id into e;
  insert into reports (lat, lng, categories, photo_path, reporter_id) values (lat0 + 0.0075, lng0, array['plastik'], k_rep || '/f.jpg', u_rep) returning id into f;
  insert into reservations (report_id, user_id, expires_at) values (b, u_oth, now() + interval '1 hour');

  -- 1: ohne Anmeldung nicht
  perform set_config('request.jwt.claims', '', true);
  begin
    perform route_points_preview(array[a]);
    bad := bad || E'\n  1: ohne Konto ging es';
  exception when others then
    if sqlerrm <> 'login' then bad := bad || E'\n  1: falscher Fehler ' || sqlerrm; end if;
  end;

  -- 2: A zählt; B (für anderes Konto reserviert), C (ohne Foto), E (eigene Meldung) zählen 0; D (Gefahr, mit Foto) zählt
  perform set_config('request.jwt.claims', json_build_object('sub', u_me, 'role', 'authenticated')::text, true);
  x := route_points_preview(array[a, b, c, e]);
  if x <> 1 then bad := bad || E'\n  2: A,B,C,E ergibt ' || x || ' statt 1'; end if;
  x := route_points_preview(array[e]);
  if x <> 0 then bad := bad || E'\n  2: eigene Meldung zählt ' || x; end if;
  x := route_points_preview(array[a, d]);
  if x <> 2 then bad := bad || E'\n  2: A,D ergibt ' || x || ' statt 2'; end if;

  -- 3: doppelte IDs zählen einmal, leere Liste 0, mehr als 20 abgelehnt
  x := route_points_preview(array[a, a, a]);
  if x <> 1 then bad := bad || E'\n  3: doppelte IDs ergeben ' || x; end if;
  if route_points_preview('{}'::uuid[]) <> 0 then bad := bad || E'\n  3: leere Liste nicht 0'; end if;
  begin
    perform route_points_preview(array_fill(a, array[21]));
    bad := bad || E'\n  3: 21 Stellen gingen durch';
  exception when others then
    if sqlerrm <> 'too_many' then bad := bad || E'\n  3: falscher Fehler ' || sqlerrm; end if;
  end;

  -- 4: für das reservierende Konto zählt B
  perform set_config('request.jwt.claims', json_build_object('sub', u_oth, 'role', 'authenticated')::text, true);
  x := route_points_preview(array[b]);
  if x <> 1 then bad := bad || E'\n  4: eigene Reservierung ergibt ' || x || ' statt 1'; end if;

  -- 5: Paar-Regel wird nicht eingerechnet: u_me punktet bei F (Melder u_rep), A bleibt in der Vorschau 1
  perform set_config('request.jwt.claims', json_build_object('sub', u_me, 'role', 'authenticated')::text, true);
  insert into cleanups (report_id, user_id, kind, disposal, after_photo_path)
  values (f, u_me, 'nachher', 'muelleimer', k_me || '/nachher_f.jpg');
  if not (select counts from cleanups where report_id = f and user_id = u_me) then
    bad := bad || E'\n  5: Vorbereitung, Beseitigung von F zählt nicht';
  end if;
  x := route_points_preview(array[a, f]);
  if x <> 1 then bad := bad || E'\n  5: A + beseitigtes F ergibt ' || x || ' statt 1 (F ist nicht mehr offen)'; end if;
  -- bewusst: A bleibt 1, obwohl der Trigger wegen der Paar-Regel (u_me hat schon bei u_rep gepunktet) 0 gäbe
  x := route_points_preview(array[a]);
  if x <> 1 then bad := bad || E'\n  5: Paar-Regel wurde eingerechnet (' || x || ')'; end if;

  -- 5b: Meldefoto nicht wirklich hochgeladen (Storage-Eintrag fehlt): zählt 0
  -- (Supabase verbietet direktes Löschen aus storage.objects, darum zeigt D auf einen Pfad ohne Storage-Eintrag;
  --  auf reports gibt es keinen Update-Trigger)
  update reports set photo_path = k_rep || '/nie_hochgeladen.jpg' where id = d;
  x := route_points_preview(array[d]);
  if x <> 0 then bad := bad || E'\n  5b: fehlendes Meldefoto zählt ' || x; end if;

  -- 6: eigene offene Gefahr-Meldungen (D bleibt offen, auch ohne Storage-Eintrag): u_rep sieht D (nicht A), u_me sieht keine fremde
  perform set_config('request.jwt.claims', json_build_object('sub', u_rep, 'role', 'authenticated')::text, true);
  if not exists (select 1 from my_danger_reports() m where m = d) then bad := bad || E'\n  6: D fehlt'; end if;
  if exists (select 1 from my_danger_reports() m where m = a) then bad := bad || E'\n  6: A ist keine Gefahr'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', u_me, 'role', 'authenticated')::text, true);
  if exists (select 1 from my_danger_reports() m where m = d) then bad := bad || E'\n  6: fremde Gefahr-Meldung sichtbar'; end if;

  -- 7: Rechte: anon darf beide Funktionen nicht ausführen, authenticated schon
  if has_function_privilege('anon', 'public.route_points_preview(uuid[])', 'execute') then bad := bad || E'\n  7: anon darf Vorschau'; end if;
  if has_function_privilege('anon', 'public.my_danger_reports()', 'execute') then bad := bad || E'\n  7: anon darf Gefahr-Liste'; end if;
  if not has_function_privilege('authenticated', 'public.route_points_preview(uuid[])', 'execute') then bad := bad || E'\n  7: authenticated darf Vorschau nicht'; end if;
  if not has_function_privilege('authenticated', 'public.my_danger_reports()', 'execute') then bad := bad || E'\n  7: authenticated darf Gefahr-Liste nicht'; end if;

  perform set_config('request.jwt.claims', '', true);
  if bad <> '' then
    raise exception 'routenpunkte test failed: %', bad;
  end if;
end;
$$;

select 'routenpunkte test ok' as ergebnis;
rollback;
