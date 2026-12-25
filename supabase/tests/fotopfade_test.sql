-- Clean Veedel – Test für Fotopfade ohne Ordner (Migration 20261224_29)
-- Im SQL Editor als postgres ausführen. Nimmt am Ende ALLES zurück (rollback).
-- Ergebnis: Zeile 'fotopfade test ok' oder Abbruch mit 'fotopfade test failed: …'.
begin;

do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); bad text := '';
  ka text; a_new text := gen_random_uuid() || '.jpg'; a_new2 text := gen_random_uuid() || '.jpg';
  b_new text := gen_random_uuid() || '.jpg'; a_old text; a_old2 text; mv text; mv2 text; r uuid; r2 uuid; rb uuid; j json; n int; ok boolean;
  a_c1 text := gen_random_uuid() || '.jpg'; a_c2 text := gen_random_uuid() || '.jpg';
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select x, 'test-fp-' || x || '@example.invalid', '{"display_name":"Testfp"}', 'authenticated', 'authenticated' from unnest(array[a, b]) x;
  select photo_key::text into ka from profiles where id = a;
  a_old := ka || '/' || gen_random_uuid() || '.jpg'; a_old2 := ka || '/' || gen_random_uuid() || '.jpg';
  insert into storage.objects (bucket_id, name, owner_id) values
    ('photos', a_new, a::text), ('photos', a_new2, a::text), ('photos', b_new, b::text), ('photos', a_old, a::text),
    ('photos', a_old2, a::text), ('photos', a_c1, a::text), ('photos', a_c2, a::text);
  insert into reports (lat, lng, category, categories, reporter_id) values (50.94, 6.95, 'sonstiges', '{sonstiges}', b) returning id into rb;

  -- 1. photo_ok nur über den Eigentümer
  if not photo_ok(a_new, a) then bad := bad || E'\n  1: eigenes Foto ohne Ordner abgelehnt'; end if;
  if photo_ok(b_new, a) then bad := bad || E'\n  1: fremdes Foto angenommen'; end if;
  if not photo_ok(a_old, a) then bad := bad || E'\n  1: eigenes altes Foto abgelehnt'; end if;
  if photo_ok(gen_random_uuid() || '.jpg', a) then bad := bad || E'\n  1: nicht hochgeladenes Foto angenommen'; end if;
  if photo_ok(null, a) or photo_ok(a_new, null) then bad := bad || E'\n  1: null angenommen'; end if;

  -- 2. Melden mit Konto (RLS ohne Ordner, Trigger prüft das Foto)
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin
    insert into reports (lat, lng, category, categories, reporter_id, photo_path)
    values (50.95, 6.95, 'sonstiges', '{sonstiges}', a, a_new) returning id into r;
  exception when others then bad := bad || E'\n  2: Melden mit eigenem Foto scheitert: ' || sqlerrm; end;
  begin
    insert into reports (lat, lng, category, categories, reporter_id, photo_path)
    values (50.96, 6.95, 'sonstiges', '{sonstiges}', a, b_new);
    bad := bad || E'\n  2: Melden mit fremdem Foto geht';
  exception when others then null; end;
  begin
    insert into reports (lat, lng, category, categories, reporter_id, photo_path)
    values (50.97, 6.95, 'sonstiges', '{sonstiges}', a, a_new);
    bad := bad || E'\n  2: dasselbe Foto zweimal gemeldet';
  exception when others then null; end;
  begin
    insert into reports (lat, lng, category, categories, reporter_id)
    values (50.98, 6.95, 'sonstiges', '{sonstiges}', b);
    bad := bad || E'\n  2: Melden im Namen eines anderen Kontos geht';
  exception when others then null; end;

  -- 2b. Abhaken: fremdes Foto, schon als Meldefoto benutztes Foto, eigene neue Fotos
  begin
    insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
    values (rb, a, 'fotos', 'tuete', b_new, a_c2);
    bad := bad || E'\n  2b: Abhaken mit fremdem Vorher-Foto geht';
  exception when others then null; end;
  begin
    insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
    values (rb, a, 'fotos', 'tuete', a_c1, a_new);
    bad := bad || E'\n  2b: Meldefoto als Nachher-Foto benutzt';
  exception when others then null; end;
  begin
    insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
    values (rb, a, 'fotos', 'tuete', a_c1, a_c2);
  exception when others then bad := bad || E'\n  2b: Abhaken mit eigenen Fotos scheitert: ' || sqlerrm; end;

  -- 3. Hochladen (Regel auf storage.objects)
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('photos', gen_random_uuid() || '.jpg', a::text);
  exception when others then bad := bad || E'\n  3: neuer Name abgelehnt: ' || sqlerrm; end;
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('photos', ka || '/' || gen_random_uuid() || '.jpg', a::text);
  exception when others then bad := bad || E'\n  3: alter eigener Ordner abgelehnt (bis _30 erlaubt): ' || sqlerrm; end;
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('photos', 'fremd/' || gen_random_uuid() || '.jpg', a::text);
    bad := bad || E'\n  3: beliebiger Ordner angenommen';
  exception when others then null; end;
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('photos', 'x.jpg', a::text);
    bad := bad || E'\n  3: beliebiger Name angenommen';
  exception when others then null; end;
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('photos', gen_random_uuid() || '.jpg.html', a::text);
    bad := bad || E'\n  3: falsche Endung angenommen';
  exception when others then null; end;
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('photos', upper(gen_random_uuid()::text) || '.jpg', a::text);
    bad := bad || E'\n  3: Großbuchstaben angenommen';
  exception when others then null; end;
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('photos', '../' || gen_random_uuid() || '.jpg', a::text);
    bad := bad || E'\n  3: ../ angenommen';
  exception when others then null; end;
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('photos', '/' || gen_random_uuid() || '.jpg', a::text);
    bad := bad || E'\n  3: führender / angenommen';
  exception when others then null; end;
  begin
    update storage.objects set name = gen_random_uuid() || '.jpg' where bucket_id = 'photos' and name = b_new;
    get diagnostics n = row_count;
    if n > 0 then bad := bad || E'\n  3: fremde Datei umbenannt'; end if;
  exception when others then null; end;
  begin
    delete from storage.objects where bucket_id = 'photos' and name = b_new;
    get diagnostics n = row_count;
    if n > 0 then bad := bad || E'\n  3: fremde Datei gelöscht'; end if;
  exception when others then null; end;

  -- 4. Verschiebe-Funktionen nur für service_role
  begin
    perform photo_move_start();
    bad := bad || E'\n  4: authenticated darf photo_move_start';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from photo_moves;
    bad := bad || E'\n  4: authenticated liest photo_moves';
  exception when insufficient_privilege then null; end;
  reset role;
  set local role anon;
  begin
    perform photo_move_done('x', 'y');
    bad := bad || E'\n  4: anon darf photo_move_done';
  exception when insufficient_privilege then null; end;
  reset role;

  -- 5. Verschieben: alter Pfad in Meldung und Abhakung, Eigentümer geht beim Verschieben verloren
  set local session_replication_role = replica;
  insert into reports (lat, lng, category, categories, reporter_id, photo_path, status)
  values (50.99, 6.95, 'sonstiges', '{sonstiges}', b, a_old, 'cleaned') returning id into r2;
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (r2, a, 'fotos', 'tuete', a_old, a_new2);
  set local session_replication_role = origin;

  j := photo_move_start();
  select e->>'new' into mv from json_array_elements(j) e where e->>'old' = a_old;
  if mv is null then bad := bad || E'\n  5: altes Foto nicht in der Liste'; end if;
  if exists (select 1 from json_array_elements(j) e where e->>'old' in (a_new, a_new2, b_new)) then
    bad := bad || E'\n  5: Foto ohne Ordner in der Liste'; end if;
  if mv !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg$' then
    bad := bad || E'\n  5: neuer Name falsch: ' || coalesce(mv, 'null'); end if;
  if exists (select 1 from json_array_elements(j) e where e->>'old' = a_old2) then
    bad := bad || E'\n  5: unbenutztes Ordnerfoto in der Liste'; end if;
  if photo_move_done(a_old, mv) then bad := bad || E'\n  5: fertig gemeldet, bevor die Datei umgezogen ist'; end if;
  update storage.objects set name = mv, owner_id = null, owner = null, created_at = now() - interval '10 days'
  where bucket_id = 'photos' and name = a_old;
  if exists (select 1 from orphan_photos(100000) x where x = mv) then
    bad := bad || E'\n  5: Foto mitten im Verschieben gilt als verwaist'; end if;
  if not photo_move_done(a_old, mv) then bad := bad || E'\n  5: Nachtragen scheitert'; end if;
  if (select photo_path from reports where id = r2) is distinct from mv then bad := bad || E'\n  5: Meldung nicht umgestellt'; end if;
  if (select before_photo_path from cleanups where report_id = r2) is distinct from mv then bad := bad || E'\n  5: Abhakung nicht umgestellt'; end if;
  if (select after_photo_path from cleanups where report_id = r2) is distinct from a_new2 then bad := bad || E'\n  5: falsches Foto umgestellt'; end if;
  if (select owner_id from storage.objects where bucket_id = 'photos' and name = mv) is distinct from a::text then
    bad := bad || E'\n  5: Eigentümer nicht wiederhergestellt'; end if;
  if photo_move_done(a_old, mv) then bad := bad || E'\n  5: zweimal nachgetragen'; end if;
  if exists (select 1 from json_array_elements(photo_move_start()) e where e->>'old' = a_old) then
    bad := bad || E'\n  5: erledigtes Foto wieder in der Liste'; end if;
  -- Verschieben, bei dem der Eigentümer erhalten bleibt
  set local session_replication_role = replica;
  update reports set photo_path = a_old2 where id = rb;
  set local session_replication_role = origin;
  select e->>'new' into mv2 from json_array_elements(photo_move_start()) e where e->>'old' = a_old2;
  update storage.objects set name = mv2 where bucket_id = 'photos' and name = a_old2;
  ok := photo_move_done(a_old2, mv2);   -- eigener Schritt: Teilabfragen in derselben Bedingung liefen sonst vorher
  if not ok or (select photo_path from reports where id = rb) is distinct from mv2
     or (select owner_id from storage.objects where bucket_id = 'photos' and name = mv2) is distinct from a::text then
    bad := bad || E'\n  5: Verschieben mit erhaltenem Eigentümer scheitert'; end if;
  if (select allowed_mime_types from storage.buckets where id = 'photos') is distinct from array['image/jpeg'] then
    bad := bad || E'\n  6: Bucket nimmt nicht nur JPEG'; end if;

  if bad <> '' then raise exception 'fotopfade test failed: %', bad; end if;
end $$;

select 'fotopfade test ok';
rollback;
