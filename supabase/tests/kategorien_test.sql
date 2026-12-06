-- Clean Veedel – Tests für mehrere Kategorien, Gefahr und Duplikat-Abstand 10 m (Migration 20261205_14)
-- Ausführen nach den Migrationen _14 bis _16 im SQL Editor (als postgres). Legt Testkonten und Testmeldungen an
-- und nimmt am Ende ALLES wieder zurück (rollback).
-- Ergebnis: Zeile 'kategorien test ok' oder Abbruch mit 'kategorien test failed: …'.
begin;

do $$
declare
  u    uuid := gen_random_uuid();
  a    uuid; b uuid; x uuid;
  r    record;
  det  text;
  bad  text := '';
  -- 1 m Breite = 1/111320 Grad; 1 m Länge bei 50,92° ≈ 1/(111320·cos 50,92°) Grad
  mlat double precision := 1.0 / 111320;
  mlng double precision := 1.0 / (111320 * cos(radians(50.92)));
  lat0 double precision := 50.9200; lng0 double precision := 6.9420;   -- Testorte, je ca. 110 m auseinander
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  values (u, 'test-kat-' || u || '@example.invalid', '{"display_name":"Testkat"}', 'authenticated', 'authenticated');

  -- ===== 1. Liste wird vereinheitlicht: feste Reihenfolge, ohne doppelte; Hauptkategorie und Gefahr =====
  insert into reports (lat, lng, categories) values (lat0, lng0, array['lebensgefahr', 'plastik', 'plastik', 'kippen'])
  returning * into r;
  if r.categories <> array['kippen', 'plastik', 'lebensgefahr'] then bad := bad || E'\n  1: Liste ' || r.categories::text; end if;
  if r.category <> 'kippen' then bad := bad || E'\n  1: Hauptkategorie ' || r.category; end if;
  if not r.danger then bad := bad || E'\n  1: Gefahr nicht erkannt'; end if;
  if not r.deadly then bad := bad || E'\n  1: Lebensgefahr nicht erkannt'; end if;

  insert into reports (lat, lng, categories, danger) values (lat0 + 0.001, lng0, array['glas'], true) returning * into r;
  if r.danger then bad := bad || E'\n  1b: danger ließ sich ohne Gefahr setzen'; end if;
  insert into reports (lat, lng, categories) values (lat0 + 0.0015, lng0, array['scherben', 'gefahr']) returning * into r;
  if not r.danger or r.deadly then bad := bad || E'\n  1c: Scherben/Gefahr: danger ' || r.danger || ', deadly ' || r.deadly; end if;

  -- ===== 2. Ältere Seitenstände: nur category (auch kleinmuell) =====
  insert into reports (lat, lng, category) values (lat0 + 0.002, lng0, 'kleinmuell') returning * into r;
  if r.categories <> array['kleinmuell'] or r.category <> 'kleinmuell' then bad := bad || E'\n  2: alte Kategorie ' || r.categories::text; end if;
  insert into reports (lat, lng, category) values (lat0 + 0.003, lng0, 'sperrmuell') returning * into r;
  if r.categories <> array['sperrmuell'] then bad := bad || E'\n  2b: alte Kategorie sperrmuell'; end if;

  -- ===== 3. Unerlaubte Werte =====
  begin
    insert into reports (lat, lng, categories) values (lat0 + 0.004, lng0, array['kleinmuell']);
    bad := bad || E'\n  3: kleinmuell als neue Liste angenommen';
  exception when others then if sqlerrm <> 'category' then bad := bad || E'\n  3: falscher Fehler ' || sqlerrm; end if; end;
  begin
    insert into reports (lat, lng, categories) values (lat0 + 0.004, lng0, array['glas', 'unsinn']);
    bad := bad || E'\n  3b: unbekannter Wert angenommen';
  exception when others then if sqlerrm <> 'category' then bad := bad || E'\n  3b: falscher Fehler ' || sqlerrm; end if; end;
  begin
    insert into reports (lat, lng, categories) values (lat0 + 0.004, lng0, array['glas', null]);
    bad := bad || E'\n  3c: NULL in der Liste angenommen';
  exception when others then if sqlerrm <> 'category' then bad := bad || E'\n  3c: falscher Fehler ' || sqlerrm; end if; end;
  begin
    insert into reports (lat, lng) values (lat0 + 0.004, lng0);
    bad := bad || E'\n  3d: Meldung ohne Kategorie angenommen';
  exception when others then if sqlerrm <> 'category' then bad := bad || E'\n  3d: falscher Fehler ' || sqlerrm; end if; end;

  -- ===== 4. Abstand 10 m =====
  insert into reports (lat, lng, categories) values (lat0 + 0.005, lng0, array['plastik']) returning id into a;
  -- 12 m nördlich: erlaubt
  insert into reports (lat, lng, categories) values (lat0 + 0.005 + 12 * mlat, lng0, array['plastik']) returning id into b;
  -- 12 m östlich: erlaubt (andere Straßenseite)
  insert into reports (lat, lng, categories) values (lat0 + 0.005, lng0 + 12 * mlng, array['plastik']);
  -- 8 m nördlich + 8 m östlich = 11,3 m: erlaubt (ein Rechteck hätte das abgelehnt)
  insert into reports (lat, lng, categories) values (lat0 + 0.005 - 8 * mlat, lng0 - 8 * mlng, array['plastik']);
  -- 7 m westlich: abgelehnt (a 7 m, Diagonal-Meldung 8,1 m), detail nennt die nächste Meldung (a)
  begin
    insert into reports (lat, lng, categories) values (lat0 + 0.005, lng0 - 7 * mlng, array['glas']);
    bad := bad || E'\n  4: 7 m entfernt angenommen';
  exception when others then
    get stacked diagnostics det = pg_exception_detail;
    if sqlerrm <> 'duplicate' then bad := bad || E'\n  4: falscher Fehler ' || sqlerrm;
    elsif det is distinct from a::text then bad := bad || E'\n  4: detail ist nicht die vorhandene Meldung: ' || coalesce(det, 'null'); end if;
  end;
  -- 4 m nördlich von a (8 m südlich von b): nächste Meldung ist a
  begin
    insert into reports (lat, lng, categories) values (lat0 + 0.005 + 4 * mlat, lng0, array['glas']);
    bad := bad || E'\n  4b: 4 m entfernt angenommen';
  exception when others then
    get stacked diagnostics det = pg_exception_detail;
    if sqlerrm <> 'duplicate' or det is distinct from a::text then bad := bad || E'\n  4b: ' || sqlerrm || ' / ' || coalesce(det, 'null'); end if;
  end;
  -- Älter als 24 Stunden oder nicht mehr offen: kein Duplikat
  insert into reports (lat, lng, categories) values (lat0 + 0.007, lng0, array['plastik']) returning id into x;
  update reports set created_at = now() - interval '25 hours' where id = x;
  insert into reports (lat, lng, categories) values (lat0 + 0.007, lng0, array['plastik']) returning id into x;
  update reports set status = 'cleaned', cleaned_at = now() where id = x;
  insert into reports (lat, lng, categories) values (lat0 + 0.007, lng0, array['plastik']);

  -- ===== 5. Mit den Rechten eines Kontos (wie über die API) =====
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
  set local role authenticated;
  insert into reports (lat, lng, categories, reporter_id) values (lat0 + 0.009, lng0, array['papier', 'scherben'], u);
  begin
    insert into reports (lat, lng, categories, reporter_id, danger) values (lat0 + 0.010, lng0, array['papier'], u, true);
    bad := bad || E'\n  5: danger durfte mitgeschickt werden';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  5: falscher Fehler ' || sqlerrm;
  end;
  begin
    insert into reports (lat, lng, categories, reporter_id, deadly) values (lat0 + 0.010, lng0, array['papier'], u, true);
    bad := bad || E'\n  5: deadly durfte mitgeschickt werden';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  5: falscher Fehler (deadly) ' || sqlerrm;
  end;
  reset role;
  if not exists (select 1 from reports where reporter_id = u and categories = array['papier', 'scherben'] and danger) then
    bad := bad || E'\n  5: Meldung mit Konto nicht richtig gespeichert';
  end if;
  set local role anon;
  begin
    perform categories, danger, deadly from reports limit 1;
  exception when others then bad := bad || E'\n  5b: categories/danger nicht öffentlich lesbar: ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);

  -- ===== 6. Alte Meldungen übernommen: keine Meldung ohne Liste =====
  if exists (select 1 from reports where categories is null or cardinality(categories) = 0
             or categories[1] is distinct from category) then
    bad := bad || E'\n  6: Meldung ohne passende Kategorienliste vorhanden';
  end if;

  if bad <> '' then
    raise exception 'kategorien test failed:%', bad;
  end if;
  raise notice 'kategorien test ok';
end;
$$;

rollback;

select 'kategorien test ok' as ergebnis;
