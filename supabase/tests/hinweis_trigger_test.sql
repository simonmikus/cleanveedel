-- Clean Veedel – Test für Migration 20261214_18 (alter Hinweis-Trigger entfernt)
-- Ausführen nach Migration _18 im SQL Editor (als postgres). Legt Testkonten, eine Testmeldung und einen
-- Test-Fotoeintrag an und nimmt am Ende ALLES wieder zurück (rollback).
-- Ergebnis: Zeile 'hinweis_trigger test ok' oder Abbruch mit 'hinweis_trigger test failed: …'.
begin;

do $$
declare
  m uuid := gen_random_uuid();   -- meldet
  a uuid := gen_random_uuid();   -- erster Fake-Hinweis
  b uuid := gen_random_uuid();   -- zweiter Fake-Hinweis
  km text;
  rep uuid;
  t text;
  bad text := '';
begin
  -- 1. Trigger und Funktion sind weg
  if exists (select 1 from pg_trigger where tgname = 'flag_after_insert' and tgrelid = 'public.flags'::regclass) then
    bad := bad || E'\n  1: Trigger flag_after_insert gibt es noch';
  end if;
  if to_regprocedure('public.on_flag_insert()') is not null then
    bad := bad || E'\n  1b: Funktion on_flag_insert() gibt es noch';
  end if;

  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select x, 'test-hinw-' || x || '@example.invalid', '{"display_name":"Testhinw"}', 'authenticated', 'authenticated'
  from unnest(array[m, a, b]) x;
  select photo_key::text into km from profiles where id = m;
  insert into storage.objects (bucket_id, name, owner_id) values ('photos', km || '/meldung_h.jpg', m::text);
  insert into reports (lat, lng, categories, photo_path, reporter_id)
    values (50.92537, 6.91537, array['plastik'], km || '/meldung_h.jpg', m) returning id into rep;

  -- 2. Der alte Weg: flag_count steht aus früheren Runden schon bei 2 (Hinweise längst gelöscht).
  --    Vorher hätte der nächste Hinweis (3) die Meldung ausgeblendet, jetzt zählt nur die Zwei-Konten-Regel.
  update reports set flag_count = 2 where id = rep;
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  set local role authenticated;
  t := flag_fake(rep);
  reset role;
  if t <> 'noted' or (select status from reports where id = rep) <> 'open' then
    bad := bad || E'\n  2: ein Konto hat ausgeblendet (' || t || ', ' || (select status from reports where id = rep) || ')';
  end if;
  if (select flag_count from reports where id = rep) <> 2 then
    bad := bad || E'\n  2b: flag_count wird noch hochgezählt';
  end if;

  -- 3. Die Zwei-Konten-Regel greift weiter
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  set local role authenticated;
  t := flag_fake(rep);
  reset role;
  if t <> 'hidden' or (select status from reports where id = rep) <> 'hidden' then
    bad := bad || E'\n  3: zweites Konto blendet nicht aus (' || t || ')';
  end if;

  -- 4. Wiederherstellen geht weiter
  perform restore_report(rep);
  if (select status from reports where id = rep) <> 'open' or (select flag_count from reports where id = rep) <> 0 then
    bad := bad || E'\n  4: restore_report';
  end if;

  if bad <> '' then
    raise exception 'hinweis_trigger test failed:%', bad;
  end if;
  raise notice 'hinweis_trigger test ok';
end;
$$;

rollback;

select 'hinweis_trigger test ok' as ergebnis;
