-- Clean Veedel – Tests für die Veedel-Rangliste mit Aktiven (Migration 20261203_11_rangliste_aktive)
-- Ausführen nach der Migration _11 im SQL Editor (als postgres). Legt Testkonten, Testmeldungen und
-- Test-Fotoeinträge an und nimmt am Ende ALLES wieder zurück (rollback), auch die Tageszahl.
-- Ergebnis: Zeile 'rangliste test ok' oder Abbruch mit 'rangliste test failed: …'.
begin;

do $$
declare
  ua uuid := gen_random_uuid();   -- Heimat Dünnwald, aktiv (Fotos, vor 2 Tagen)
  ub uuid := gen_random_uuid();   -- Heimat Dünnwald, aktiv (2× Fotos vor 2 Tagen, eine für Höhenhaus)
  uc uuid := gen_random_uuid();   -- Heimat Dünnwald, nur ohne Foto → nicht aktiv
  ud uuid := gen_random_uuid();   -- Heimat Dünnwald, Beseitigung mit Fotos vor 40 Tagen → nicht aktiv
  ue uuid := gen_random_uuid();   -- kein Heimat-Veedel, aktiv
  uf uuid := gen_random_uuid();   -- Heimat Dünnwald, Fotos erst heute → zählt erst ab morgen
  ka text; kb text; kd text; ke text; kf text;
  r1 uuid; r2 uuid; r3 uuid; r4 uuid; r5 uuid; r6 uuid; r7 uuid;
  d0 record; d1 record; h0 record; h1 record;
  cols text;
  ad0 int; ah0 int; ad1 int; ah1 int;   -- Aktive direkt aus der Tageszahl (auch für Veedel ohne Ecken)
  bad text := '';
  lat0 double precision := 51.0050; lng0 double precision := 7.0300;   -- Dünnwald
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select id, 'test-rang-' || id || '@example.invalid', '{"display_name":"Testrang"}', 'authenticated', 'authenticated'
  from unnest(array[ua, ub, uc, ud, ue, uf]) as id;
  update profiles set stadtteil = 'Dünnwald' where id in (ua, ub, uc, ud, uf);
  select photo_key::text into ka from profiles where id = ua;
  select photo_key::text into kb from profiles where id = ub;
  select photo_key::text into kd from profiles where id = ud;
  select photo_key::text into ke from profiles where id = ue;
  select photo_key::text into kf from profiles where id = uf;
  insert into storage.objects (bucket_id, name, owner_id) values
    ('photos', ka || '/r_v1.jpg', ua::text), ('photos', ka || '/r_n1.jpg', ua::text),
    ('photos', kb || '/r_v2.jpg', ub::text), ('photos', kb || '/r_n2.jpg', ub::text),
    ('photos', kb || '/r_v3.jpg', ub::text), ('photos', kb || '/r_n3.jpg', ub::text),
    ('photos', kd || '/r_v4.jpg', ud::text), ('photos', kd || '/r_n4.jpg', ud::text),
    ('photos', ke || '/r_v5.jpg', ue::text), ('photos', ke || '/r_n5.jpg', ue::text),
    ('photos', kf || '/r_v6.jpg', uf::text), ('photos', kf || '/r_n6.jpg', uf::text);

  -- Vorher-Stand (echte Daten bleiben unberührt)
  perform refresh_veedel_aktive();
  select coalesce(max(ecken), 0) as ecken, coalesce(max(aktive), 0) as aktive into d0 from veedel_ranking() where stadtteil = 'Dünnwald';
  select coalesce(max(ecken), 0) as ecken, coalesce(max(aktive), 0) as aktive into h0 from veedel_ranking() where stadtteil = 'Höhenhaus';
  select coalesce(max(aktive), 0) into ad0 from veedel_aktive where stadtteil = 'Dünnwald';
  select coalesce(max(aktive), 0) into ah0 from veedel_aktive where stadtteil = 'Höhenhaus';

  insert into reports (lat, lng, category) values (lat0,          lng0, 'kleinmuell') returning id into r1;
  insert into reports (lat, lng, category) values (lat0 + 0.0015, lng0, 'kleinmuell') returning id into r2;
  insert into reports (lat, lng, category) values (lat0 + 0.0030, lng0, 'kleinmuell') returning id into r3;
  insert into reports (lat, lng, category) values (lat0 + 0.0045, lng0, 'kleinmuell') returning id into r4;
  insert into reports (lat, lng, category) values (lat0 + 0.0060, lng0, 'kleinmuell') returning id into r5;
  insert into reports (lat, lng, category) values (lat0 + 0.0075, lng0, 'kleinmuell') returning id into r6;
  insert into reports (lat, lng, category) values (lat0 + 0.0090, lng0, 'kleinmuell') returning id into r7;

  insert into cleanups (report_id, user_id, kind, disposal, stadtteil, before_photo_path, after_photo_path) values
    (r1, ua, 'fotos', 'muellsack', 'Dünnwald',  ka || '/r_v1.jpg', ka || '/r_n1.jpg'),
    (r2, ub, 'fotos', 'muellsack', 'Dünnwald',  kb || '/r_v2.jpg', kb || '/r_n2.jpg'),
    (r3, ub, 'fotos', 'muellsack', null,        kb || '/r_v3.jpg', kb || '/r_n3.jpg'),   -- Fundort Dünnwald
    (r5, ud, 'fotos', 'muellsack', 'Dünnwald',  kd || '/r_v4.jpg', kd || '/r_n4.jpg'),
    (r6, ue, 'fotos', 'muellsack', 'Dünnwald',  ke || '/r_v5.jpg', ke || '/r_n5.jpg'),
    (r7, uf, 'fotos', 'muellsack', 'Dünnwald',  kf || '/r_v6.jpg', kf || '/r_n6.jpg');
  insert into cleanups (report_id, user_id, kind, disposal) values (r4, uc, 'ohne_foto', 'tuete');
  -- vor 2 Tagen: ua, ub, ue, uc; vor 40 Tagen: ud; heute: uf
  update cleanups set created_at = now() - interval '2 days' where report_id in (r1, r2, r3, r4, r6);
  update cleanups set created_at = now() - interval '40 days' where report_id = r5;
  -- ub: eine Beseitigung für Höhenhaus gezählt (ub bleibt Aktiver in Dünnwald, nicht in Höhenhaus)
  update cleanups set stadtteil = 'Höhenhaus' where report_id = r3;

  -- 1. Ohne Neuberechnung ändert sich „aktive“ nicht (nur einmal täglich)
  select coalesce(max(aktive), 0) into ad1 from veedel_aktive where stadtteil = 'Dünnwald';
  if ad1 <> ad0 then bad := bad || E'\n  1: aktive änderte sich sofort statt erst bei der Tagesberechnung'; end if;

  perform refresh_veedel_aktive();
  select coalesce(max(ecken), 0) as ecken, coalesce(max(aktive), 0) as aktive into d1 from veedel_ranking() where stadtteil = 'Dünnwald';
  select coalesce(max(ecken), 0) as ecken, coalesce(max(aktive), 0) as aktive into h1 from veedel_ranking() where stadtteil = 'Höhenhaus';
  select coalesce(max(aktive), 0) into ad1 from veedel_aktive where stadtteil = 'Dünnwald';
  select coalesce(max(aktive), 0) into ah1 from veedel_aktive where stadtteil = 'Höhenhaus';

  -- 2. Ecken: Dünnwald +4 (ua, ub, ue, uf heute), ohne_foto und alte zählen nicht; Höhenhaus +1
  if d1.ecken - d0.ecken <> 4 then bad := bad || E'\n  2: Dünnwald Ecken +' || (d1.ecken - d0.ecken) || ' statt +4'; end if;
  if h1.ecken - h0.ecken <> 1 then bad := bad || E'\n  2: Höhenhaus Ecken +' || (h1.ecken - h0.ecken) || ' statt +1'; end if;

  -- 3. Aktive: Dünnwald +2 (ua, ub; nicht uc ohne Foto, nicht ud alt, nicht ue ohne Heimat, nicht uf heute)
  if ad1 - ad0 <> 2 then bad := bad || E'\n  3: Dünnwald Aktive +' || (ad1 - ad0) || ' statt +2'; end if;
  if ah1 - ah0 <> 0 then bad := bad || E'\n  3: Höhenhaus Aktive +' || (ah1 - ah0) || ' statt +0'; end if;

  -- 4. Sortierung: absteigend nach Ecken, keine Zeile ohne Veedel
  if exists (select 1 from (select v.ecken, lag(v.ecken) over (order by v.n) as vor
                            from veedel_ranking() with ordinality as v(stadtteil, ecken, aktive, n)) x
             where x.vor < x.ecken) then
    bad := bad || E'\n  4: nicht absteigend nach Ecken sortiert'; end if;
  if exists (select 1 from veedel_ranking() where stadtteil is null) then bad := bad || E'\n  4: Zeile ohne Veedel'; end if;

  -- 5. Nur drei Spalten: Veedel, Ecken, Aktive (keine Namen oder IDs)
  select string_agg(a.attname, ',' order by a.attnum) into cols
  from pg_proc p, unnest(p.proargnames, p.proargmodes) with ordinality as a(attname, mode, attnum)
  where p.oid = 'public.veedel_ranking()'::regprocedure and a.mode = 't';
  if cols <> 'stadtteil,ecken,aktive' then bad := bad || E'\n  5: Spalten ' || cols; end if;

  -- 6. Rechte: Rangliste für alle; Tageszahl und Neuberechnung nicht über die API; profiles für anon ohne Leserecht
  if not has_function_privilege('anon', 'public.veedel_ranking()', 'execute') then bad := bad || E'\n  6: anon darf Rangliste nicht aufrufen'; end if;
  if has_function_privilege('anon', 'public.refresh_veedel_aktive()', 'execute')
     or has_function_privilege('authenticated', 'public.refresh_veedel_aktive()', 'execute') then
    bad := bad || E'\n  6: refresh_veedel_aktive() über die API aufrufbar'; end if;
  if has_any_column_privilege('anon', 'public.veedel_aktive', 'select')
     or has_any_column_privilege('authenticated', 'public.veedel_aktive', 'select') then
    bad := bad || E'\n  6: veedel_aktive über die API lesbar'; end if;
  if has_any_column_privilege('anon', 'public.profiles', 'select') then bad := bad || E'\n  6: anon hat Leserecht auf profiles'; end if;
  if not exists (select 1 from cron.job where jobname = 'veedel-aktive') then bad := bad || E'\n  6: Zeitplan veedel-aktive fehlt'; end if;

  -- 7. Als anon aufrufbar (wie die Seite ohne Konto)
  set local role anon;
  perform * from veedel_ranking();
  reset role;

  if bad <> '' then
    raise exception 'rangliste test failed: %', bad;
  end if;
end;
$$;

select 'rangliste test ok' as ergebnis;
rollback;
