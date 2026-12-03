-- Clean Veedel – Tests für Speicherfristen (Migration 20261203_10_sauber_7_tage)
-- Ausführen nach der Migration _10 im SQL Editor (als postgres). Legt Testkonten, Testmeldungen und
-- Test-Fotoeinträge an und nimmt am Ende ALLES wieder zurück (rollback), auch die Wirkung von
-- purge_old_data() auf echte Daten.
-- Ergebnis: Zeile 'speicherfristen test ok' oder Abbruch mit 'speicherfristen test failed: …'.
begin;

do $$
declare
  u1 uuid := gen_random_uuid();   -- räumt mit Fotos auf (Punkt)
  u2 uuid := gen_random_uuid();   -- räumt ohne Foto auf, legt Depots an
  k1 text;
  f8 uuid; c6 uuid; c8 uuid; dep uuid; dep_alt uuid; dep_uralt uuid; offen uuid; offen_alt uuid; msg uuid;
  s0 json; s1 json; p0 json; p1 json;
  rank0 bigint; rank1 bigint;
  bad text := '';
  -- abgelegener Testort in Köln (Dünnwald), je ca. 150 m auseinander (Duplikatsperre 25 m)
  lat0 double precision := 51.0050; lng0 double precision := 7.0300;
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  values (u1, 'test-frist1-' || u1 || '@example.invalid', '{"display_name":"Testfrist Eins"}', 'authenticated', 'authenticated'),
         (u2, 'test-frist2-' || u2 || '@example.invalid', '{"display_name":"Testfrist Zwei"}', 'authenticated', 'authenticated');
  select photo_key::text into k1 from profiles where id = u1;
  insert into storage.objects (bucket_id, name, owner_id) values
    ('photos', k1 || '/frist_vorher.jpg', u1::text),
    ('photos', k1 || '/frist_nachher.jpg', u1::text);

  -- Meldungen ohne Konto
  insert into reports (lat, lng, category, description) values (lat0,          lng0, 'kleinmuell', 'mit Fotos')  returning id into f8;
  insert into reports (lat, lng, category, description) values (lat0 + 0.0015, lng0, 'kleinmuell', 'sechs Tage') returning id into c6;
  insert into reports (lat, lng, category, description) values (lat0 + 0.0030, lng0, 'kleinmuell', 'acht Tage')  returning id into c8;
  insert into reports (lat, lng, category, description) values (lat0 + 0.0045, lng0, 'kleinmuell', 'Depot neu')  returning id into dep;
  insert into reports (lat, lng, category, description) values (lat0 + 0.0060, lng0, 'kleinmuell', 'Depot 40 T') returning id into dep_alt;
  insert into reports (lat, lng, category, description) values (lat0 + 0.0075, lng0, 'kleinmuell', 'Depot 13 M') returning id into dep_uralt;
  insert into reports (lat, lng, category, description) values (lat0 + 0.0090, lng0, 'kleinmuell', 'offen')      returning id into offen;
  insert into reports (lat, lng, category, description) values (lat0 + 0.0105, lng0, 'kleinmuell', 'offen alt')  returning id into offen_alt;
  update reports set created_at = now() - interval '13 months' where id = offen_alt;
  -- Meldung ohne Konto bringt erst nach 12 Stunden einen Punkt: älter machen
  update reports set created_at = now() - interval '2 days' where id = f8;

  -- u1: mit Fotos (Punkt, zählt für Rangliste und „aktiv“)
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (f8, u1, 'fotos', 'muellsack', k1 || '/frist_vorher.jpg', k1 || '/frist_nachher.jpg');
  -- u2: ohne Foto, zwei davon als Depot
  insert into cleanups (report_id, user_id, kind, disposal) values (c6, u2, 'ohne_foto', 'tuete');
  insert into cleanups (report_id, user_id, kind, disposal) values (c8, u2, 'ohne_foto', 'tuete');
  insert into cleanups (report_id, user_id, kind, disposal) values (dep, u2, 'ohne_foto', 'depot');
  insert into cleanups (report_id, user_id, kind, disposal) values (dep_alt, u2, 'ohne_foto', 'depot');
  insert into cleanups (report_id, user_id, kind, disposal) values (dep_uralt, u2, 'ohne_foto', 'depot');
  update cleanups set note = 'Notiz' where report_id in (c8, dep_uralt);

  -- Zeit zurückdrehen
  update reports set cleaned_at = now() - interval '8 days' where id in (f8, c8);
  update reports set cleaned_at = now() - interval '6 days' where id = c6;
  update cleanups set created_at = now() - interval '40 days' where report_id = dep_alt;
  update cleanups set created_at = now() - interval '13 months' where report_id = dep_uralt;
  insert into messages (email, body, created_at) values ('test@example.invalid', 'alt', now() - interval '13 months') returning id into msg;

  s0 := get_stats();
  select coalesce(sum(ecken), 0) into rank0 from veedel_ranking();
  perform set_config('request.jwt.claims', json_build_object('sub', u1, 'role', 'authenticated')::text, true);
  p0 := my_profile();
  if (p0->>'punkte')::int <> 1 then bad := bad || E'\n  0: Vorbedingung: u1 hat ' || (p0->>'punkte') || ' statt 1 Punkt'; end if;

  perform purge_old_data();

  -- 1. 6 Tage: bleibt grün mit Text
  if (select status from reports where id = c6) <> 'cleaned' then bad := bad || E'\n  1: nach 6 Tagen schon archiviert'; end if;
  if (select description from reports where id = c6) is null then bad := bad || E'\n  1: Text nach 6 Tagen gelöscht'; end if;

  -- 2. 8 Tage: archiviert, Texte weg, Beseitigungen bleiben
  if (select status from reports where id = c8) <> 'archived' then bad := bad || E'\n  2: nach 8 Tagen nicht archiviert'; end if;
  if (select status from reports where id = f8) <> 'archived' then bad := bad || E'\n  2: Foto-Meldung nach 8 Tagen nicht archiviert'; end if;
  if (select description from reports where id = c8) is not null then bad := bad || E'\n  2: Text nach 8 Tagen noch da'; end if;
  if (select note from cleanups where report_id = c8) is not null then bad := bad || E'\n  2: Notiz nach 8 Tagen noch da'; end if;
  if (select count(*) from cleanups where report_id in (c8, f8)) <> 2 then bad := bad || E'\n  2: Beseitigung gelöscht'; end if;

  -- 3. Depots bleiben Depots, auch nach 40 Tagen
  if (select status from reports where id = dep) <> 'depot' then bad := bad || E'\n  3: neues Depot geändert'; end if;
  if (select status from reports where id = dep_alt) <> 'depot' then bad := bad || E'\n  3: Depot nach 40 Tagen automatisch erledigt'; end if;

  -- 4. Depot nach 13 Monaten: archiviert, Text weg, Beseitigung bleibt
  if (select status from reports where id = dep_uralt) <> 'archived' then bad := bad || E'\n  4: Depot nach 13 Monaten nicht archiviert'; end if;
  if (select description from reports where id = dep_uralt) is not null then bad := bad || E'\n  4: Depot-Text nach 13 Monaten noch da'; end if;
  if (select note from cleanups where report_id = dep_uralt) is not null then bad := bad || E'\n  4: Depot-Notiz nach 13 Monaten noch da'; end if;
  if not exists (select 1 from cleanups where report_id = dep_uralt) then bad := bad || E'\n  4: Depot-Beseitigung gelöscht'; end if;

  -- 5. Offen bleibt offen; offen nach 13 Monaten und alte Nachricht: gelöscht
  if (select status from reports where id = offen) <> 'open' then bad := bad || E'\n  5: offene Meldung geändert'; end if;
  if exists (select 1 from reports where id = offen_alt) then bad := bad || E'\n  5: offene Meldung nach 13 Monaten nicht gelöscht'; end if;
  if exists (select 1 from messages where id = msg) then bad := bad || E'\n  5: Nachricht nach 13 Monaten nicht gelöscht'; end if;

  -- 6. Zahlen schrumpfen nicht durch das Archivieren (Punkte, Rangliste, aktiv, Ecken)
  p1 := my_profile();
  perform set_config('request.jwt.claims', '', true);
  if (p1->>'punkte')::int <> (p0->>'punkte')::int then bad := bad || E'\n  6: Punkte ' || (p0->>'punkte') || ' -> ' || (p1->>'punkte'); end if;
  if (p1->>'ecken')::int <> (p0->>'ecken')::int then bad := bad || E'\n  6: Ecken im Profil ' || (p0->>'ecken') || ' -> ' || (p1->>'ecken'); end if;
  s1 := get_stats();
  if (s1->>'cleaned')::int <> (s0->>'cleaned')::int then bad := bad || E'\n  6: cleaned ' || (s0->>'cleaned') || ' -> ' || (s1->>'cleaned'); end if;
  if (s1->>'clean_week')::int <> (s0->>'clean_week')::int then bad := bad || E'\n  6: clean_week ' || (s0->>'clean_week') || ' -> ' || (s1->>'clean_week'); end if;
  if (s1->>'active')::int <> (s0->>'active')::int then bad := bad || E'\n  6: active ' || (s0->>'active') || ' -> ' || (s1->>'active'); end if;
  select coalesce(sum(ecken), 0) into rank1 from veedel_ranking();
  if rank1 <> rank0 then bad := bad || E'\n  6: Rangliste ' || rank0 || ' -> ' || rank1; end if;

  -- 7. Depot abholen: wird grün, nach 7 Tagen archiviert
  update reports set status = 'cleaned', cleaned_at = now() - interval '8 days' where id = dep_alt;
  perform purge_old_data();
  if (select status from reports where id = dep_alt) <> 'archived' then bad := bad || E'\n  7: abgeholtes Depot nach 8 Tagen nicht archiviert'; end if;

  -- 8. Niemand außer postgres darf die Funktion aufrufen
  if has_function_privilege('anon', 'public.purge_old_data()', 'execute')
     or has_function_privilege('authenticated', 'public.purge_old_data()', 'execute') then
    bad := bad || E'\n  8: anon/authenticated dürfen purge_old_data() aufrufen';
  end if;

  if bad <> '' then
    raise exception 'speicherfristen test failed: %', bad;
  end if;
end;
$$;

select 'speicherfristen test ok' as ergebnis;
rollback;
