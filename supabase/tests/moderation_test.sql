-- Clean Veedel – Tests für Rollen, Moderation, Prüfliste, Protokoll (Migration 20261218_19)
-- Ausführen nach der Migration im SQL Editor (als postgres). Legt Testkonten, Testmeldungen, Test-Fotoeinträge und eine
-- Team-Route an und nimmt am Ende ALLES wieder zurück (rollback).
-- Ergebnis: Zeile 'moderation test ok' oder Abbruch mit 'moderation test failed: …'.
begin;

-- SQL als angemeldetes Konto über die API-Rolle ausführen: 'ok', 'denied' (keine Rechte) oder der Fehlertext.
-- p_age: Alter der Anmeldung in Sekunden, p_method: Art der Anmeldung (Claim „amr“)
create function pg_temp.api(p_user uuid, q text, p_age int default 60, p_method text default 'password', p_role text default 'authenticated')
returns text language plpgsql as $$
begin
  perform set_config('request.jwt.claims', case when p_user is null then '' else json_build_object('sub', p_user, 'role', p_role,
    'amr', json_build_array(json_build_object('method', p_method, 'timestamp', floor(extract(epoch from now()))::bigint - p_age)))::text end, true);
  begin
    execute format('set local role %I', p_role);
    execute q;
    reset role;
  exception
    when insufficient_privilege then return 'denied';
    when others then return sqlerrm;
  end;
  return 'ok';
end;
$$;
create function pg_temp.points(p_user uuid) returns int language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  return (my_profile()->>'punkte')::int;
end;
$$;
-- Erwartung prüfen, Abweichungen sammeln
create temp table bad (t text);
create function pg_temp.want(p_name text, p_ist text, p_soll text) returns void language sql as $$
  insert into bad select p_name || ': ' || coalesce(p_ist, 'null') || ' statt ' || coalesce(p_soll, 'null')
  where p_ist is distinct from p_soll;
$$;

do $$
declare
  ad uuid := gen_random_uuid();   -- Admin
  mo uuid := gen_random_uuid();   -- Moderator
  m2 uuid := gen_random_uuid();   -- wird im Test ernannt
  n  uuid := gen_random_uuid();   -- normales Konto, meldet
  h  uuid := gen_random_uuid();   -- räumt auf
  v1 uuid := gen_random_uuid();
  v2 uuid := gen_random_uuid();
  kh text; kn text; k1 text; k2 text; kmo text;
  r1 uuid; r2 uuid; r3 uuid; r4 uuid; r5 uuid; r6 uuid; r7 uuid; r8 uuid; r9 uuid;
  x uuid; st text; f text; i int; p0 int; p1 int; n0 int; tok text; rid uuid; route json; j json; jb jsonb;
  lat0 double precision := 50.9480; lng0 double precision := 6.9200;
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select u, 'test-mod-' || u || '@example.invalid', '{"display_name":"Testmod"}', 'authenticated', 'authenticated'
  from unnest(array[ad, mo, m2, n, h, v1, v2]) u;
  insert into staff_roles (user_id, role) values (ad, 'admin'), (mo, 'moderator');
  select photo_key::text into kh from profiles where id = h;
  select photo_key::text into kn from profiles where id = n;
  select photo_key::text into k1 from profiles where id = v1;
  select photo_key::text into k2 from profiles where id = v2;
  select photo_key::text into kmo from profiles where id = mo;
  insert into storage.objects (bucket_id, name, owner_id)
  select 'photos', k || '/' || d || '.jpg', u::text
  from (values (kh, h), (kn, n), (k1, v1), (k2, v2), (kmo, mo)) a (k, u), generate_series(1, 9) d;

  insert into reports (lat, lng, categories, description, reporter_id) values (lat0, lng0, array['plastik'], 'Testtext eins', n) returning id into r1;
  insert into reports (lat, lng, categories, reporter_id, photo_path) values (lat0 + .001, lng0, array['glas'], n, kn || '/1.jpg') returning id into r2;
  insert into reports (lat, lng, categories, reporter_id) values (lat0 + .002, lng0, array['papier'], mo) returning id into r3;   -- vom Moderator

  -- ================= 4. Normales Konto, ohne Konto, service_role =================
  foreach f in array array[
    format('select mod_hide(%L, ''test'')', r1), format('select mod_unhide(%L, ''test'')', r1),
    format('select mod_edit(%L, ''test'', array[''glas''], null, 50.948, 6.92)', r1),
    format('select mod_reset(%L, ''test'')', r1), format('select mod_restore(%L, ''test'')', r1), format('select mod_dismiss(%L, ''test'')', r1),
    format('select mod_info(%L)', r1), 'select mod_queue()', 'select mod_log()', format('select mod_delete_preview(%L)', r1),
    'select staff_list()', 'select staff_find(''a@b.de'')', format('select staff_add(%L)', n), format('select staff_remove(%L)', mo),
    'select admin_set_community_reset(false)'] loop
    perform pg_temp.want('normales Konto ' || f, pg_temp.api(n, f), 'forbidden');
    perform pg_temp.want('anon ' || f, pg_temp.api(null, f, 60, 'password', 'anon'), 'denied');
  end loop;
  -- Interne Funktionen und Tabellen: für niemanden über die API, Edge-Function-Teile nur für service_role
  foreach f in array array[
    format('select mod_photo_check(%L, %L, ''x'', ''test'')', ad, r1), format('select mod_photo_done(%L, %L, ''x'', ''test'')', ad, r1),
    format('select mod_delete_check(%L, %L, ''test'')', ad, r1), format('select mod_delete_done(%L, %L, ''test'')', ad, r1),
    'select is_admin()', 'select is_staff()', 'select staff_guard()', 'select login_is_fresh()', format('select mod_role(%L)', ad),
    format('select mod_begin(%L, %L, ''test'')', ad, r1), format('select mod_report_photos(%L)', r1), format('select mod_is_own(%L, %L)', n, r1),
    format('select mod_write(%L, ''admin'', ''hide'', %L, ''test'', null, null)', ad, r1), format('select mod_delete_counts(%L)', r1),
    'select cleanup_demote(gen_random_uuid())', format('select restore_demotion(%L)', r1), format('select restore_report(%L)', r1),
    'select * from staff_roles', 'select * from moderation_log', 'select * from report_hidden', 'select * from app_settings',
    format('insert into staff_roles (user_id, role) values (%L, ''admin'')', n), 'update staff_roles set role = ''admin''', 'delete from staff_roles',
    'delete from moderation_log', 'update moderation_log set reason = null', 'update app_settings set value = false',
    'insert into moderation_log (actor_role, action) values (''admin'', ''hide'')'] loop
    perform pg_temp.want('normal intern ' || f, pg_temp.api(n, f), 'denied');
    perform pg_temp.want('moderator intern ' || f, pg_temp.api(mo, f), 'denied');
    perform pg_temp.want('admin intern ' || f, pg_temp.api(ad, f), 'denied');
    perform pg_temp.want('anon intern ' || f, pg_temp.api(null, f, 60, 'password', 'anon'), 'denied');
  end loop;
  foreach f in array array['select * from staff_roles', 'delete from moderation_log', 'update moderation_log set reason = null',
                           format('insert into staff_roles (user_id, role) values (%L, ''admin'')', n)] loop
    perform pg_temp.want('service_role ' || f, pg_temp.api(null, f, 60, 'password', 'service_role'), 'denied');
  end loop;
  perform pg_temp.want('Rolle normal', (select coalesce(my_staff_role(), '-') from (select pg_temp.api(n, 'select 1')) q), '-');

  -- ================= 5. + 6. Moderator =================
  foreach f in array array['select staff_list()', 'select staff_find(''a@b.de'')', format('select staff_add(%L)', mo), format('select staff_add(%L)', n),
    format('select staff_remove(%L)', ad), format('select mod_delete_preview(%L)', r1), 'select admin_set_community_reset(false)'] loop
    perform pg_temp.want('moderator ' || f, pg_temp.api(mo, f), 'forbidden');
  end loop;
  perform pg_temp.want('kein Eintrag bisher', (select count(*)::text from moderation_log where actor_id in (ad, mo, n)), '0');
  foreach f in array array[format('select mod_hide(%L, ''test'')', r3), format('select mod_dismiss(%L, ''test'')', r3),
    format('select mod_edit(%L, ''test'', array[''glas''], null, 50.948, 6.92)', r3), format('select mod_reset(%L, ''test'')', r3)] loop
    perform pg_temp.want('eigene Meldung ' || f, pg_temp.api(mo, f), 'own');
  end loop;
  perform pg_temp.want('eigenes Foto', pg_temp.api(null, format('select mod_photo_check(%L, %L, ''x'', ''test'')', mo, r3), 60, 'password', 'service_role'), 'own');
  perform pg_temp.want('Moderator löscht', pg_temp.api(null, format('select mod_delete_check(%L, %L, ''test'')', mo, r1), 60, 'password', 'service_role'), 'forbidden');
  perform pg_temp.want('Moderator löscht 2', pg_temp.api(null, format('select mod_delete_done(%L, %L, ''test'')', mo, r1), 60, 'password', 'service_role'), 'forbidden');
  perform pg_temp.want('Normaler löscht', pg_temp.api(null, format('select mod_delete_done(%L, %L, ''test'')', n, r1), 60, 'password', 'service_role'), 'forbidden');
  perform pg_temp.want('Grund fehlt', pg_temp.api(mo, format('select mod_hide(%L, null)', r1)), 'reason');
  perform pg_temp.want('Grund unbekannt', pg_temp.api(mo, format('select mod_hide(%L, ''egal'')', r1)), 'reason');
  perform pg_temp.want('Admin darf eigene', pg_temp.api(ad, format('select mod_hide(%L, ''test'')', r3)), 'ok');
  perform pg_temp.want('Admin darf eigene zurück', pg_temp.api(ad, format('select mod_unhide(%L, ''test'')', r3)), 'ok');

  -- ================= 7. Ausblenden und Einblenden für jeden Status =================
  insert into cleanups (report_id, user_id, kind, disposal, after_photo_path) values (r2, h, 'nachher', 'tuete', kh || '/1.jpg');
  perform pg_temp.want('Punkte vorher', pg_temp.points(h)::text, '1');
  insert into reports (lat, lng, categories, reporter_id) values (lat0 + .003, lng0, array['kippen'], v1) returning id into r4;
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (r4, h, 'fotos', 'depot', kh || '/2.jpg', kh || '/3.jpg');
  insert into reports (lat, lng, categories, reporter_id) values (lat0 + .004, lng0, array['kippen'], v1) returning id into r5;
  update reports set status = 'marked', marked_at = now(), mark_count = 1 where id = r5;
  p0 := pg_temp.points(h);
  insert into reservations (report_id, user_id, expires_at) values (r1, v1, now() + interval '2 hours');
  foreach x in array array[r1, r5, r4, r2] loop
    select status::text || coalesce(marked_at::text, '-') || coalesce(cleaned_at::text, '-') into st from reports where id = x;
    select count(*) into n0 from moderation_log;
    perform pg_temp.want('ausblenden', pg_temp.api(mo, format('select mod_hide(%L, ''unangemessen'')', x)), 'ok');
    perform pg_temp.want('ausgeblendet', (select status::text from reports where id = x), 'hidden');
    perform pg_temp.want('noch einmal', pg_temp.api(mo, format('select mod_hide(%L, ''test'')', x)), 'not_visible');
    perform pg_temp.want('Punkte ausgeblendet', pg_temp.points(h)::text, p0::text);
    -- nicht mehr öffentlich: Meldung und Beseitigung samt Fotopfaden
    perform set_config('request.jwt.claims', '', true);
    set local role anon;
    select (select count(*) from reports where id = x) + (select count(id) from cleanups where report_id = x) into i;
    reset role;
    perform pg_temp.want('ausgeblendet noch lesbar', i::text, '0');
    perform pg_temp.want('einblenden', pg_temp.api(mo, format('select mod_unhide(%L, ''geprueft'')', x)), 'ok');
    perform pg_temp.want('Status danach', (select status::text || coalesce(marked_at::text, '-') || coalesce(cleaned_at::text, '-') from reports where id = x), st);
    perform pg_temp.want('noch einmal einblenden', pg_temp.api(mo, format('select mod_unhide(%L, ''test'')', x)), 'not_hidden');
    perform pg_temp.want('je ein Eintrag', ((select count(*) from moderation_log) - n0)::text, '2');
  end loop;
  perform pg_temp.want('Reservierung weg', (select count(*)::text from reservations where report_id = r1), '0');
  perform pg_temp.want('Punkte danach', pg_temp.points(h)::text, p0::text);
  perform set_config('request.jwt.claims', '', true);
  set local role anon;
  select count(id) into i from cleanups where report_id = r2;
  reset role;
  perform pg_temp.want('sichtbare Beseitigung lesbar', i::text, '1');

  -- Doppelt mit Verweis
  perform pg_temp.want('Verweis auf sich', pg_temp.api(mo, format('select mod_hide(%L, ''doppelt'', %L)', r1, r1)), 'duplicate_of');
  perform pg_temp.want('Verweis ohne Grund doppelt', pg_temp.api(mo, format('select mod_hide(%L, ''test'', %L)', r1, r2)), 'duplicate_of');
  perform pg_temp.want('Verweis ins Leere', pg_temp.api(mo, format('select mod_hide(%L, ''doppelt'', gen_random_uuid())', r1)), 'duplicate_of');
  perform pg_temp.want('doppelt', pg_temp.api(mo, format('select mod_hide(%L, ''doppelt'', %L)', r1, r2)), 'ok');
  perform pg_temp.want('doppelt Verweis', (select duplicate_of::text from report_hidden where report_id = r1), r2::text);
  perform pg_temp.api(ad, format('select mod_unhide(%L, ''geprueft'')', r1));

  -- Durch die Community als Fake ausgeblendet: auch ohne Hinweise (Konto gelöscht) wieder einblendbar
  insert into reports (lat, lng, categories, reporter_id) values (lat0 + .005, lng0, array['kippen'], v1) returning id into r6;
  insert into cleanups (report_id, user_id, kind) values (r6, v2, 'fake');
  perform pg_temp.want('Fake ausgeblendet', (select status::text from reports where id = r6), 'hidden');
  perform pg_temp.want('Fake einblenden', pg_temp.api(mo, format('select mod_unhide(%L, ''geprueft'')', r6)), 'ok');
  perform pg_temp.want('Fake wieder offen', (select status::text from reports where id = r6), 'open');
  update reports set status = 'hidden' where id = r6;
  perform pg_temp.want('ohne Hinweise einblenden', pg_temp.api(mo, format('select mod_unhide(%L, ''geprueft'')', r6)), 'ok');
  perform pg_temp.want('ohne Hinweise offen', (select status::text from reports where id = r6), 'open');

  -- ================= 8. Bearbeiten =================
  perform pg_temp.want('außerhalb', pg_temp.api(mo, format('select mod_edit(%L, ''ort'', array[''plastik''], null, 50.70, 7.10)', r1)), 'outside');
  -- im Rechteck, aber außerhalb der Stadtgrenze (Pulheim)
  perform pg_temp.want('Pulheim', pg_temp.api(mo, format('select mod_edit(%L, ''ort'', array[''plastik''], null, 51.0, 6.79)', r1)), 'outside');
  perform pg_temp.want('ohne Kategorie', pg_temp.api(mo, format('select mod_edit(%L, ''ort'', ''{}'', null, 50.948, 6.92)', r1)), 'category');
  perform pg_temp.want('Kategorie unbekannt', pg_temp.api(mo, format('select mod_edit(%L, ''ort'', array[''quatsch''], null, 50.948, 6.92)', r1)), 'category');
  perform pg_temp.want('Wortfilter', pg_temp.api(mo, format('select mod_edit(%L, ''ort'', array[''plastik''], %L, 50.948, 6.92)', r1,
    (select term from blocked_words where not whole_word order by length(term) desc limit 1))), 'wording');
  perform pg_temp.want('nichts geändert', pg_temp.api(mo, format('select mod_edit(%L, ''ort'', array[''plastik''], ''Testtext eins'', %s, %s)', r1, lat0, lng0)), 'unchanged');
  perform pg_temp.want('bearbeiten', pg_temp.api(mo, format('select mod_edit(%L, ''ort'', array[''lebensgefahr'', ''glas''], ''Neuer Text'', 50.9413, 6.9583)', r1)), 'ok');
  perform pg_temp.want('bearbeitet', (select concat_ws('|', category, array_to_string(categories, ','), danger, deadly, description, stadtteil) from reports where id = r1),
    'glas|glas,lebensgefahr|t|t|Neuer Text|' || stadtteil_at(50.9413, 6.9583));
  perform pg_temp.want('alter Stand im Protokoll', (select before->>'description' || '|' || (before->>'stadtteil') || '|' || (before->>'lat')
    from moderation_log where report_id = r1 and action = 'edit'), 'Testtext eins|' || stadtteil_at(lat0, lng0) || '|' || lat0);
  perform pg_temp.want('Gefahr weg', pg_temp.api(mo, format('select mod_edit(%L, ''ort'', array[''glas''], null, 50.9413, 6.9583)', r1)), 'ok');
  perform pg_temp.want('Gefahr berechnet', (select danger::text || deadly from reports where id = r1), 'falsefalse');
  insert into report_additions (report_id, user_id, categories) values (r1, v1, array['scherben']);
  perform pg_temp.api(mo, format('select mod_edit(%L, ''ort'', array[''plastik''], null, 50.9413, 6.9583)', r1));
  perform pg_temp.want('Gefahr aus Ergänzung bleibt', (select danger::text || deadly from reports where id = r1), 'truefalse');

  -- ================= 9. Zurücksetzen / Wiederherstellen, auch Depot und Team-Route =================
  perform pg_temp.want('offen zurücksetzen', pg_temp.api(mo, format('select mod_reset(%L, ''test'')', r1)), 'not_clean');
  foreach x in array array[r2, r4] loop
    select status::text into st from reports where id = x;
    p0 := pg_temp.points(h);
    perform pg_temp.want('zurücksetzen', pg_temp.api(mo, format('select mod_reset(%L, ''fake'')', x)), 'ok');
    perform pg_temp.want('offen nach Zurücksetzen', (select status::text from reports where id = x), 'open');
    perform pg_temp.want('Punkt weg', pg_temp.points(h)::text, (p0 - 1)::text);
    perform pg_temp.want('wiederherstellen', pg_temp.api(ad, format('select mod_restore(%L, ''geprueft'')', x)), 'ok');
    perform pg_temp.want('Status nach Wiederherstellen', (select status::text from reports where id = x), st);
    perform pg_temp.want('Punkt wieder da', pg_temp.points(h)::text, p0::text);
    perform pg_temp.want('zweimal', pg_temp.api(ad, format('select mod_restore(%L, ''geprueft'')', x)), 'not_open');
  end loop;

  insert into reports (lat, lng, categories, reporter_id) values (lat0 + .006, lng0, array['kippen'], n) returning id into r7;
  perform set_config('request.jwt.claims', json_build_object('sub', v1, 'role', 'authenticated')::text, true);
  route := create_team_route(array[r7]);
  tok := route->>'token'; rid := (route->>'route_id')::uuid;
  perform set_config('request.jwt.claims', json_build_object('sub', mo, 'role', 'authenticated')::text, true);
  perform join_team_route(tok);                                  -- der Moderator läuft mit
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (r7, v1, 'fotos', 'tuete', k1 || '/1.jpg', k1 || '/2.jpg');
  perform set_config('request.jwt.claims', json_build_object('sub', v1, 'role', 'authenticated')::text, true);
  perform finish_team_route(rid);
  p0 := pg_temp.points(v1);
  perform pg_temp.want('Teilnahme ist eigene', pg_temp.api(mo, format('select mod_reset(%L, ''test'')', r7)), 'own');
  perform pg_temp.want('Teilnahme ist eigene 2', pg_temp.api(mo, format('select mod_hide(%L, ''test'')', r7)), 'own');
  perform pg_temp.want('Team zurücksetzen', pg_temp.api(ad, format('select mod_reset(%L, ''test'')', r7)), 'ok');
  perform pg_temp.want('Team Punkt weg', pg_temp.points(v1)::text, (p0 - 1)::text);
  perform pg_temp.want('Team wiederherstellen', pg_temp.api(ad, format('select mod_restore(%L, ''geprueft'')', r7)), 'ok');
  perform pg_temp.want('Team Punkt da', pg_temp.points(v1)::text, p0::text);

  -- ================= Schalter: Community-Zurücksetzen =================
  perform pg_temp.want('Schalter aus', pg_temp.api(ad, 'select admin_set_community_reset(false)'), 'ok');
  perform pg_temp.want('Schalter unverändert', pg_temp.api(ad, 'select admin_set_community_reset(false)'), 'unchanged');
  perform pg_temp.want('Hinweis 1', pg_temp.api(v1, format('select dispute_cleanup(%L, %L, ''liegt noch da'')', r2, k1 || '/3.jpg')), 'ok');
  perform pg_temp.want('Hinweis 2', pg_temp.api(v2, format('select dispute_cleanup(%L, %L)', r2, k2 || '/3.jpg')), 'ok');
  perform pg_temp.want('bleibt grün', (select status::text from reports where id = r2), 'cleaned');

  -- ================= Prüfliste =================
  insert into flags (report_id, user_id, reason) values (r5, v2, 'fake');
  perform pg_temp.api(mo, format('select mod_hide(%L, ''test'')', r1));
  perform set_config('request.jwt.claims', json_build_object('sub', mo, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select mod_queue() into j;
  reset role;
  perform pg_temp.want('Liste', (select string_agg((e->>'art') || (e->>'hinweise'), ',' order by e->>'art') from json_array_elements(j) e
    where (e->>'id')::uuid in (r1, r2, r5)), 'dispute2,fake1,hidden0');
  perform pg_temp.want('Liste Grund', (select e->>'reason' from json_array_elements(j) e where (e->>'id')::uuid = r1), 'test');
  perform pg_temp.want('Liste Fotos', (select json_array_length(e->'photos')::text from json_array_elements(j) e where (e->>'id')::uuid = r2), '4');
  perform pg_temp.want('keine Konten in der Liste', (j::text like '%' || n || '%' or j::text like '%' || h || '%')::text, 'false');
  perform pg_temp.want('verwerfen grün', pg_temp.api(mo, format('select mod_dismiss(%L, ''geprueft'')', r2)), 'ok');
  perform pg_temp.want('verwerfen offen', pg_temp.api(mo, format('select mod_dismiss(%L, ''geprueft'')', r5)), 'ok');
  perform pg_temp.want('nichts zu verwerfen', pg_temp.api(mo, format('select mod_dismiss(%L, ''geprueft'')', r5)), 'nothing');
  perform set_config('request.jwt.claims', json_build_object('sub', mo, 'role', 'authenticated')::text, true);
  perform pg_temp.want('Liste danach', (select count(*)::text from json_array_elements(mod_queue()) e where (e->>'id')::uuid in (r2, r5)), '0');
  -- Schalter wieder an: zwei Konten setzen zurück
  perform pg_temp.want('Schalter an', pg_temp.api(ad, 'select admin_set_community_reset(true)'), 'ok');
  perform pg_temp.api(v1, format('select dispute_cleanup(%L, %L)', r2, k1 || '/4.jpg'));
  perform pg_temp.api(v2, format('select dispute_cleanup(%L, %L)', r2, k2 || '/4.jpg'));
  perform pg_temp.want('Community setzt zurück', (select status::text from reports where id = r2), 'open');
  perform pg_temp.api(ad, format('select mod_restore(%L, ''geprueft'')', r2));

  -- ================= 10. Foto entfernen (Teil der Datenbank) =================
  p0 := pg_temp.points(h);
  perform pg_temp.want('fremdes Foto', pg_temp.api(null, format('select mod_photo_check(%L, %L, %L, ''person'')', mo, r2, kh || '/9.jpg'), 60, 'password', 'service_role'), 'photo');
  perform pg_temp.want('Foto prüfen', pg_temp.api(null, format('select mod_photo_check(%L, %L, %L, ''person'')', mo, r2, kn || '/1.jpg'), 60, 'password', 'service_role'), 'ok');
  perform pg_temp.want('Meldefoto = Vorher', pg_temp.api(null, format('select mod_photo_done(%L, %L, %L, ''person'')', mo, r2, kn || '/1.jpg'), 60, 'password', 'service_role'), 'ok');
  perform pg_temp.want('Nachher', pg_temp.api(null, format('select mod_photo_done(%L, %L, %L, ''person'')', mo, r2, kh || '/1.jpg'), 60, 'password', 'service_role'), 'ok');
  perform pg_temp.want('Verweise weg', (select cardinality(mod_report_photos(r2))::text), '0');
  perform pg_temp.want('Punkte nach Foto', pg_temp.points(h)::text, p0::text);
  perform pg_temp.want('keine Fotopfade im Protokoll', (select count(*)::text from moderation_log where concat(before, after) like '%.jpg%'), '0');

  -- ================= 11. Frische Anmeldung, Ernennen =================
  f := format('select staff_add(%L)', m2);
  perform pg_temp.want('16 Minuten alt', pg_temp.api(ad, f, 960), 'reauth');
  perform pg_temp.want('totp zählt nicht', pg_temp.api(ad, f, 10, 'totp'), 'reauth');
  perform pg_temp.want('suchen alt', pg_temp.api(ad, 'select staff_find(''x@y.de'')', 960), 'reauth');
  perform pg_temp.want('entfernen alt', pg_temp.api(ad, format('select staff_remove(%L)', mo), 960), 'reauth');
  perform pg_temp.want('suchen', pg_temp.api(ad, format('select staff_find(%L)', upper('test-mod-' || m2 || '@example.invalid'))), 'ok');
  perform pg_temp.want('suchen unbekannt', pg_temp.api(ad, 'select staff_find(''gibtsnicht@example.invalid'')'), 'not_found');
  perform pg_temp.want('ernennen', pg_temp.api(ad, f), 'ok');
  perform pg_temp.want('zweimal ernennen', pg_temp.api(ad, f), 'already');
  perform pg_temp.want('m2 darf', pg_temp.api(m2, 'select mod_queue()'), 'ok');
  -- 13. Entzogene Rolle wirkt sofort, mit demselben Zugangsschlüssel
  perform pg_temp.want('entziehen', pg_temp.api(ad, format('select staff_remove(%L)', m2)), 'ok');
  perform pg_temp.want('m2 darf nicht mehr', pg_temp.api(m2, 'select mod_queue()'), 'forbidden');
  perform pg_temp.want('Admin entfernt sich', pg_temp.api(ad, format('select staff_remove(%L)', ad)), 'admin');

  -- ================= 12. Protokoll: wer sieht was =================
  perform set_config('request.jwt.claims', json_build_object('sub', mo, 'role', 'authenticated')::text, true);
  perform pg_temp.want('Moderator sieht nur eigene', (select count(*)::text from json_array_elements(mod_log()) e
    where not exists (select 1 from moderation_log l where l.id = (e->>'id')::bigint and l.actor_id = mo)), '0');
  perform set_config('request.jwt.claims', json_build_object('sub', ad, 'role', 'authenticated')::text, true);
  perform pg_temp.want('Admin sieht alle', (json_array_length(mod_log()) = least(50, (select count(*) from moderation_log)))::text, 'true');
  -- doppelt (1) und zwei Zurücksetzungen (r2, r4) des Moderators hat der Admin aufgehoben
  perform pg_temp.want('Auswertung', (select e->>'undone' from json_array_elements(staff_list()->'staff') e where (e->>'user_id')::uuid = mo), '3');

  -- ================= Endgültig löschen =================
  perform set_config('request.jwt.claims', json_build_object('sub', ad, 'role', 'authenticated')::text, true);
  jb := mod_delete_preview(r7);
  perform pg_temp.want('Vorschau Team', (jb->>'cleanups') || '/' || (jb->>'points') || '/' || (jb->>'photos'), '1/1/2');
  p0 := pg_temp.points(v1);
  perform pg_temp.want('löschen Team', pg_temp.api(null, format('select mod_delete_done(%L, %L, ''test'')', ad, r7), 60, 'password', 'service_role'), 'ok');
  perform pg_temp.want('Team Punkt weg', pg_temp.points(v1)::text, (p0 - 1)::text);
  perform pg_temp.want('löschen', pg_temp.api(null, format('select mod_delete_done(%L, %L, ''test'')', ad, r1), 60, 'password', 'service_role'), 'ok');
  perform pg_temp.want('weg', (select count(*)::text from reports where id in (r1, r7)), '0');
  perform pg_temp.want('Protokoll bleibt ohne Inhalte', (select (count(*) > 1)::text || count(*) filter (where action <> 'delete' and (before is not null or after is not null))
    from moderation_log where report_id = r1), 'true0');

  -- ================= Speicherfristen =================
  perform pg_temp.api(mo, format('select mod_edit(%L, ''sonstiges'', array[''glas''], ''Text'', %s, %s)', r2, lat0 + .001, lng0));
  update reports set cleaned_at = now() - interval '8 days' where id = r2;
  insert into moderation_log (created_at, actor_role, action) values (now() - interval '13 months', 'admin', 'setting');
  perform purge_old_data();
  perform pg_temp.want('archiviert', (select status::text from reports where id = r2), 'archived');
  perform pg_temp.want('Text im Protokoll weg', (select count(*)::text from moderation_log where report_id = r2 and (before ? 'description' or after ? 'description')), '0');
  perform pg_temp.want('altes Protokoll weg', (select count(*)::text from moderation_log where created_at < now() - interval '12 months'), '0');

  -- Konto eines Moderators gelöscht: Rolle weg, Einträge bleiben ohne Konto
  select count(*) into n0 from moderation_log;
  delete from auth.users where id = mo;
  perform pg_temp.want('Einträge bleiben', (select count(*)::text from moderation_log), n0::text);
  perform pg_temp.want('ohne Konto', (select count(*)::text from moderation_log where actor_id = mo), '0');

  -- ================= Funde der unabhängigen Prüfung (18.12.2026) =================
  insert into staff_roles (user_id, role) values (m2, 'moderator');
  -- Verworfene Fake-Hinweise zählen nicht weiter: ein einzelnes Konto blendet nie aus
  select id into x from reports where status = 'open' and reporter_id is distinct from v1 and reporter_id is distinct from m2
    and not exists (select 1 from reservations v where v.report_id = reports.id)
    and not exists (select 1 from flags f where f.report_id = reports.id)
    and not exists (select 1 from cleanups c where c.report_id = reports.id) limit 1;
  if x is null then
    insert into reports (lat, lng, categories) values (lat0 + .004, lng0, array['plastik']) returning id into x;
  end if;
  update reports set photo_path = coalesce(photo_path, 'test/flag.jpg') where id = x;
  delete from flags where user_id = v1;
  for i in 1..4 loop
    perform pg_temp.want('Fake-Hinweis ' || i, pg_temp.api(v1, format('select flag_fake(%L)', x)), 'ok');
    perform pg_temp.want('bleibt offen ' || i, (select status::text from reports where id = x), 'open');
    perform pg_temp.want('verwerfen ' || i, pg_temp.api(m2, format('select mod_dismiss(%L, ''geprueft'')', x)), 'ok');
  end loop;
  -- Ort korrigiert: die Abhakung zählt für das neue Veedel, außer es ist das eigene Veedel der Person
  select c.report_id into x from cleanups c join reports r on r.id = c.report_id
  where c.counts and c.demoted_at is null and r.status = 'archived' limit 1;
  update reports set status = 'cleaned', cleaned_at = now() where id = x;
  update cleanups c set stadtteil = r.stadtteil from reports r where r.id = x and c.report_id = x;
  perform pg_temp.want('Ort ändern', pg_temp.api(ad, format('select mod_edit(%L, ''ort'', array[''glas''], null, 50.9400, 6.9900)', x)), 'ok');
  perform pg_temp.want('Veedel ist neu', (select (stadtteil <> stadtteil_at(lat0, lng0))::text from reports where id = x), 'true');
  perform pg_temp.want('Abhakung zieht mit', (select (c.stadtteil = r.stadtteil)::text from cleanups c join reports r on r.id = c.report_id
    where r.id = x and c.demoted_at is null), 'true');
  update profiles p set stadtteil = c.stadtteil from cleanups c where c.report_id = x and c.demoted_at is null and p.id = c.user_id;
  perform pg_temp.want('Ort zurück', pg_temp.api(ad, format('select mod_edit(%L, ''ort'', array[''glas''], null, %s, %s)', x, lat0, lng0)), 'ok');
  perform pg_temp.want('eigenes Veedel bleibt', (select (c.stadtteil <> r.stadtteil)::text from cleanups c join reports r on r.id = c.report_id
    where r.id = x and c.demoted_at is null), 'true');
  update reports set status = 'archived' where id = x;
  -- Ausgeblendete Stelle mit gezählter Abhakung: nach 12 Monaten archiviert, Abhakung trotzdem nicht öffentlich
  select c.report_id into x from cleanups c join reports r on r.id = c.report_id
  where c.counts and c.demoted_at is null and r.status = 'archived' limit 1;
  perform pg_temp.want('archivierte Stelle mit Abhakung da', (x is not null)::text, 'true');
  update reports set status = 'hidden', created_at = now() - interval '13 months' where id = x;
  perform purge_old_data();
  perform pg_temp.want('nach 12 Monaten archiviert', (select status::text from reports where id = x), 'archived');
  -- Dasselbe für eine wieder geöffnete Stelle (Migration _23)
  update reports set status = 'open', description = 'alt' where id = x;
  perform purge_old_data();
  perform pg_temp.want('wieder geöffnet, nach 12 Monaten archiviert', (select status::text || coalesce(description, '') from reports where id = x), 'archived');
  perform set_config('request.jwt.claims', '', true);
  execute 'set local role anon';
  select count(id) into n0 from cleanups where report_id = x;
  execute 'reset role';
  perform pg_temp.want('anon liest archivierte Abhakung nicht', n0::text, '0');

  if exists (select 1 from bad) then
    raise exception 'moderation test failed:%', (select E'\n  ' || string_agg(t, E'\n  ') from bad);
  end if;
end;
$$;

rollback;

select 'moderation test ok' as ergebnis;
