-- Clean Veedel – Tests für „Meldung erweitern“ und Fake bei Meldungen mit Foto (Migration 20261205_15)
-- Ausführen nach den Migrationen _14 bis _16 im SQL Editor (als postgres). Legt Testkonten, Testmeldungen und
-- Test-Fotoeinträge an und nimmt am Ende ALLES wieder zurück (rollback).
-- Ergebnis: Zeile 'ergaenzungen_fake test ok' oder Abbruch mit 'ergaenzungen_fake test failed: …'.
begin;

do $$
declare
  m uuid := gen_random_uuid();   -- meldet
  a uuid := gen_random_uuid();   -- ergänzt, erster Fake-Hinweis
  b uuid := gen_random_uuid();   -- zweiter Fake-Hinweis
  c uuid := gen_random_uuid();   -- Tagesgrenzen
  km text; ka text; kb text; kc text;
  rep_r uuid; rep_p uuid; rep_q uuid; rep_cl uuid; rep_n uuid; x uuid;
  res json; t text; expect text;
  photos uuid[] := '{}';
  bad text := '';
  i int;
  lat0 double precision := 50.9250; lng0 double precision := 6.9150;   -- Lindenthal, je ca. 110 m auseinander
  jwt_m text; jwt_a text; jwt_b text; jwt_c text;
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select x2, 'test-erg-' || x2 || '@example.invalid', '{"display_name":"Testerg"}', 'authenticated', 'authenticated'
  from unnest(array[m, a, b, c]) x2;
  select photo_key::text into km from profiles where id = m;
  select photo_key::text into ka from profiles where id = a;
  select photo_key::text into kb from profiles where id = b;
  select photo_key::text into kc from profiles where id = c;
  jwt_m := json_build_object('sub', m, 'role', 'authenticated')::text;
  jwt_a := json_build_object('sub', a, 'role', 'authenticated')::text;
  jwt_b := json_build_object('sub', b, 'role', 'authenticated')::text;
  jwt_c := json_build_object('sub', c, 'role', 'authenticated')::text;

  insert into storage.objects (bucket_id, name, owner_id) values
    ('photos', km || '/meldung_p.jpg', m::text),
    ('photos', ka || '/ergaenzung_1.jpg', a::text),
    ('photos', kb || '/fremd.jpg', b::text),
    ('photos', kb || '/zweit.jpg', b::text),
    ('photos', kb || '/nachher.jpg', b::text),
    ('photos', kb || '/reserviert.jpg', b::text);
  for i in 1..11 loop
    insert into storage.objects (bucket_id, name, owner_id) values ('photos', km || '/serie_' || i || '.jpg', m::text);
  end loop;

  -- R ohne Foto, P mit Foto, CL beseitigt (alle von m)
  insert into reports (lat, lng, categories, reporter_id) values (lat0, lng0, array['plastik'], m) returning id into rep_r;
  insert into reports (lat, lng, categories, photo_path, reporter_id)
    values (lat0 + 0.001, lng0, array['kippen'], km || '/meldung_p.jpg', m) returning id into rep_p;
  insert into reports (lat, lng, categories, reporter_id) values (lat0 + 0.002, lng0, array['glas'], m) returning id into rep_cl;
  update reports set status = 'cleaned', cleaned_at = now() where id = rep_cl;
  insert into reports (lat, lng, categories, reporter_id) values (lat0 + 0.0025, lng0, array['glas'], m) returning id into rep_n;   -- bleibt ohne Foto

  -- ===== 1. Ergänzen nur mit Konto =====
  perform set_config('request.jwt.claims', '', true);
  begin
    perform add_to_report(rep_r, array['lebensgefahr']);
    bad := bad || E'\n  1: ohne Konto ergänzt';
  exception when others then if sqlerrm <> 'login' then bad := bad || E'\n  1: falscher Fehler ' || sqlerrm; end if; end;
  set local role anon;
  begin
    perform add_to_report(rep_r, array['lebensgefahr']);
    bad := bad || E'\n  1b: anon darf add_to_report aufrufen';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  1b: falscher Fehler ' || sqlerrm;
  end;
  begin
    insert into report_additions (report_id, categories) values (rep_r, array['lebensgefahr']);
    bad := bad || E'\n  1c: anon darf direkt eintragen';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  1c: falscher Fehler ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claims', jwt_a, true);
  set local role authenticated;
  begin
    insert into report_additions (report_id, user_id, categories) values (rep_r, a, array['lebensgefahr']);
    bad := bad || E'\n  1d: Konto darf direkt eintragen (ohne Prüfungen)';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  1d: falscher Fehler ' || sqlerrm;
  end;

  -- ===== 2. Ergänzen mit Konto: Gefahr/Lebensgefahr übernommen, nichts wird überschrieben =====
  res := add_to_report(rep_r, array['lebensgefahr', 'plastik'], '  Liegt seit Minuten da  ', ka || '/ergaenzung_1.jpg');
  reset role;
  if (res->>'danger')::boolean is not true or not (select danger from reports where id = rep_r) then
    bad := bad || E'\n  2: Gefahr aus Ergänzung nicht übernommen';
  end if;
  if (select categories from reports where id = rep_r) <> array['plastik'] then bad := bad || E'\n  2: Kategorien der Meldung überschrieben'; end if;
  if (select note from report_additions where id = (res->>'id')::uuid) <> 'Liegt seit Minuten da' then bad := bad || E'\n  2: Text nicht getrimmt/gespeichert'; end if;
  if (select categories from report_additions where id = (res->>'id')::uuid) <> array['plastik', 'lebensgefahr'] then bad := bad || E'\n  2: Kategorien der Ergänzung'; end if;
  if (res->>'deadly')::boolean is not true or not (select deadly from reports where id = rep_r) then
    bad := bad || E'\n  2: Lebensgefahr aus Ergänzung nicht übernommen';
  end if;
  -- Meldung ohne Foto: das Ergänzungsfoto wird ihr Foto; ein weiteres ersetzt es nicht
  if (select photo_path from reports where id = rep_r) is distinct from ka || '/ergaenzung_1.jpg'
     or res->>'report_photo' is distinct from ka || '/ergaenzung_1.jpg' then
    bad := bad || E'\n  2b: Ergänzungsfoto nicht als Foto der Meldung übernommen';
  end if;
  perform set_config('request.jwt.claims', jwt_b, true);
  perform add_to_report(rep_r, '{}', null, kb || '/zweit.jpg');
  if (select photo_path from reports where id = rep_r) <> ka || '/ergaenzung_1.jpg' then bad := bad || E'\n  2c: Foto der Meldung überschrieben'; end if;
  if (select user_id from report_additions where id = (res->>'id')::uuid) <> a then bad := bad || E'\n  2: Konto nicht gespeichert'; end if;

  -- ===== 3. Ablehnungen =====
  perform set_config('request.jwt.claims', jwt_a, true);
  foreach t in array array['wording', 'empty', 'category', 'photo_reuse', 'photo_foreign', 'photo_missing', 'photo_report', 'not_open', 'note'] loop
    begin
      case t
        when 'wording'       then perform add_to_report(rep_r, '{}', 'du penner');
        when 'empty'         then perform add_to_report(rep_r, '{}', '   ');
        when 'category'      then perform add_to_report(rep_r, array['kleinmuell']);
        when 'photo_reuse'   then perform add_to_report(rep_r, '{}', null, ka || '/ergaenzung_1.jpg');
        when 'photo_foreign' then perform add_to_report(rep_r, '{}', null, kb || '/fremd.jpg');
        when 'photo_missing' then perform add_to_report(rep_r, '{}', null, ka || '/gibtsnicht.jpg');
        when 'photo_report'  then perform add_to_report(rep_r, '{}', null, km || '/meldung_p.jpg');
        when 'not_open'      then perform add_to_report(rep_cl, array['glas']);
        when 'note'          then perform add_to_report(rep_r, '{}', repeat('a', 501));
      end case;
      bad := bad || E'\n  3: angenommen: ' || t;
    exception when others then
      -- erwarteter Fehler vorab: ein CASE … THEN direkt in der IF-Bedingung beendet die Bedingung zu früh
      expect := case when t like 'photo%' then 'photo' else t end;
      if sqlerrm <> expect then bad := bad || E'\n  3: ' || t || ' falscher Fehler ' || sqlerrm; end if;
    end;
  end loop;

  -- ===== 4. Tagesgrenze 20 =====
  perform set_config('request.jwt.claims', jwt_c, true);
  for i in 1..20 loop perform add_to_report(rep_r, '{}', 'Nummer ' || i); end loop;
  begin
    perform add_to_report(rep_r, '{}', 'Nummer 21');
    bad := bad || E'\n  4: 21. Ergänzung angenommen';
  exception when others then if sqlerrm <> 'limit' then bad := bad || E'\n  4: falscher Fehler ' || sqlerrm; end if; end;

  -- ===== 5. Lesen: ohne Konto sichtbar, aber nie das Konto =====
  perform set_config('request.jwt.claims', '', true);
  set local role anon;
  if (select count(*) from report_additions where report_id = rep_r) <> 22 then bad := bad || E'\n  5: Ergänzungen nicht lesbar'; end if;
  begin
    perform user_id from report_additions limit 1;
    bad := bad || E'\n  5: user_id öffentlich lesbar';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  5: falscher Fehler ' || sqlerrm;
  end;
  reset role;

  -- ===== 6. Meldefoto darf kein Ergänzungsfoto sein =====
  begin
    insert into reports (lat, lng, categories, photo_path, reporter_id) values (lat0 + 0.003, lng0, array['glas'], ka || '/ergaenzung_1.jpg', a);
    bad := bad || E'\n  6: Ergänzungsfoto als Meldefoto angenommen';
  exception when others then if sqlerrm <> 'photo' then bad := bad || E'\n  6: falscher Fehler ' || sqlerrm; end if; end;

  -- ===== 7. Fake bei Meldung mit Foto: zwei Konten, Melder zählt nicht =====
  perform set_config('request.jwt.claims', jwt_m, true);
  begin
    perform flag_fake(rep_p);
    bad := bad || E'\n  7: Melder durfte eigene Meldung als Fake melden';
  exception when others then if sqlerrm <> 'own' then bad := bad || E'\n  7: falscher Fehler ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', jwt_a, true);
  set local role authenticated;
  begin
    insert into flags (report_id, user_id, reason) values (rep_p, a, 'fake');
    bad := bad || E'\n  7b: direktes Eintragen in flags erlaubt';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'\n  7b: falscher Fehler ' || sqlerrm;
  end;
  t := flag_fake(rep_p);
  reset role;
  if t <> 'noted' or (select status from reports where id = rep_p) <> 'open' then bad := bad || E'\n  7c: nach erstem Hinweis nicht mehr sichtbar (' || t || ')'; end if;
  begin
    perform flag_fake(rep_p);
    bad := bad || E'\n  7d: doppelter Hinweis angenommen';
  exception when others then if sqlerrm <> 'already' then bad := bad || E'\n  7d: falscher Fehler ' || sqlerrm; end if; end;
  begin
    perform flag_fake(rep_n);
    bad := bad || E'\n  7e: Meldung ohne Foto über flag_fake';
  exception when others then if sqlerrm <> 'no_photo' then bad := bad || E'\n  7e: falscher Fehler ' || sqlerrm; end if; end;
  -- Nachher-Foto-Abhaken bleibt möglich, solange sie sichtbar ist; Fake über cleanups weiterhin nicht
  begin
    insert into cleanups (report_id, user_id, kind) values (rep_p, a, 'fake');
    bad := bad || E'\n  7f: Fake über cleanups bei Meldung mit Foto';
  exception when others then if sqlerrm <> 'needs_photo' then bad := bad || E'\n  7f: falscher Fehler ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', jwt_b, true);
  t := flag_fake(rep_p);
  if t <> 'hidden' or (select status from reports where id = rep_p) <> 'hidden' then bad := bad || E'\n  7g: zweites Konto blendet nicht aus (' || t || ')'; end if;
  -- ausgeblendet: Meldung und ihre Ergänzungen nicht mehr öffentlich
  insert into report_additions (report_id, categories) values (rep_p, array['glas']);
  set local role anon;
  perform set_config('request.jwt.claims', '', true);
  if exists (select 1 from reports where id = rep_p) then bad := bad || E'\n  7h: ausgeblendete Meldung lesbar'; end if;
  if exists (select 1 from report_additions where report_id = rep_p) then bad := bad || E'\n  7i: Ergänzung einer ausgeblendeten Meldung lesbar'; end if;
  reset role;

  -- ===== 8. Wiederherstellen =====
  perform restore_report(rep_p);
  if (select status from reports where id = rep_p) <> 'open' or exists (select 1 from flags where report_id = rep_p) then
    bad := bad || E'\n  8: restore_report bei Fake-Hinweisen';
  end if;
  begin
    perform restore_report(rep_p);
    bad := bad || E'\n  8b: zweimal wiederhergestellt';
  exception when others then if sqlerrm <> 'not_fake' then bad := bad || E'\n  8b: falscher Fehler ' || sqlerrm; end if; end;

  -- ===== 9. Fake-Hinweise zählen zur Grenze „ohne Foto und Fake: 10 pro Tag“ =====
  for i in 1..11 loop
    insert into reports (lat, lng, categories, photo_path, reporter_id)
      values (lat0 + 0.004 + 0.0011 * i, lng0, array['kippen'], km || '/serie_' || i || '.jpg', m) returning id into x;
    photos := photos || x;
  end loop;
  perform set_config('request.jwt.claims', jwt_c, true);
  for i in 1..10 loop perform flag_fake(photos[i]); end loop;
  begin
    perform flag_fake(photos[11]);
    bad := bad || E'\n  9: 11. Fake-Hinweis angenommen';
  exception when others then if sqlerrm <> 'limit_nofoto' then bad := bad || E'\n  9: falscher Fehler ' || sqlerrm; end if; end;
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (rep_n, c, 'ohne_foto', 'tuete');
    bad := bad || E'\n  9b: ohne Foto trotz 10 Fake-Hinweisen';
  exception when others then if sqlerrm <> 'limit_nofoto' then bad := bad || E'\n  9b: falscher Fehler ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', '', true);

  -- ===== 9c. Für eine fremde Route reserviert: Ergänzung ja, aber ihr Foto wird nicht Meldefoto =====
  insert into reservations (report_id, user_id, expires_at) values (rep_n, c, now() + interval '1 hour');
  perform set_config('request.jwt.claims', jwt_b, true);
  perform add_to_report(rep_n, '{}', null, kb || '/reserviert.jpg');
  perform set_config('request.jwt.claims', '', true);
  if (select photo_path from reports where id = rep_n) is not null then
    bad := bad || E'\n  9c: Ergänzungsfoto wurde trotz fremder Reservierung Meldefoto';
  end if;
  if not exists (select 1 from report_additions where report_id = rep_n and photo_path = kb || '/reserviert.jpg') then
    bad := bad || E'\n  9c: Ergänzung an reservierter Stelle fehlt';
  end if;

  -- ===== 10. Ergänzungsfoto zählt wie ein Meldefoto (Entscheidung Simon 06.12.2026) =====
  -- Fake braucht jetzt zwei Konten, ohne Foto abhaken geht nicht mehr …
  begin
    insert into cleanups (report_id, user_id, kind) values (rep_r, b, 'fake');
    bad := bad || E'\n  10: Fake über cleanups trotz Ergänzungsfoto';
  exception when others then if sqlerrm <> 'needs_photo' then bad := bad || E'\n  10: falscher Fehler ' || sqlerrm; end if; end;
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (rep_r, b, 'ohne_foto', 'tuete');
    bad := bad || E'\n  10b: ohne Foto abgehakt trotz Ergänzungsfoto';
  exception when others then if sqlerrm <> 'needs_photo' then bad := bad || E'\n  10b: falscher Fehler ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', jwt_b, true);
  if flag_fake(rep_r) <> 'noted' or (select status from reports where id = rep_r) <> 'open' then
    bad := bad || E'\n  10c: ein Fake-Hinweis blendet Meldung mit Ergänzungsfoto aus';
  end if;
  perform set_config('request.jwt.claims', '', true);
  -- … und Abhaken geht mit nur einem Nachher-Foto (Ergänzungsfoto = Vorher)
  insert into cleanups (report_id, user_id, kind, disposal, after_photo_path)
  values (rep_r, b, 'nachher', 'tuete', kb || '/nachher.jpg') returning id into x;
  if (select before_photo_path from cleanups where id = x) is distinct from ka || '/ergaenzung_1.jpg'
     or (select status from reports where id = rep_r) <> 'cleaned' then
    bad := bad || E'\n  10d: Abhaken mit Nachher-Foto nach Ergänzungsfoto';
  end if;

  if bad <> '' then
    raise exception 'ergaenzungen_fake test failed:%', bad;
  end if;
  raise notice 'ergaenzungen_fake test ok';
end;
$$;

rollback;

select 'ergaenzungen_fake test ok' as ergebnis;
