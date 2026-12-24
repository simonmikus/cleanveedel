-- Clean Veedel – Test für „Deine Meldungen“ und „Meine Orte“ (Migration 20261224_28)
-- Im SQL Editor als postgres ausführen. Nimmt am Ende ALLES zurück (rollback).
-- Ergebnis: Zeile 'meine_meldungen test ok' oder Abbruch mit 'meine_meldungen test failed: …'.
begin;

do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); bad text := ''; s json; p json; r uuid; i int;
  -- Von a gemeldet: 1 offen Müll mit Foto | 2 offen Gefahr | 3 offen Lebensgefahr | 4 sauber (b hat abgehakt)
  --   5 Depot (b) | 6 ausgeblendet | 7 archiviert, sauber (b) | 8 archiviert ohne Abhakung | 9 offen mit Fake-Hinweis
  --   10 archiviert nach Moderation „hide“ | 11 sauber, a selbst abgehakt
  -- Von b gemeldet: 12 sauber, a hat abgehakt | 13 sauber, a hat abgehakt, zurückgestuft | 14 a hat „Fake“ abgehakt
  -- Von a gemeldet: 15 offen, Foto stammt von b (Ergänzung) | 16 archiviert, sauber (b), Moderation hide und dann unhide
  -- Zusätzlich: Meldung 2 hat einen alten Hinweis „doppelt“ (zählt nicht als angezweifelt)
  st text[] := array['open','open','open','cleaned','depot','hidden','archived','archived','open','archived','cleaned','cleaned','cleaned','hidden','open','archived'];
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select x, 'test-mm-' || x || '@example.invalid', '{"display_name":"Testmm"}', 'authenticated', 'authenticated' from unnest(array[a, b]) x;
  set local session_replication_role = replica;
  for i in 1 .. 16 loop
    insert into reports (lat, lng, category, categories, stadtteil, status, reporter_id, danger, deadly, photo_path)
    values (50.95, 6.90 + i * 0.001, 'sonstiges', '{sonstiges}', 'Teststadt' || i, st[i]::report_status,
            case when i between 12 and 14 then b else a end, i in (2, 3), i = 3,
            case when i in (1, 15) then 'test-mm/' || a || '/' || i || '.jpg' end)
    returning id into r;
    if i in (1, 15) then
      insert into storage.objects (bucket_id, name, owner_id) values ('photos', 'test-mm/' || a || '/' || i || '.jpg', (case i when 1 then a else b end)::text);
    end if;
    if i in (4, 5, 7, 10, 16) then
      insert into cleanups (report_id, user_id, kind, disposal) values (r, b, 'ohne_foto', case i when 5 then 'depot' else 'tuete' end);
    elsif i in (11, 12, 13) then
      insert into cleanups (report_id, user_id, kind, disposal, demoted_at) values (r, a, 'ohne_foto', 'tuete', case i when 13 then now() end);
    elsif i = 14 then
      insert into cleanups (report_id, user_id, kind) values (r, a, 'fake');
    elsif i = 9 then
      insert into flags (report_id, user_id, reason) values (r, b, 'fake');
    elsif i = 2 then
      insert into flags (report_id, user_id, reason) values (r, b, 'doppelt');
    end if;
    if i in (10, 16) then
      insert into moderation_log (actor_id, actor_role, action, report_id, reason) values (b, 'admin', 'hide', r, 'test');
    end if;
    if i = 16 then
      insert into moderation_log (actor_id, actor_role, action, report_id, reason) values (b, 'admin', 'unhide', r, 'test');
    end if;
  end loop;
  set local session_replication_role = origin;

  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  set local role authenticated;
  s := my_report_stats(); p := my_places();
  reset role;

  -- 1. Zahlen: 13 eigene Meldungen, je genau einmal; nur das eigene Foto zählt
  if (s->'zeilen'->'muell'->>'foto')::int <> 1 or (s->'zeilen'->'muell'->>'ohne')::int <> 10
     or (s->'zeilen'->'gefahr'->>'ohne')::int <> 1 or (s->'zeilen'->'leben'->>'ohne')::int <> 1 then
    bad := bad || E'\n  1: Tabelle falsch: ' || s; end if;
  if (s->>'weggeraeumt')::int <> 3 then bad := bad || E'\n  1: von anderen weggeräumt ' || (s->>'weggeraeumt') || ' statt 3'; end if;
  if (s->>'depot')::int <> 1 then bad := bad || E'\n  1: Depot ' || (s->>'depot'); end if;
  if (s->>'angezweifelt')::int <> 1 then bad := bad || E'\n  1: angezweifelt ' || (s->>'angezweifelt'); end if;
  if (s->>'ausgeblendet')::int <> 2 then bad := bad || E'\n  1: ausgeblendet ' || (s->>'ausgeblendet'); end if;
  if s::text like '%' || b || '%' then bad := bad || E'\n  1: verrät das Konto'; end if;

  -- 2. Orte: 1,2,3,4,5,7,9,11,15,16 (gemeldet) und 12 (weggeräumt); nicht 6, 8, 10, 13, 14
  if (select string_agg(x->>'stadtteil', ',' order by (substr(x->>'stadtteil', 10))::int) from json_array_elements(p) x)
     is distinct from 'Teststadt1,Teststadt2,Teststadt3,Teststadt4,Teststadt5,Teststadt7,Teststadt9,Teststadt11,Teststadt12,Teststadt15,Teststadt16' then
    bad := bad || E'\n  2: Orte falsch: ' || (select string_agg(x->>'stadtteil', ',') from json_array_elements(p) x); end if;
  if (select count(*) from json_array_elements(p) x where (x->>'gemeldet')::boolean and (x->>'weggeraeumt')::boolean) <> 1 then
    bad := bad || E'\n  2: gemeldet und weggeräumt nicht einmal'; end if;
  if (select x->>'status' from json_array_elements(p) x where x->>'stadtteil' = 'Teststadt7') <> 'cleaned' then
    bad := bad || E'\n  2: archiviert nicht als sauber'; end if;
  if (select string_agg(k, ',' order by k) from json_object_keys(p->0) k)
     <> 'categories,danger,deadly,gemeldet,gemeldet_am,lat,lng,stadtteil,status,weggeraeumt,weggeraeumt_am,zuletzt' then
    bad := bad || E'\n  2: verrät zu viel'; end if;
  if p::text like '%' || b || '%' then bad := bad || E'\n  2: verrät das Konto'; end if;

  -- 3. Andere sehen nur ihre eigenen; anon darf gar nicht
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  set local role authenticated;
  if (select count(*) from json_array_elements(my_places()) x where not (x->>'gemeldet')::boolean) <> 4 then
    bad := bad || E'\n  3: b sieht falsche Orte'; end if;
  s := my_report_stats();
  if (s->'zeilen'->'muell'->>'ohne')::int <> 3 or (s->>'weggeraeumt')::int <> 1 or (s->>'ausgeblendet')::int <> 1 then
    bad := bad || E'\n  3: Zahlen für b falsch: ' || s; end if;
  begin perform cv_report_hidden(x) from reports x limit 1; bad := bad || E'\n  3: cv_report_hidden freigegeben';
  exception when insufficient_privilege then null; end;
  -- Archivierte Stellen liefert die Leseregel weiter nicht heraus
  if (select count(*) from reports where stadtteil like 'Teststadt%' and status = 'archived') <> 0 then
    bad := bad || E'\n  3: archivierte Stellen über die Leseregel sichtbar'; end if;
  reset role;
  set local role anon;
  begin perform my_places(); bad := bad || E'\n  3: anon darf my_places'; exception when insufficient_privilege then null; end;
  begin perform my_report_stats(); bad := bad || E'\n  3: anon darf my_report_stats'; exception when insufficient_privilege then null; end;
  reset role;

  if bad <> '' then raise exception 'meine_meldungen test failed: %', bad; end if;
  raise notice 'meine_meldungen test ok';
end $$;

select 'meine_meldungen test ok' as ergebnis;
rollback;
