-- Clean Veedel – Tests für Team-Routen (Migration 20261203_13_team_routen)
-- Ausführen nach der Migration _13 im SQL Editor (als postgres). Legt Testkonten, Testmeldungen,
-- Test-Fotoeinträge und Routen an und nimmt am Ende ALLES wieder zurück (rollback).
-- Ergebnis: Zeile 'team_routen test ok' oder Abbruch mit 'team_routen test failed: …'.
--
-- Fälle:
--   Route 1: Host H, B, C; 7 Stellen von 7 verschiedenen Meldenden → H 3, B 2, C 2 (Beispiel Simon)
--   Route 2: H, B, C; Stelle von B (B bekommt keinen Anteil), zwei fremde, eine doppelte Meldende
--            (Paar-Regel: niemand punktet) → H 2, B 0, C 1
--   Route 3: H, E; eine Stelle → H 1 (Rest), E 0; Meldung ohne Konto (jünger als 12 h) punktet nicht;
--            Route läuft ab und wird vom Zeitplan abgeschlossen; E zählt trotzdem als aktiv
--   8 auch: Host hakt nach Ablauf ab (zählt für die Route), Zeitplan erst nach 2 Stunden Nachfrist
--   11–14: Paar-Regel solo nach Team, ausgeblendete Stelle, Sperre je Stelle, volle Route, Freigeben
--            schließt ab, Löschen nach 31 Tagen (Summen bleiben), Host löscht Konto während laufender Route (Punkte der anderen bleiben),
--            15: Meldende löscht Konto (reporter_id in den Anteilen wird geleert)
begin;

do $$
declare
  h uuid := gen_random_uuid();   -- Host
  b uuid := gen_random_uuid();   -- Teilnehmerin
  c uuid := gen_random_uuid();   -- Teilnehmer
  e uuid := gen_random_uuid();   -- Teilnehmerin Route 3
  d uuid := gen_random_uuid();   -- nicht dabei
  rep uuid[] := '{}';            -- 10 meldende Konten
  kh text; kb text;
  spots1 uuid[] := '{}'; spots2 uuid[] := '{}'; spots3 uuid[] := '{}'; spots4 uuid[] := '{}';
  r json; info json; p json;
  tok1 text; tok2 text; tok3 text; tok4 text;
  rt1 uuid; rt2 uuid; rt3 uuid; rt4 uuid;
  tot_b int; tot_c int; pairs_c int;
  rid uuid; u uuid;
  i int; n int := 0; pts int;
  active0 int; active1 int; rank0 bigint; rank1 bigint;
  bad text := '';
  lat0 double precision := 50.9300; lng0 double precision := 6.9300;   -- Sülz/Lindenthal nach Norden, mitten in Köln
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select x, 'test-team-' || x || '@example.invalid', '{"display_name":"Testteam"}', 'authenticated', 'authenticated'
  from unnest(array[h, b, c, e, d]) x;
  for i in 1..10 loop
    u := gen_random_uuid();
    insert into auth.users (id, email, raw_user_meta_data, aud, role)
    values (u, 'test-team-rep-' || u || '@example.invalid', '{"display_name":"Testmelder"}', 'authenticated', 'authenticated');
    rep := rep || u;
  end loop;
  select photo_key::text into kh from profiles where id = h;

  active0 := (get_stats()->>'active')::int;
  select coalesce(sum(ecken), 0) into rank0 from veedel_ranking();

  -- ----- Meldungen anlegen (je ca. 130 m auseinander) -----
  for i in 1..7 loop
    n := n + 1;
    insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', rep[i]) returning id into rid;
    spots1 := spots1 || rid;
  end loop;
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', b)      returning id into rid; spots2 := spots2 || rid;
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', rep[8]) returning id into rid; spots2 := spots2 || rid;
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', rep[9]) returning id into rid; spots2 := spots2 || rid;
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', rep[8]) returning id into rid; spots2 := spots2 || rid;
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', rep[10]) returning id into rid; spots3 := spots3 || rid;
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', null)   returning id into rid; spots3 := spots3 || rid;

  -- Fotos des Hosts „hochladen“ (nur Einträge)
  for i in 1..13 loop
    insert into storage.objects (bucket_id, name, owner_id) values
      ('photos', kh || '/team_vorher_' || i || '.jpg', h::text),
      ('photos', kh || '/team_nachher_' || i || '.jpg', h::text);
  end loop;

  -- ===== 1. Route anlegen: nur mit Konto, Token 64 Zeichen, nur Hash gespeichert =====
  perform set_config('request.jwt.claims', '', true);
  begin
    perform create_team_route(spots1);
    bad := bad || E'\n  1: Route ohne Konto angelegt';
  exception when others then
    if sqlerrm <> 'login' then bad := bad || E'\n  1: falscher Fehler ohne Konto: ' || sqlerrm; end if;
  end;

  perform set_config('request.jwt.claims', json_build_object('sub', h, 'role', 'authenticated')::text, true);
  r := create_team_route(spots1);
  tok1 := r->>'token'; rt1 := (r->>'route_id')::uuid;
  if tok1 is null or length(tok1) <> 64 or tok1 !~ '^[0-9a-f]{64}$' then bad := bad || E'\n  1: Token hat nicht 64 Hex-Zeichen'; end if;
  if json_array_length(r->'ids') <> 7 then bad := bad || E'\n  1: nicht alle 7 Stellen reserviert'; end if;
  if (select token_hash from team_routes where id = rt1) is distinct from sha256(convert_to(tok1, 'UTF8')) then
    bad := bad || E'\n  1: gespeichert ist nicht sha256(Token)';
  end if;
  if exists (select 1 from team_routes t where t.id = rt1 and position(tok1 in t::text) > 0) then
    bad := bad || E'\n  1: Token steht im Klartext in team_routes';
  end if;
  if (select count(*) from team_route_members where route_id = rt1) <> 1 then bad := bad || E'\n  1: Host ist nicht Mitglied'; end if;

  -- ===== 2. Ansehen ohne Konto: Route sichtbar, nichts gespeichert, keine Konten verraten =====
  perform set_config('request.jwt.claims', '', true);
  info := team_route_info(tok1);
  if json_array_length(info->'spots') <> 7 then bad := bad || E'\n  2: ohne Konto nicht alle Stellen sichtbar'; end if;
  if (info->>'is_member')::boolean or (info->>'is_host')::boolean then bad := bad || E'\n  2: ohne Konto als Mitglied/Host erkannt'; end if;
  if position(h::text in info::text) > 0 then bad := bad || E'\n  2: Host-Konto in der Antwort'; end if;
  if (select count(*) from team_route_members where route_id = rt1) <> 1 then bad := bad || E'\n  2: Ansehen ohne Konto hat etwas gespeichert'; end if;
  begin
    perform join_team_route(tok1);
    bad := bad || E'\n  2: Beitritt ohne Konto gespeichert';
  exception when others then
    if sqlerrm <> 'login' then bad := bad || E'\n  2: falscher Fehler beim Beitritt ohne Konto: ' || sqlerrm; end if;
  end;

  -- ===== 3. Ungültige Tokens: sauber abgelehnt =====
  foreach tok2 in array array['', 'abc', repeat('0', 64), upper(tok1), tok1 || '0'] loop
    begin
      perform team_route_info(tok2);
      bad := bad || E'\n  3: ungültiger Token angenommen: ' || left(tok2, 8);
    exception when others then
      if sqlerrm <> 'token' then bad := bad || E'\n  3: falscher Fehler: ' || sqlerrm; end if;
    end;
  end loop;
  begin
    perform team_route_info(null);
    bad := bad || E'\n  3: Token null angenommen';
  exception when others then
    if sqlerrm <> 'token' then bad := bad || E'\n  3: falscher Fehler bei null: ' || sqlerrm; end if;
  end;
  tok2 := null;

  -- ===== 4. Beitreten mit Konto =====
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  info := join_team_route(tok1);
  if not (info->>'is_member')::boolean or (info->>'is_host')::boolean then bad := bad || E'\n  4: B nicht als Mitglied erkannt'; end if;
  perform join_team_route(tok1);   -- doppelt: kein Fehler, kein zweiter Eintrag
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  info := join_team_route(tok1);
  if (info->>'members')::int <> 3 then bad := bad || E'\n  4: Mitglieder = ' || (info->>'members') || ' statt 3'; end if;

  -- ===== 5. Nur der Host darf abhaken (auch bei direktem Eintrag) =====
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (spots1[1], b, 'ohne_foto', 'tuete');
    bad := bad || E'\n  5: Teilnehmerin konnte abhaken';
  exception when others then
    if sqlerrm not in ('reserved', 'route') then bad := bad || E'\n  5: falscher Fehler: ' || sqlerrm; end if;
  end;
  -- auch ohne Reservierung (z. B. abgelaufen und gelöscht) hält die Team-Route stand
  delete from reservations where report_id = spots1[1];
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (spots1[1], b, 'ohne_foto', 'tuete');
    bad := bad || E'\n  5: Teilnehmerin konnte ohne Reservierung abhaken';
  exception when others then
    if sqlerrm <> 'route' then bad := bad || E'\n  5: falscher Fehler ohne Reservierung: ' || sqlerrm; end if;
  end;
  if (select status from reports where id = spots1[1]) <> 'open' then bad := bad || E'\n  5: Stelle trotz Ablehnung verändert'; end if;

  -- Host hakt alle 7 ab
  for i in 1..7 loop
    insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
    values (spots1[i], h, 'fotos', 'muellsack', kh || '/team_vorher_' || i || '.jpg', kh || '/team_nachher_' || i || '.jpg');
  end loop;
  if (select count(*) from cleanups where team_route_id = rt1 and not counts) <> 7 then
    bad := bad || E'\n  5: Beseitigungen nicht der Route zugeordnet oder zählen direkt';
  end if;

  -- ===== 6. Abschließen: nur Host; 7 Punkte, 3 Personen → H 3, B 2, C 2 =====
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  begin
    perform finish_team_route(rt1);
    bad := bad || E'\n  6: Teilnehmerin konnte abschließen';
  exception when others then
    if sqlerrm <> 'not_host' then bad := bad || E'\n  6: falscher Fehler: ' || sqlerrm; end if;
  end;
  perform set_config('request.jwt.claims', json_build_object('sub', h, 'role', 'authenticated')::text, true);
  pts := finish_team_route(rt1);
  if pts <> 3 then bad := bad || E'\n  6: Host bekommt ' || pts || ' statt 3'; end if;
  if (select punkte from team_route_points where route_id = rt1 and user_id = b) is distinct from 2
     or (select punkte from team_route_points where route_id = rt1 and user_id = c) is distinct from 2 then
    bad := bad || E'\n  6: B/C nicht je 2 Punkte';
  end if;
  if (select sum(punkte) from team_route_points where route_id = rt1) <> 7 then bad := bad || E'\n  6: Summe nicht 7'; end if;
  if (select token_hash from team_routes where id = rt1) is not null then bad := bad || E'\n  6: Token-Hash nach Abschluss nicht gelöscht'; end if;
  if exists (select 1 from team_route_reports where route_id = rt1) then bad := bad || E'\n  6: Stellen der Route nach Abschluss nicht gelöscht'; end if;
  if (select finish_team_route(rt1)) <> 3 or (select sum(punkte) from team_route_points where route_id = rt1) <> 7 then
    bad := bad || E'\n  6: zweiter Abschluss verändert Punkte';
  end if;
  begin
    perform team_route_info(tok1);
    bad := bad || E'\n  6: Token nach Abschluss noch gültig';
  exception when others then
    if sqlerrm <> 'token' then bad := bad || E'\n  6: falscher Fehler nach Abschluss: ' || sqlerrm; end if;
  end;

  -- ===== 7. Route 2: eigene Meldung gibt keinen Anteil, Paar-Regel =====
  r := create_team_route(spots2);
  tok2 := r->>'token'; rt2 := (r->>'route_id')::uuid;
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  perform join_team_route(tok2);
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  perform join_team_route(tok2);
  for i in 1..4 loop
    insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
    values (spots2[i], h, 'fotos', 'muellsack', kh || '/team_vorher_' || (7 + i) || '.jpg', kh || '/team_nachher_' || (7 + i) || '.jpg');
  end loop;
  perform set_config('request.jwt.claims', json_build_object('sub', h, 'role', 'authenticated')::text, true);
  pts := finish_team_route(rt2);
  -- Stelle 1 (von B): H ½, C ½ · Stelle 2: je ⅓ · Stelle 3: je ⅓ · Stelle 4 (wieder rep[8]): niemand
  -- H 1,17 → 1, B 0,67 → 0, C 1,17 → 1, Topf 3 → Rest 1 an H → H 2, B 0, C 1
  if pts <> 2 then bad := bad || E'\n  7: Host bekommt ' || pts || ' statt 2'; end if;
  if (select punkte from team_route_points where route_id = rt2 and user_id = b) is distinct from 0 then bad := bad || E'\n  7: B nicht 0'; end if;
  if (select punkte from team_route_points where route_id = rt2 and user_id = c) is distinct from 1 then bad := bad || E'\n  7: C nicht 1'; end if;
  if exists (select 1 from team_route_shares where route_id = rt2 and report_id = spots2[1] and user_id = b) then
    bad := bad || E'\n  7: B hat Anteil an eigener Meldung';
  end if;
  -- Im Test haben alle Beseitigungen dieselbe Zeit (eine Transaktion): welche der beiden Stellen von
  -- rep[8] zuerst zählt, ist offen. Genau eine darf punkten.
  if (select count(distinct report_id) from team_route_shares
      where route_id = rt2 and report_id in (spots2[2], spots2[4])) <> 1 then
    bad := bad || E'\n  7: Paar-Regel: beide Stellen derselben Meldenden haben gepunktet';
  end if;

  -- ===== 8. Route 3: Rest an Host, Meldung ohne Konto < 12 h, Ablauf, Zeitplan, aktiv mit 0 Punkten =====
  r := create_team_route(spots3);
  tok3 := r->>'token'; rt3 := (r->>'route_id')::uuid;
  perform set_config('request.jwt.claims', json_build_object('sub', e, 'role', 'authenticated')::text, true);
  perform join_team_route(tok3);
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (spots3[1], h, 'fotos', 'muellsack', kh || '/team_vorher_12.jpg', kh || '/team_nachher_12.jpg');
  -- Route läuft ab
  update team_routes set expires_at = now() - interval '1 second' where id = rt3;
  update team_route_reports set until_at = now() - interval '1 second' where route_id = rt3;
  -- Host hakt kurz nach Ablauf ab (abgehakt wird am Ende): gehört weiter zur Route, kein Punkt allein
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (spots3[2], h, 'fotos', 'muellsack', kh || '/team_vorher_13.jpg', kh || '/team_nachher_13.jpg');
  if (select team_route_id from cleanups where report_id = spots3[2]) is distinct from rt3
     or (select counts from cleanups where report_id = spots3[2]) then
    bad := bad || E'\n  8: Abhaken nach Ablauf nicht der Route zugeordnet';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', d, 'role', 'authenticated')::text, true);
  begin
    perform join_team_route(tok3);
    bad := bad || E'\n  8: abgelaufener Token angenommen';
  exception when others then
    if sqlerrm <> 'token' then bad := bad || E'\n  8: falscher Fehler bei Ablauf: ' || sqlerrm; end if;
  end;
  -- wie der Zeitplan
  perform set_config('request.jwt.claims', '', true);
  perform team_routes_maintain();
  if (select finished_at from team_routes where id = rt3) is not null then bad := bad || E'\n  8: Zeitplan schließt vor Ende der Nachfrist ab'; end if;
  update team_routes set expires_at = now() - interval '2 hours 1 second' where id = rt3;
  perform team_routes_maintain();
  if (select finished_at from team_routes where id = rt3) is null then bad := bad || E'\n  8: Zeitplan hat Route nicht abgeschlossen'; end if;
  if (select punkte from team_route_points where route_id = rt3 and user_id = h) is distinct from 1
     or (select punkte from team_route_points where route_id = rt3 and user_id = e) is distinct from 0 then
    bad := bad || E'\n  8: nicht H 1 / E 0';
  end if;
  if exists (select 1 from team_route_shares where route_id = rt3 and report_id = spots3[2]) then
    bad := bad || E'\n  8: Meldung ohne Konto jünger als 12 h hat gepunktet';
  end if;

  -- ===== 9. aktiv, Rangliste, Profil =====
  active1 := (get_stats()->>'active')::int;
  -- neu aktiv: H (eigene Beseitigungen), B, C, E (Teilnehmende). D nicht.
  if active1 - active0 <> 4 then bad := bad || E'\n  9: aktiv +' || (active1 - active0) || ' statt +4'; end if;
  select coalesce(sum(ecken), 0) into rank1 from veedel_ranking();
  if rank1 - rank0 <> 13 then bad := bad || E'\n  9: Rangliste +' || (rank1 - rank0) || ' statt +13 (jede Stelle einmal)'; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', h, 'role', 'authenticated')::text, true);
  p := my_profile();
  if (p->>'punkte')::int <> 6 then bad := bad || E'\n  9: Host-Punkte ' || (p->>'punkte') || ' statt 6'; end if;
  if (p->>'team_routen')::int <> 3 then bad := bad || E'\n  9: Host team_routen ' || (p->>'team_routen') || ' statt 3'; end if;
  if (p->>'ecken')::int <> 13 then bad := bad || E'\n  9: Host-Ecken ' || (p->>'ecken') || ' statt 13'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  p := my_profile();
  if (p->>'punkte')::int <> 2 or (p->>'team_routen')::int <> 2 then bad := bad || E'\n  9: B Punkte/Routen ' || (p->>'punkte') || '/' || (p->>'team_routen'); end if;
  perform set_config('request.jwt.claims', json_build_object('sub', e, 'role', 'authenticated')::text, true);
  p := my_profile();
  if (p->>'punkte')::int <> 0 or (p->>'team_routen')::int <> 1 then bad := bad || E'\n  9: E Punkte/Routen ' || (p->>'punkte') || '/' || (p->>'team_routen'); end if;

  -- ===== 10. Rechte: Tabellen nicht lesbar, interne Funktionen nicht aufrufbar =====
  if has_table_privilege('anon', 'public.team_routes', 'select') or has_table_privilege('authenticated', 'public.team_routes', 'select')
     or has_table_privilege('authenticated', 'public.team_route_members', 'select')
     or has_table_privilege('authenticated', 'public.team_route_points', 'insert')
     or has_table_privilege('authenticated', 'public.team_route_shares', 'select') then
    bad := bad || E'\n  10: Team-Tabellen für Browser zugänglich';
  end if;
  if has_column_privilege('authenticated', 'public.cleanups', 'team_route_id', 'insert') then
    bad := bad || E'\n  10: team_route_id vom Browser setzbar';
  end if;
  if has_function_privilege('authenticated', 'public.team_route_settle(uuid)', 'execute')
     or has_function_privilege('anon', 'public.team_route_by_token(text)', 'execute')
     or has_function_privilege('anon', 'public.create_team_route(uuid[])', 'execute')
     or has_function_privilege('anon', 'public.join_team_route(text)', 'execute') then
    bad := bad || E'\n  10: interne Funktion aufrufbar';
  end if;

  if has_table_privilege('authenticated', 'public.team_totals', 'select') or has_table_privilege('authenticated', 'public.team_pairs', 'select') then
    bad := bad || E'\n  10: Summen/Paare für Browser lesbar';
  end if;
  if has_function_privilege('authenticated', 'public.reserve_reports(uuid[])', 'execute')
     or has_function_privilege('authenticated', 'public.team_routes_maintain()', 'execute') then
    bad := bad || E'\n  10: reserve_reports/team_routes_maintain direkt aufrufbar';
  end if;

  -- ===== 11. Paar-Regel auch solo nach Team: B hat im Team mit rep[1] gepunktet → allein kein Punkt mehr =====
  select photo_key::text into kb from profiles where id = b;
  insert into storage.objects (bucket_id, name, owner_id) values
    ('photos', kb || '/solo_vorher.jpg', b::text), ('photos', kb || '/solo_nachher.jpg', b::text);
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', rep[1]) returning id into rid;
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (rid, b, 'fotos', 'muellsack', kb || '/solo_vorher.jpg', kb || '/solo_nachher.jpg');
  if (select counts from cleanups where report_id = rid) then bad := bad || E'\n  11: Paar-Regel solo nach Team greift nicht'; end if;

  -- ===== 12. Route 4: ausgeblendete Stelle, Sperre je Stelle, höchstens 20 Personen, Freigeben schließt ab =====
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', rep[2]) returning id into rid; spots4 := spots4 || rid;
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', rep[3]) returning id into rid; spots4 := spots4 || rid;
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', rep[4]) returning id into rid; spots4 := spots4 || rid;
  perform set_config('request.jwt.claims', json_build_object('sub', h, 'role', 'authenticated')::text, true);
  r := create_team_route(spots4);
  tok4 := r->>'token'; rt4 := (r->>'route_id')::uuid;
  update reports set status = 'hidden' where id = spots4[3];
  if json_array_length(team_route_info(tok4)->'spots') <> 2 then bad := bad || E'\n  12: ausgeblendete Stelle über den Link sichtbar'; end if;
  -- Reservierung von Stelle 2 ist abgelaufen: andere dürfen sie wieder abhaken
  update team_route_reports set until_at = now() - interval '1 second' where route_id = rt4 and report_id = spots4[2];
  delete from reservations where report_id = spots4[2];
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (spots4[2], b, 'ohne_foto', 'tuete');
    if (select team_route_id from cleanups where report_id = spots4[2]) is not null then bad := bad || E'\n  12: fremde Beseitigung der Route zugeordnet'; end if;
  exception when others then
    bad := bad || E'\n  12: Stelle nach Ende ihrer Reservierung weiter gesperrt (' || sqlerrm || ')';
  end;
  -- 19 weitere Personen: dann ist die Route voll (Host + 19 = 20)
  for i in 1..19 loop
    u := gen_random_uuid();
    insert into auth.users (id, email, raw_user_meta_data, aud, role)
    values (u, 'test-team-voll-' || u || '@example.invalid', '{"display_name":"Testvoll"}', 'authenticated', 'authenticated');
    perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
    perform join_team_route(tok4);
  end loop;
  perform set_config('request.jwt.claims', json_build_object('sub', d, 'role', 'authenticated')::text, true);
  begin
    perform join_team_route(tok4);
    bad := bad || E'\n  12: 21. Person aufgenommen';
  exception when others then
    if sqlerrm <> 'full' then bad := bad || E'\n  12: falscher Fehler bei voller Route: ' || sqlerrm; end if;
  end;
  -- Host gibt Reservierungen frei: Route wird abgeschlossen (sperrt danach nichts mehr)
  perform set_config('request.jwt.claims', json_build_object('sub', h, 'role', 'authenticated')::text, true);
  perform release_reservations();
  if (select finished_at from team_routes where id = rt4) is null then bad := bad || E'\n  12: release_reservations schließt Route nicht ab'; end if;
  if (my_profile()->>'team_routen')::int <> 3 then
    bad := bad || E'\n  12: Route ohne Beseitigung zählt als Team-Route';
  end if;

  -- ===== 13. Nach 31 Tagen: Route, Teilnahme und Anteile gelöscht, Summen und Paare bleiben =====
  perform set_config('request.jwt.claims', '', true);
  select punkte into tot_c from team_totals where user_id = c;
  select count(*) into pairs_c from team_pairs where user_id = c;
  update team_routes set finished_at = now() - interval '32 days' where id = rt1;
  perform team_routes_maintain();
  if exists (select 1 from team_routes where id = rt1) or exists (select 1 from team_route_members where route_id = rt1) then
    bad := bad || E'\n  13: alte Route nicht gelöscht';
  end if;
  if (select punkte from team_totals where user_id = c) is distinct from tot_c
     or (select count(*) from team_pairs where user_id = c) <> pairs_c then
    bad := bad || E'\n  13: Summen oder Paare beim Löschen verloren';
  end if;
  if tot_c is distinct from 3 then bad := bad || E'\n  13: Summe C ' || coalesce(tot_c::text, 'null') || ' statt 3'; end if;

  -- ===== 14. Host löscht sein Konto während einer laufenden Route: Route wird abgeschlossen, Punkte bleiben =====
  -- Route 5: zwei neue Meldende (D, E), H und B je ½ pro Stelle → H 1, B 1
  select punkte into tot_b from team_totals where user_id = b;
  insert into storage.objects (bucket_id, name, owner_id) values
    ('photos', kh || '/team_vorher_20.jpg', h::text), ('photos', kh || '/team_nachher_20.jpg', h::text),
    ('photos', kh || '/team_vorher_21.jpg', h::text), ('photos', kh || '/team_nachher_21.jpg', h::text);
  spots4 := '{}';
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', d) returning id into rid; spots4 := spots4 || rid;
  n := n + 1; insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0012 * n, lng0, 'kleinmuell', e) returning id into rid; spots4 := spots4 || rid;
  perform set_config('request.jwt.claims', json_build_object('sub', h, 'role', 'authenticated')::text, true);
  r := create_team_route(spots4);
  tok4 := r->>'token';
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  perform join_team_route(tok4);
  for i in 1..2 loop
    insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
    values (spots4[i], h, 'fotos', 'muellsack', kh || '/team_vorher_' || (19 + i) || '.jpg', kh || '/team_nachher_' || (19 + i) || '.jpg');
  end loop;
  perform set_config('request.jwt.claims', '', true);
  delete from auth.users where id = h;
  if (select punkte from team_totals where user_id = b) is distinct from tot_b + 1 or tot_b is distinct from 2 then
    bad := bad || E'\n  14: Punkte von B nach Löschen des Hosts ' || coalesce((select punkte from team_totals where user_id = b)::text, 'weg');
  end if;
  if (select host_id from team_routes where id = rt2) is not null then bad := bad || E'\n  14: host_id nicht geleert'; end if;

  -- ===== 15. Meldende Person löscht ihr Konto: ihre ID verschwindet aus den Anteilen =====
  if not exists (select 1 from team_route_shares where reporter_id = d) then bad := bad || E'\n  15: keine Anteile mit Meldender D (Testaufbau)'; end if;
  delete from auth.users where id = d;
  if exists (select 1 from team_route_shares where reporter_id = d) then bad := bad || E'\n  15: reporter_id nach Kontolöschung noch gespeichert'; end if;

  perform set_config('request.jwt.claims', '', true);
  if bad <> '' then
    raise exception 'team_routen test failed:%', bad;
  end if;
end;
$$;

select 'team_routen test ok' as ergebnis;

rollback;
