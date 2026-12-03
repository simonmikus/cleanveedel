-- Clean Veedel – Test für die Tagesgrenze „Abgeholt“ (Migration 20261203_12_abholen_limit)
-- Ausführen nach der Migration _12 im SQL Editor (als postgres). Legt Testkonten und 13 Depots an
-- und nimmt am Ende ALLES wieder zurück (rollback).
-- Ergebnis: Zeile 'abholen test ok' oder Abbruch mit 'abholen test failed: …'.
begin;

do $$
declare
  u_dep1 uuid := gen_random_uuid();   -- legt Depots an
  u_dep2 uuid := gen_random_uuid();   -- legt Depots an (ohne Foto max. 10 pro Tag und Konto)
  u_a    uuid := gen_random_uuid();   -- holt ab, stößt an die Grenze
  u_b    uuid := gen_random_uuid();   -- anderes Konto, darf weiter abholen
  deps uuid[] := '{}';
  rid uuid;
  i int;
  bad text := '';
  lat0 double precision := 50.9300; lng0 double precision := 6.9300;   -- Sülz/Lindenthal nach Norden bis Ehrenfeld, mitten in Köln
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select id, 'test-abhol-' || id || '@example.invalid', '{"display_name":"Testabhol"}', 'authenticated', 'authenticated'
  from unnest(array[u_dep1, u_dep2, u_a, u_b]) as id;

  -- 13 Depots (7 von u_dep1, 6 von u_dep2), je 150 m auseinander
  for i in 1..13 loop
    insert into reports (lat, lng, category, description) values (lat0 + 0.0015 * i, lng0, 'kleinmuell', 'Testdepot ' || i)
    returning id into rid;
    insert into cleanups (report_id, user_id, kind, disposal)
    values (rid, case when i <= 7 then u_dep1 else u_dep2 end, 'ohne_foto', 'depot');
    deps := deps || rid;
  end loop;
  if (select count(*) from reports where id = any(deps) and status = 'depot') <> 13 then
    raise exception 'abholen test failed: Vorbereitung, nicht alle 13 sind Depots';
  end if;

  -- 1: ohne Anmeldung geht es nicht
  perform set_config('request.jwt.claims', '', true);
  begin
    perform mark_picked_up(deps[1]);
    bad := bad || E'\n  1: ohne Konto abgeholt';
  exception when others then
    if sqlerrm <> 'login' then bad := bad || E'\n  1: falscher Fehler ' || sqlerrm; end if;
  end;

  -- 2: Konto A holt 9 Depots ab; ein schon abgeholtes nochmal → 'not_depot' und zählt nicht;
  --    danach geht das 10., das 11. scheitert mit 'limit'
  perform set_config('request.jwt.claims', json_build_object('sub', u_a, 'role', 'authenticated')::text, true);
  for i in 1..9 loop
    perform mark_picked_up(deps[i]);
  end loop;
  begin
    perform mark_picked_up(deps[1]);
    bad := bad || E'\n  2: abgeholtes Depot nochmal abgeholt';
  exception when others then
    if sqlerrm <> 'not_depot' then bad := bad || E'\n  2: falscher Fehler bei Wiederholung ' || sqlerrm; end if;
  end;
  begin
    perform mark_picked_up(deps[10]);
  exception when others then
    bad := bad || E'\n  2: 10. Abholung scheitert (' || sqlerrm || '), Wiederholung hat mitgezählt';
  end;
  if (select count(*) from reports where id = any(deps[1:10]) and status = 'cleaned') <> 10 then
    bad := bad || E'\n  2: nicht alle 10 abgeholt';
  end if;
  if (select count(*) from cleanups where report_id = any(deps[1:10]) and picked_up_by = u_a and picked_up_at is not null) <> 10 then
    bad := bad || E'\n  2: picked_up_by nicht gesetzt';
  end if;
  begin
    perform mark_picked_up(deps[11]);
    bad := bad || E'\n  2: 11. Abholung ging durch';
  exception when others then
    if sqlerrm <> 'limit' then bad := bad || E'\n  2: falscher Fehler ' || sqlerrm; end if;
  end;
  if (select status from reports where id = deps[11]) <> 'depot' then
    bad := bad || E'\n  2: Depot 11 trotz Grenze geändert';
  end if;

  -- 3: ein schon abgeholtes Depot auch für ein anderes Konto: 'not_depot'
  -- 4: Konto B darf weiter abholen
  perform set_config('request.jwt.claims', json_build_object('sub', u_b, 'role', 'authenticated')::text, true);
  begin
    perform mark_picked_up(deps[1]);
    bad := bad || E'\n  3: abgeholtes Depot nochmal abgeholt';
  exception when others then
    if sqlerrm <> 'not_depot' then bad := bad || E'\n  3: falscher Fehler ' || sqlerrm; end if;
  end;
  perform mark_picked_up(deps[11]);
  if (select status from reports where id = deps[11]) <> 'cleaned' then
    bad := bad || E'\n  4: Konto B konnte nicht abholen';
  end if;

  -- 5: Abholungen von gestern (Berliner Zeit) zählen nicht mit
  perform set_config('request.jwt.claims', '', true);
  update cleanups set picked_up_at = (date_trunc('day', now() at time zone 'Europe/Berlin') at time zone 'Europe/Berlin') - interval '1 minute'
  where picked_up_by = u_a;
  perform set_config('request.jwt.claims', json_build_object('sub', u_a, 'role', 'authenticated')::text, true);
  begin
    perform mark_picked_up(deps[12]);
  exception when others then
    bad := bad || E'\n  5: Abholungen von gestern zählen mit (' || sqlerrm || ')';
  end;

  -- 8: purge_old_data löscht die Konto-Zuordnung von gestern (u_a), die von heute (u_a Depot 12, u_b Depot 11) bleibt
  perform set_config('request.jwt.claims', '', true);
  perform purge_old_data();
  if exists (select 1 from cleanups where report_id = any(deps[1:10]) and picked_up_by is not null) then
    bad := bad || E'\n  8: Zuordnung von gestern nicht gelöscht';
  end if;
  if (select count(*) from cleanups where report_id = any(array[deps[11], deps[12]]) and picked_up_by is not null) <> 2 then
    bad := bad || E'\n  8: Zuordnung von heute gelöscht';
  end if;
  if (select count(*) from cleanups where report_id = any(deps[1:10]) and picked_up_at is not null) <> 10 then
    bad := bad || E'\n  8: Abholzeitpunkt mitgelöscht';
  end if;

  -- 6: picked_up_by ist für den Browser weder lesbar noch schreibbar
  if has_column_privilege('anon', 'public.cleanups', 'picked_up_by', 'select')
     or has_column_privilege('authenticated', 'public.cleanups', 'picked_up_by', 'select')
     or has_column_privilege('authenticated', 'public.cleanups', 'picked_up_by', 'insert')
     or has_column_privilege('authenticated', 'public.cleanups', 'picked_up_by', 'update') then
    bad := bad || E'\n  6: picked_up_by vom Browser lesbar oder schreibbar';
  end if;
  -- 7: anon darf die Funktion nicht aufrufen
  if has_function_privilege('anon', 'public.mark_picked_up(uuid)', 'execute') then
    bad := bad || E'\n  7: anon darf mark_picked_up aufrufen';
  end if;

  perform set_config('request.jwt.claims', '', true);
  if bad <> '' then
    raise exception 'abholen test failed: %', bad;
  end if;
end;
$$;

select 'abholen test ok' as ergebnis;

rollback;
