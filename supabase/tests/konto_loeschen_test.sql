-- Clean Veedel – Test für „Konto löschen“ (Migration 20261216_18)
-- Ausführen nach der Migration im SQL Editor (als postgres). Legt Testkonten, Testmeldungen und
-- Test-Fotoeinträge an und nimmt am Ende ALLES wieder zurück (rollback). Löscht keine echten Dateien:
-- die Storage-Einträge sind nur Tabellenzeilen, das Löschen der Dateien übernimmt die Edge Function.
-- Ergebnis: Zeile 'konto_loeschen test ok' oder Abbruch mit 'konto_loeschen test failed: …'.
begin;

do $$
declare
  u_del uuid := gen_random_uuid();   -- löscht sein Konto; meldet A (mit Foto), ergänzt B mit Foto
  u_oth uuid := gen_random_uuid();   -- meldet B (ohne Foto), hakt A mit Nachher-Foto ab
  k_del text; k_oth text;
  a uuid; b uuid; c_id uuid;
  files text[];
  x int;
  bad text := '';
  lat0 double precision := 50.9450; lng0 double precision := 6.9200;
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select id, 'test-kl-' || id || '@example.invalid', '{"display_name":"Testloeschen"}', 'authenticated', 'authenticated'
  from unnest(array[u_del, u_oth]) as id;
  select photo_key::text into k_del from profiles where id = u_del;
  select photo_key::text into k_oth from profiles where id = u_oth;

  insert into storage.objects (bucket_id, name, owner_id) values
    ('photos', k_del || '/a.jpg', u_del::text),
    ('photos', k_del || '/zusatz_b.jpg', u_del::text),
    ('photos', k_del || '/nie_benutzt.jpg', u_del::text),   -- hochgeladen, aber nie verwendet
    ('photos', k_del || '/nur_foto_b.jpg', u_del::text),    -- Ergänzung nur mit Foto (ohne Kategorie, ohne Text)
    ('photos', k_oth || '/nachher_a.jpg', u_oth::text),
    ('photos', k_oth || '/fremd.jpg', u_oth::text);

  insert into reports (lat, lng, categories, photo_path, reporter_id)
    values (lat0, lng0, array['plastik'], k_del || '/a.jpg', u_del) returning id into a;
  insert into reports (lat, lng, categories, reporter_id)
    values (lat0 + 0.0015, lng0, array['glas'], u_oth) returning id into b;
  -- Ergänzungsfoto von u_del an B wird Meldefoto von B (Regel 06.12.2026), hier direkt nachgestellt
  insert into report_additions (report_id, user_id, categories, photo_path)
    values (b, u_del, array['glas'], k_del || '/zusatz_b.jpg');
  update reports set photo_path = k_del || '/zusatz_b.jpg' where id = b;
  insert into report_additions (report_id, user_id, photo_path) values (b, u_del, k_del || '/nur_foto_b.jpg');

  -- u_oth hakt A mit Nachher-Foto ab (Meldefoto von u_del = Vorher-Foto)
  begin
    insert into cleanups (report_id, user_id, kind, disposal, after_photo_path)
      values (a, u_oth, 'nachher', 'tuete', k_oth || '/nachher_a.jpg') returning id into c_id;
  exception when others then
    bad := bad || E'\n  0: Testvorbereitung, Abhaken ging nicht: ' || sqlerrm;
  end;

  -- 1: nur der Server darf die Funktion aufrufen
  if has_function_privilege('anon', 'public.account_delete_prepare(uuid)', 'execute') then
    bad := bad || E'\n  1: anon darf aufrufen'; end if;
  if has_function_privilege('authenticated', 'public.account_delete_prepare(uuid)', 'execute') then
    bad := bad || E'\n  1: authenticated darf aufrufen'; end if;
  if not has_function_privilege('service_role', 'public.account_delete_prepare(uuid)', 'execute') then
    bad := bad || E'\n  1: service_role darf nicht aufrufen'; end if;

  -- 2: Liste enthält genau die vier Fotos von u_del, keine fremden (scheitert nicht an der Ergänzung nur mit Foto)
  begin
    files := account_delete_prepare(u_del);
  exception when others then
    raise exception 'konto_loeschen test failed: prepare bricht ab: %', sqlerrm;
  end;
  if cardinality(files) <> 4 then bad := bad || E'\n  2: ' || cardinality(files) || ' Dateien statt 4: ' || array_to_string(files, ', '); end if;
  if not (k_del || '/nie_benutzt.jpg' = any (files)) then bad := bad || E'\n  2: unbenutztes Foto fehlt'; end if;
  if exists (select 1 from unnest(files) f where split_part(f, '/', 1) <> k_del) then
    bad := bad || E'\n  2: fremdes Foto in der Liste'; end if;

  -- 3: Verweise gelöst: Meldefoto A, Meldefoto B (aus Ergänzung), Ergänzungsfoto
  if (select photo_path from reports where id = a) is not null then bad := bad || E'\n  3: Meldefoto A steht noch'; end if;
  if (select photo_path from reports where id = b) is not null then bad := bad || E'\n  3: Meldefoto B steht noch'; end if;
  if exists (select 1 from report_additions where report_id = b and photo_path is not null) then
    bad := bad || E'\n  3: Ergänzungsfoto steht noch'; end if;
  select count(*) into x from report_additions where report_id = b;
  if x <> 1 then bad := bad || E'\n  3: ' || x || ' Ergänzungen an B statt 1 (Ergänzung nur mit Foto nicht gelöscht?)'; end if;

  -- 4: Konto löschen wie auth.admin.deleteUser: abgehakte Stelle von u_oth bleibt und zählt weiter
  delete from auth.users where id = u_del;
  if exists (select 1 from profiles where id = u_del) then bad := bad || E'\n  4: Profil steht noch'; end if;
  if (select reporter_id from reports where id = a) is not null then bad := bad || E'\n  4: reporter_id steht noch'; end if;
  if not exists (select 1 from reports where id = a) then bad := bad || E'\n  4: Meldung A gelöscht'; end if;
  if c_id is not null then
    select count(*) into x from cleanups where id = c_id and user_id = u_oth;
    if x <> 1 then bad := bad || E'\n  4: abgehakte Stelle von u_oth weg'; end if;
  end if;
  if exists (select 1 from report_additions where report_id = b and user_id is not null) then
    bad := bad || E'\n  4: Ergänzung noch mit Konto verknüpft'; end if;

  -- 5: Unbekanntes Konto ergibt leere Liste, kein Fehler; null wird abgelehnt
  if cardinality(account_delete_prepare(gen_random_uuid())) <> 0 then bad := bad || E'\n  5: unbekanntes Konto nicht leer'; end if;
  begin
    perform account_delete_prepare(null);
    bad := bad || E'\n  5: null wurde angenommen';
  exception when others then
    if sqlerrm <> 'invalid' then bad := bad || E'\n  5: falscher Fehler ' || sqlerrm; end if;
  end;

  if bad <> '' then
    raise exception 'konto_loeschen test failed: %', bad;
  end if;
  raise notice 'konto_loeschen test ok';
end;
$$;

select 'konto_loeschen test ok' as ergebnis;
rollback;
