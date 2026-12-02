-- Clean Veedel – Tests für Reservierungen (Migration 20261202_9_reservierungen)
-- Ausführen nach den Migrationen _8 und _9 im SQL Editor (als postgres). Legt Testkonten und
-- Testmeldungen an und nimmt am Ende ALLES wieder zurück (rollback).
-- Ergebnis: Hinweis 'reservierung test ok' oder Abbruch mit 'reservierung test failed: …'.
begin;

do $$
declare
  u1 uuid := gen_random_uuid();
  u2 uuid := gen_random_uuid();
  u3 uuid := gen_random_uuid();
  a uuid; b uuid; c uuid; d uuid; e uuid; f uuid;
  many uuid[] := '{}';
  new_id uuid;
  n int;
  until timestamptz;
  bad text := '';
  lat0 double precision := 50.9420; lng0 double precision := 6.9150;
  i int;
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  values (u1, 'test-route1-' || u1 || '@example.invalid', '{"display_name":"Testroute Eins"}', 'authenticated', 'authenticated'),
         (u2, 'test-route2-' || u2 || '@example.invalid', '{"display_name":"Testroute Zwei"}', 'authenticated', 'authenticated'),
         (u3, 'test-route3-' || u3 || '@example.invalid', '{"display_name":"Testroute Drei"}', 'authenticated', 'authenticated');

  -- Meldungen ohne Konto (ohne Foto), je ca. 150 m auseinander
  insert into reports (lat, lng, category) values (lat0, lng0, 'kleinmuell') returning id into a;
  insert into reports (lat, lng, category) values (lat0 + 0.0015, lng0, 'kleinmuell') returning id into b;
  insert into reports (lat, lng, category) values (lat0 + 0.0030, lng0, 'kleinmuell') returning id into c;
  insert into reports (lat, lng, category) values (lat0 + 0.0045, lng0, 'kleinmuell') returning id into d;
  insert into reports (lat, lng, category) values (lat0 + 0.0060, lng0, 'kleinmuell') returning id into e;
  insert into reports (lat, lng, category) values (lat0 + 0.0075, lng0, 'kleinmuell') returning id into f;

  -- 1. u1 reserviert A und B
  perform set_config('request.jwt.claims', json_build_object('sub', u1, 'role', 'authenticated')::text, true);
  select count(*), max(until_at) into n, until from reserve_reports(array[a, b]);
  if n <> 2 then bad := bad || E'\n  1: u1 hat ' || n || ' statt 2 reserviert'; end if;
  if until > now() + interval '12 hours' then bad := bad || E'\n  1: länger als 12 Stunden'; end if;
  if until > (date_trunc('day', now() at time zone 'Europe/Berlin') + interval '1 day') at time zone 'Europe/Berlin' then
    bad := bad || E'\n  1: über das Tagesende hinaus'; end if;
  if until <> date_trunc('hour', until) then bad := bad || E'\n  1: Ablaufzeit nicht auf volle Stunde gerundet'; end if;

  -- 2. u2 will A und C: bekommt nur C
  perform set_config('request.jwt.claims', json_build_object('sub', u2, 'role', 'authenticated')::text, true);
  select count(*) into n from reserve_reports(array[a, c]) r where r.rid = a;
  if n <> 0 then bad := bad || E'\n  2: u2 konnte A übernehmen'; end if;
  if (select user_id from reservations where report_id = a) is distinct from u1 then bad := bad || E'\n  2: A gehört nicht mehr u1'; end if;
  if (select user_id from reservations where report_id = c) is distinct from u2 then bad := bad || E'\n  2: C nicht für u2 reserviert'; end if;

  -- 3. u2 darf A nicht abhaken
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (a, u2, 'ohne_foto', 'tuete');
    bad := bad || E'\n  3: fremd reservierte Stelle abgehakt';
  exception when others then
    if sqlerrm <> 'reserved' then bad := bad || E'\n  3: falscher Fehler ' || sqlerrm; end if;
  end;
  if (select status from reports where id = a) <> 'open' then bad := bad || E'\n  3: Status trotz Ablehnung geändert'; end if;

  -- 4. Ohne Konto markieren bleibt erlaubt
  if not mark_report(a) then bad := bad || E'\n  4: Markieren ohne Konto abgelehnt'; end if;

  -- 5. u1 hakt A ab: klappt, Reservierung ist weg
  insert into cleanups (report_id, user_id, kind, disposal) values (a, u1, 'ohne_foto', 'tuete');
  if exists (select 1 from reservations where report_id = a) then bad := bad || E'\n  5: Reservierung nach Abhaken noch da'; end if;

  -- 6. Eine Route pro Konto: u1 reserviert neu nur D, B wird frei
  perform set_config('request.jwt.claims', json_build_object('sub', u1, 'role', 'authenticated')::text, true);
  perform reserve_reports(array[d]);
  if exists (select 1 from reservations where report_id = b) then bad := bad || E'\n  6: alte Reservierung B nicht freigegeben'; end if;

  -- 7. Abgelaufene Reservierung zählt nicht: C läuft ab, u1 bekommt C
  update reservations set expires_at = now() - interval '1 minute' where report_id = c;
  select count(*) into n from reserve_reports(array[c, d]) r where r.rid = c;
  if n <> 1 then bad := bad || E'\n  7: abgelaufene Reservierung blockiert'; end if;

  -- 8. Mehr als 20 Stellen: abgelehnt
  for i in 1..21 loop many := many || gen_random_uuid(); end loop;
  begin
    perform reserve_reports(many);
    bad := bad || E'\n  8: 21 Stellen erlaubt';
  exception when others then
    if sqlerrm <> 'too_many' then bad := bad || E'\n  8: falscher Fehler ' || sqlerrm; end if;
  end;

  -- 9. Freigeben
  perform release_reservations();
  if exists (select 1 from reservations where user_id = u1) then bad := bad || E'\n  9: nicht freigegeben'; end if;

  -- 10. Ohne Anmeldung kein Reservieren
  perform set_config('request.jwt.claims', '', true);
  begin
    perform reserve_reports(array[b]);
    bad := bad || E'\n  10: Reservieren ohne Konto erlaubt';
  exception when others then
    if sqlerrm <> 'login' then bad := bad || E'\n  10: falscher Fehler ' || sqlerrm; end if;
  end;

  -- 11. Mit Rechten eines Besuchers ohne Konto: Konto der Reservierung nicht lesbar, Schreiben verboten
  perform set_config('request.jwt.claims', json_build_object('sub', u2, 'role', 'authenticated')::text, true);
  perform reserve_reports(array[b]);
  perform set_config('request.jwt.claims', '', true);
  set local role anon;
  begin
    perform user_id from reservations limit 1;
    bad := bad || E'\n  11: user_id ist öffentlich lesbar';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  11a: falscher Fehler ' || sqlerrm;
  end;
  select count(*) into n from reservations where report_id = b;
  if n <> 1 then bad := bad || E'\n  11: gültige Reservierung nicht lesbar'; end if;
  begin
    insert into reservations (report_id, user_id, expires_at) values (d, u2, now() + interval '1 hour');
    bad := bad || E'\n  11: direktes Eintragen erlaubt';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  11b: falscher Fehler ' || sqlerrm;
  end;
  begin
    perform reserve_reports(array[d]);
    bad := bad || E'\n  11: anon darf reserve_reports aufrufen';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  11c: falscher Fehler ' || sqlerrm;
  end;
  reset role;

  -- 12. NULL im Array hebelt "eine Route pro Konto" nicht aus
  perform set_config('request.jwt.claims', json_build_object('sub', u1, 'role', 'authenticated')::text, true);
  perform reserve_reports(array[e, null]);
  perform reserve_reports(array[f, null]);
  if exists (select 1 from reservations where report_id = e) then bad := bad || E'\n  12: NULL im Array: alte Reservierung bleibt'; end if;
  if not exists (select 1 from reservations where report_id = f and user_id = u1) then bad := bad || E'\n  12: F nicht reserviert'; end if;

  -- 13. Kein Verlängern: 12 Stunden nach der ersten Reservierung ist Schluss
  update reservation_log set first_at = now() - interval '13 hours' where user_id = u1 and report_id = f;
  update reservations set expires_at = now() - interval '1 hour' where report_id = f;   -- wie nach 12 Stunden
  select count(*) into n from reserve_reports(array[f]) r where r.rid = f;
  if n <> 0 then bad := bad || E'\n  13: Reservierung über 12 Stunden verlängert'; end if;

  -- 14. Mit Rechten eines angemeldeten Kontos: user_id nicht lesbar, kein direktes Schreiben,
  --     Freigeben betrifft nur eigene Reservierungen (B gehört u2)
  set local role authenticated;
  begin
    perform user_id from reservations limit 1;
    bad := bad || E'\n  14: user_id für Konten lesbar';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  14a: falscher Fehler ' || sqlerrm;
  end;
  begin
    insert into reservations (report_id, user_id, expires_at) values (e, u1, now() + interval '1 hour');
    bad := bad || E'\n  14: direktes Eintragen für Konten erlaubt';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  14b: falscher Fehler ' || sqlerrm;
  end;
  begin
    delete from reservations where report_id = b;
    if exists (select 1 from reservations where report_id = b) then null; else bad := bad || E'\n  14: fremde Reservierung direkt gelöscht'; end if;
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  14c: falscher Fehler ' || sqlerrm;
  end;
  perform release_reservations();
  reset role;
  if not exists (select 1 from reservations where report_id = b and user_id = u2) then
    bad := bad || E'\n  14: release_reservations hat fremde Reservierung freigegeben'; end if;

  -- 15. Höchstens 40 verschiedene Stellen in 24 Stunden
  perform set_config('request.jwt.claims', json_build_object('sub', u3, 'role', 'authenticated')::text, true);
  many := '{}';
  for i in 1..41 loop
    insert into reports (lat, lng, category) values (lat0 - 0.0002 * i, lng0 + 0.0005 * i, 'kleinmuell') returning id into new_id;
    many := many || new_id;
  end loop;
  perform reserve_reports(many[1:20]);
  perform reserve_reports(many[21:40]);
  begin
    perform reserve_reports(many[41:41]);
    bad := bad || E'\n  15: mehr als 40 Stellen am Tag erlaubt';
  exception when others then
    if sqlerrm <> 'too_many_day' then bad := bad || E'\n  15: falscher Fehler ' || sqlerrm; end if;
  end;

  if bad <> '' then
    raise exception 'reservierung test failed:%', bad;
  end if;
  raise notice 'reservierung test ok';
end;
$$;

rollback;

-- Nur sichtbar, wenn oben nichts fehlgeschlagen ist (Supabase zeigt "raise notice" nicht immer an)
select 'reservierung test ok' as ergebnis;
