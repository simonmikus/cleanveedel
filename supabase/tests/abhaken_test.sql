-- Clean Veedel – Tests für das Abhaken in vier Varianten (Migration 20261202_8_abhaken_varianten)
-- Ausführen nach der Migration im SQL Editor (als postgres). Legt Testkonten, Testmeldungen und
-- Test-Fotoeinträge an und nimmt am Ende ALLES wieder zurück (rollback). Es bleiben keine Daten.
-- Ergebnis: Hinweis 'abhaken test ok' oder Abbruch mit 'abhaken test failed: …'.
begin;

do $$
declare
  u_rep uuid := gen_random_uuid();   -- meldet
  u_cl  uuid := gen_random_uuid();   -- räumt auf
  k_rep text; k_cl text;
  s0 json; s1 json; p json;
  rid uuid; c record;
  rep_a uuid; rep_b uuid; rep_c uuid; rep_d uuid; rep_e uuid; rep_f uuid; rep_g uuid;
  bad text := '';
  err text;
  i int;
  -- Testorte in Köln, je ca. 150 m auseinander (Duplikatprüfung greift ab 25 m)
  lat0 double precision := 50.9371; lng0 double precision := 6.9603;
  n int := 0;
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  values (u_rep, 'test-melder-' || u_rep || '@example.invalid', '{"display_name":"Testmelder"}', 'authenticated', 'authenticated'),
         (u_cl,  'test-aufraeumer-' || u_cl || '@example.invalid', '{"display_name":"Testaufräumer"}', 'authenticated', 'authenticated');
  select photo_key::text into k_rep from profiles where id = u_rep;
  select photo_key::text into k_cl  from profiles where id = u_cl;

  -- Fotos „hochladen“ (nur die Einträge, keine Dateien)
  insert into storage.objects (bucket_id, name, owner_id) values
    ('photos', k_rep || '/meldung_a.jpg', u_rep::text),
    ('photos', k_rep || '/meldung_d.jpg', u_rep::text),
    ('photos', k_cl  || '/nachher_a.jpg', u_cl::text),
    ('photos', k_cl  || '/vorher_e.jpg',  u_cl::text),
    ('photos', k_cl  || '/nachher_e.jpg', u_cl::text),
    ('photos', k_cl  || '/eigene_meldung.jpg', u_cl::text),
    ('photos', k_cl  || '/nachher_f.jpg', u_cl::text);

  s0 := get_stats();

  -- Meldungen: A mit Foto, B/C/E/F ohne Foto, D mit Foto (alle von u_rep)
  insert into reports (lat, lng, category, photo_path, reporter_id) values (lat0, lng0, 'kleinmuell', k_rep || '/meldung_a.jpg', u_rep) returning id into rep_a;
  insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0015, lng0, 'kleinmuell', u_rep) returning id into rep_b;
  insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0030, lng0, 'kleinmuell', u_rep) returning id into rep_c;
  insert into reports (lat, lng, category, photo_path, reporter_id) values (lat0 + 0.0045, lng0, 'kleinmuell', k_rep || '/meldung_d.jpg', u_rep) returning id into rep_d;
  insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0060, lng0, 'kleinmuell', u_rep) returning id into rep_e;
  insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0075, lng0, 'kleinmuell', u_rep) returning id into rep_f;
  -- Eigene Meldung des Aufräumers mit Foto (für den Wiederverwendungs-Test)
  insert into reports (lat, lng, category, photo_path, reporter_id) values (lat0 + 0.0090, lng0, 'glas', k_cl || '/eigene_meldung.jpg', u_cl);

  -- 1. nachher: Meldung mit Foto, nur Nachher-Foto. Ein mitgeschicktes Vorher-Foto wird überschrieben.
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (rep_a, u_cl, 'nachher', 'muellsack', k_cl || '/unsinn.jpg', k_cl || '/nachher_a.jpg');
  select * into c from cleanups where report_id = rep_a;
  if c.before_photo_path <> k_rep || '/meldung_a.jpg' then bad := bad || E'\n  1: Vorher-Foto ist nicht das Meldefoto'; end if;
  if not c.counts then bad := bad || E'\n  1: nachher bringt keinen Punkt'; end if;
  if (select status from reports where id = rep_a) <> 'cleaned' then bad := bad || E'\n  1: Status nicht cleaned'; end if;

  -- 2./3. Meldung mit Foto darf nicht ohne Foto oder als Fake abgehakt werden
  begin
    insert into cleanups (report_id, user_id, kind, disposal) values (rep_d, u_cl, 'ohne_foto', 'tuete');
    bad := bad || E'\n  2: ohne_foto bei Meldung mit Foto erlaubt';
  exception when others then
    if sqlerrm <> 'needs_photo' then bad := bad || E'\n  2: falscher Fehler ' || sqlerrm; end if;
  end;
  begin
    insert into cleanups (report_id, user_id, kind) values (rep_d, u_cl, 'fake');
    bad := bad || E'\n  3: fake bei Meldung mit Foto erlaubt';
  exception when others then
    if sqlerrm <> 'needs_photo' then bad := bad || E'\n  3: falscher Fehler ' || sqlerrm; end if;
  end;

  -- 4. nachher bei Meldung ohne Foto geht nicht
  begin
    insert into cleanups (report_id, user_id, kind, disposal, after_photo_path)
    values (rep_e, u_cl, 'nachher', 'tuete', k_cl || '/nachher_e.jpg');
    bad := bad || E'\n  4: nachher ohne Meldefoto erlaubt';
  exception when others then
    if sqlerrm <> 'no_report_photo' then bad := bad || E'\n  4: falscher Fehler ' || sqlerrm; end if;
  end;

  -- 5. ohne_foto: beseitigt, kein Punkt, mitgeschickte Fotos werden verworfen
  insert into cleanups (report_id, user_id, kind, disposal, after_photo_path)
  values (rep_b, u_cl, 'ohne_foto', 'tuete', k_cl || '/nachher_e.jpg');
  select * into c from cleanups where report_id = rep_b;
  if c.counts then bad := bad || E'\n  5: ohne_foto bringt einen Punkt'; end if;
  if c.after_photo_path is not null then bad := bad || E'\n  5: Foto wurde gespeichert'; end if;
  if (select status from reports where id = rep_b) <> 'cleaned' then bad := bad || E'\n  5: Status nicht cleaned'; end if;

  -- 6. fake: Meldung wird ausgeblendet, kein Punkt, keine Entsorgungsart
  insert into cleanups (report_id, user_id, kind, disposal) values (rep_c, u_cl, 'fake', 'tuete');
  select * into c from cleanups where report_id = rep_c;
  if c.counts or c.disposal is not null then bad := bad || E'\n  6: fake mit Punkt oder Entsorgungsart'; end if;
  if (select status from reports where id = rep_c) <> 'hidden' then bad := bad || E'\n  6: Status nicht hidden'; end if;

  -- 7. Eigenes Meldefoto darf nicht als Vorher-Foto wiederverwendet werden
  begin
    insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
    values (rep_f, u_cl, 'fotos', 'tuete', k_cl || '/eigene_meldung.jpg', k_cl || '/nachher_f.jpg');
    bad := bad || E'\n  7: Meldefoto als Vorher-Foto erlaubt';
  exception when others then
    if sqlerrm <> 'photo' then bad := bad || E'\n  7: falscher Fehler ' || sqlerrm; end if;
  end;

  -- 8. fotos mit eigenen Fotos geht, aber dasselbe Paar Melder/Aufräumer zählt nur einmal
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  values (rep_e, u_cl, 'fotos', 'muelleimer', k_cl || '/vorher_e.jpg', k_cl || '/nachher_e.jpg');
  select * into c from cleanups where report_id = rep_e;
  if c.counts then bad := bad || E'\n  8: zweiter Punkt für dasselbe Paar'; end if;
  if (select status from reports where id = rep_e) <> 'cleaned' then bad := bad || E'\n  8: Status nicht cleaned'; end if;

  -- 9. Grenze: ohne_foto + fake zusammen höchstens 10 pro Tag (2 sind schon da)
  for i in 1..9 loop
    insert into reports (lat, lng, category, reporter_id)
    values (lat0 - 0.0015 * i, lng0 + 0.002, 'sonstiges', u_rep) returning id into rid;
    begin
      insert into cleanups (report_id, user_id, kind, disposal) values (rid, u_cl, 'ohne_foto', 'tuete');
      n := n + 1;
    exception when others then
      if i < 9 then bad := bad || E'\n  9: Abbruch zu früh bei ' || i || ': ' || sqlerrm;
      elsif sqlerrm <> 'limit_nofoto' then bad := bad || E'\n  9: falscher Fehler ' || sqlerrm; end if;
    end;
  end loop;
  if n <> 8 then bad := bad || E'\n  9: ' || n || ' statt 8 weitere ohne Foto erlaubt'; end if;

  -- 10. Zahlen: fake zählt nirgends, ohne_foto nur bei „Ecken sauber“, aktiv nur mit Fotos;
  --     +2, weil u_rep zwei Stellen mit eigenem Foto gemeldet hat (Regel seit Migration _20)
  --     bisher: nachher (A), fotos (E), ohne_foto (B + 8), fake (C)
  s1 := get_stats();
  if (s1->>'clean_week')::int - (s0->>'clean_week')::int <> 11 then
    bad := bad || E'\n  10: clean_week +' || ((s1->>'clean_week')::int - (s0->>'clean_week')::int) || ' statt +11';
  end if;
  if (s1->>'active')::int - (s0->>'active')::int <> 2 then
    bad := bad || E'\n  10: active +' || ((s1->>'active')::int - (s0->>'active')::int) || ' statt +2';
  end if;
  if exists (select 1 from veedel_ranking() v
             where v.ecken > (select count(*) from cleanups x
                              where x.stadtteil = v.stadtteil and x.kind in ('fotos', 'nachher')
                                and x.created_at > now() - interval '30 days')) then
    bad := bad || E'\n  10: Rangliste zählt Abhakungen ohne Foto';
  end if;

  -- 11. Profil des Aufräumers: 1 Punkt, 11 Ecken (ohne_foto zählt mit, fake nicht)
  perform set_config('request.jwt.claims', json_build_object('sub', u_cl, 'role', 'authenticated')::text, true);
  p := my_profile();
  if (p->>'punkte')::int <> 1 then bad := bad || E'\n  11: punkte = ' || (p->>'punkte'); end if;
  if (p->>'ecken')::int <> 11 then bad := bad || E'\n  11: ecken = ' || (p->>'ecken') || ' statt 11'; end if;
  perform set_config('request.jwt.claims', '', true);

  -- 12. Meldung mit Foto, das nicht hochgeladen ist oder schon benutzt wurde: abgelehnt
  begin
    insert into reports (lat, lng, category, photo_path, reporter_id)
    values (lat0 + 0.0105, lng0, 'glas', k_rep || '/gibtsnicht.jpg', u_rep);
    bad := bad || E'
  12: Meldung mit fehlendem Foto erlaubt';
  exception when others then
    if sqlerrm <> 'photo' then bad := bad || E'
  12: falscher Fehler ' || sqlerrm; end if;
  end;
  begin
    insert into reports (lat, lng, category, photo_path, reporter_id)
    values (lat0 + 0.0120, lng0, 'glas', k_cl || '/nachher_a.jpg', u_cl);
    bad := bad || E'
  12: Nachher-Foto als Meldefoto erlaubt';
  exception when others then
    if sqlerrm <> 'photo' then bad := bad || E'
  12: falscher Fehler ' || sqlerrm; end if;
  end;

  -- 13. Fake wiederherstellen: Meldung wieder offen, Fake-Eintrag weg
  perform restore_report(rep_c);
  if (select status from reports where id = rep_c) <> 'open'
     or exists (select 1 from cleanups where report_id = rep_c) then
    bad := bad || E'
  13: restore_report hat nicht geklappt';
  end if;

  -- 14. Mit den Rechten eines normalen Kontos (RLS und Spaltenrechte greifen)
  insert into reports (lat, lng, category, reporter_id) values (lat0 + 0.0135, lng0, 'glas', u_rep) returning id into rep_g;
  perform set_config('request.jwt.claims', json_build_object('sub', u_cl, 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin  -- counts selbst setzen: keine Spaltenrechte
    insert into cleanups (report_id, user_id, kind, disposal, counts) values (rep_g, u_cl, 'fotos', 'tuete', true);
    bad := bad || E'
  14: counts durfte gesetzt werden';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'
  14a: falscher Fehler ' || sqlerrm;
  end;
  begin  -- für eine andere Person eintragen: RLS verbietet es
    insert into cleanups (report_id, user_id, kind) values (rep_g, u_rep, 'fake');
    bad := bad || E'
  14: fremde user_id erlaubt';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'
  14b: falscher Fehler ' || sqlerrm;
  end;
  begin  -- kind lesen: nicht freigegeben
    perform kind from cleanups limit 1;
    bad := bad || E'
  14: kind ist öffentlich lesbar';
  exception when insufficient_privilege then null;
    when others then bad := bad || E'
  14c: falscher Fehler ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  if (select status from reports where id = rep_g) <> 'open' then
    bad := bad || E'
  14: Meldung wurde trotz Ablehnung verändert';
  end if;

  if bad <> '' then
    raise exception 'abhaken test failed:%', bad;
  end if;
  raise notice 'abhaken test ok';
end;
$$;

rollback;

-- Nur sichtbar, wenn oben nichts fehlgeschlagen ist (Supabase zeigt "raise notice" nicht immer an)
select 'abhaken test ok' as ergebnis;
