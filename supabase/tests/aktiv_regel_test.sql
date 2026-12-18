-- Clean Veedel – Tests für die Regel „Aktiv“, neue Aktive und die Feier (Migrationen 20261218_20 und _21)
-- Im SQL Editor als postgres ausführen. Nimmt am Ende ALLES zurück (rollback).
-- Ergebnis: Zeile 'aktiv_regel test ok' oder Abbruch mit 'aktiv_regel test failed: …'.
begin;

do $$
declare
  u uuid[] := array(select gen_random_uuid() from generate_series(1, 14));
  -- 1: 2 Fotomeldungen | 2: 1 Fotomeldung | 3: 2, eine ausgeblendet | 4: Beseitigung | 5: 2, aber fremdes Foto
  -- 6: 2 ohne Foto | 7: 2 vor 40 Tagen | 8: schon vor 10 Tagen aktiv, jetzt wieder | 9: 1 alt + 1 neu (insgesamt 2 in 30 Tagen)
  -- 10: je eine vor 200 und 100 Tagen (nie aktiv), jetzt 2 → neu | 11: vor 60 Tagen aktiv, jetzt wieder → nicht neu
  -- 12: seit 8 Tagen aktiv → nicht neu | 13: 2 vor 32 Tagen | 14: nur Teilnahme an einer noch laufenden Team-Route
  r uuid; bad text := ''; s0 json; s1 json; x uuid; i int; n int := 0; aktiv uuid[]; v0 int; v1 int;
  many uuid[]; route uuid;
begin
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select id, 'test-aktiv-' || id || '@example.invalid', '{"display_name":"Testaktiv"}', 'authenticated', 'authenticated'
  from unnest(u) as id;
  perform refresh_veedel_aktive();
  select coalesce(max(aktive), 0) into v0 from veedel_aktive where stadtteil = 'Dünnwald';
  s0 := get_stats();

  -- Meldungen: Konto, Foto (e = eigen, f = fremd, '' = ohne), Alter in Tagen
  for i in 1 .. 28 loop
    declare
      k int := (array[1,1,2,3,3,5,5,6,6,7,7,8,8,8,9,9,10,10,10,10,11,11,11,11,12,12,13,13])[i];
      f text := (array['e','e','e','e','e','e','f','','','e','e','e','e','e','e','e','e','e','e','e','e','e','e','e','e','e','e','e'])[i];
      d int := (array[1,2,1,1,2,1,2,1,2,40,41,10,11,1,10,1,200,100,1,2,60,61,1,2,8,9,32,33])[i];
      p text := null;
    begin
      if f <> '' then
        p := (select photo_key from profiles where id = u[k]) || '/aktiv_' || i || '.jpg';
        insert into storage.objects (bucket_id, name, owner_id) values ('photos', p, u[k]::text);
      end if;
      insert into reports (lat, lng, category, reporter_id, photo_path)
      values (50.90 + i * 0.002, 6.95, 'sonstiges', u[k], p) returning id into r;
      update reports set created_at = now() - make_interval(days => d) where id = r;
      -- Foto kam über „Meldung erweitern“ von einem anderen Konto
      if f = 'f' then update storage.objects set owner_id = u[1]::text where name = p; end if;
      if i = 5 then update reports set status = 'hidden' where id = r; end if;
    end;
  end loop;
  -- Konto 4: Beseitigung mit Fotos
  insert into reports (lat, lng, category) values (50.96, 6.97, 'sonstiges') returning id into r;
  insert into storage.objects (bucket_id, name, owner_id)
  select 'photos', photo_key || '/aktiv_' || t || '.jpg', u[4]::text from profiles, unnest(array['v','n']) t where id = u[4];
  insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
  select r, u[4], 'fotos', 'muellsack', photo_key || '/aktiv_v.jpg', photo_key || '/aktiv_n.jpg' from profiles where id = u[4];

  -- Konto 14: Teilnahme an der Route, zu der die Beseitigung von Konto 4 gehört; Route läuft noch
  insert into team_routes (host_id, expires_at) values (u[4], now() + interval '1 hour') returning id into route;
  insert into team_route_members (route_id, user_id) values (route, u[14]);
  set local session_replication_role = replica;
  update cleanups set team_route_id = route where user_id = u[4];
  set local session_replication_role = origin;

  -- 1. Regel
  select array_agg(a) into aktiv from active_users(now() - interval '30 days', 'infinity') a where a = any(u);
  foreach i in array array[1, 4, 8, 9, 10, 11, 12] loop
    if not u[i] = any(aktiv) then bad := bad || E'\n  1: Konto ' || i || ' müsste aktiv sein'; end if;
  end loop;
  foreach i in array array[2, 3, 5, 6, 7, 13, 14] loop
    if u[i] = any(aktiv) then bad := bad || E'\n  1: Konto ' || i || ' dürfte nicht aktiv sein'; end if;
  end loop;

  -- 2. Zähler: +7 aktiv; neu +4 (1, 4, 9, 10), nicht 8, 11, 12
  s1 := get_stats();
  if (s1->>'active')::int - (s0->>'active')::int <> 7 then bad := bad || E'\n  2: active ' || s0 || ' → ' || s1; end if;
  if (s1->>'new_active')::int - (s0->>'new_active')::int <> 4 then bad := bad || E'\n  2: new_active ' || s0 || ' → ' || s1; end if;

  -- Route abgeschlossen: Konto 14 zählt
  update team_routes set finished_at = now() where id = route;
  if not u[14] in (select active_users(now() - interval '30 days', 'infinity')) then bad := bad || E'\n  2: Teilnahme an abgeschlossener Route zählt nicht'; end if;

  -- 3. Zurückgestufte Beseitigung zählt nicht mehr, neue Aktive wird nie negativ
  update cleanups set demoted_at = now() where user_id = u[4];
  if u[4] in (select active_users(now() - interval '30 days', 'infinity')) then bad := bad || E'\n  3: zurückgestuft zählt noch'; end if;
  if (get_stats()->>'new_active')::int < 0 then bad := bad || E'\n  3: new_active negativ'; end if;

  -- 4. Tageszahl je Veedel mit derselben Regel (1 und 2 aus Dünnwald, nur 1 ist aktiv)
  update profiles set stadtteil = 'Dünnwald' where id in (u[1], u[2]);
  perform refresh_veedel_aktive();
  select coalesce(max(aktive), 0) into v1 from veedel_aktive where stadtteil = 'Dünnwald';
  if v1 - v0 <> 1 then bad := bad || E'\n  4: Dünnwald +' || (v1 - v0) || ' statt +1'; end if;

  -- 5. Feier: unter 200 nichts, ab 200 einmalig, nach 14 Tagen vorbei
  delete from milestones where key = 'active_200';
  if (get_stats()->>'active')::int < 200 then
    perform check_active_goal();
    if exists (select 1 from milestones) or (get_stats()->>'goal_party')::boolean then bad := bad || E'\n  5: Feier zu früh'; end if;
  end if;
  many := array(select gen_random_uuid() from generate_series(1, 200 - (get_stats()->>'active')::int));   -- genau bis 200
  insert into auth.users (id, email, raw_user_meta_data, aud, role)
  select id, 'test-aktiv-' || id || '@example.invalid', '{"display_name":"Testaktiv"}', 'authenticated', 'authenticated'
  from unnest(many) as id;
  -- 200 Konten als Teilnehmende einer abgeschlossenen Team-Route gibt es nicht (max. 20): Beseitigungen ohne Trigger
  set local session_replication_role = replica;
  foreach x in array many loop
    -- bei 199 noch keine Feier
    if n = cardinality(many) - 1 then
      perform check_active_goal();
      if exists (select 1 from milestones) then bad := bad || E'\n  5: Feier schon bei 199'; end if;
    end if;
    n := n + 1;
    insert into reports (lat, lng, category, categories) values (50.95, 6.90 + n * 0.0005, 'sonstiges', '{sonstiges}') returning id into r;
    insert into cleanups (report_id, user_id, kind, disposal, before_photo_path, after_photo_path)
    values (r, x, 'fotos', 'muellsack', x || '/v.jpg', x || '/n.jpg');
  end loop;
  set local session_replication_role = origin;
  if (get_stats()->>'goal_party')::boolean then bad := bad || E'\n  5: Feier ohne Eintrag'; end if;
  perform check_active_goal();
  if not (get_stats()->>'goal_party')::boolean then bad := bad || E'\n  5: Feier fehlt bei ' || (get_stats()->>'active'); end if;
  update milestones set reached_at = now() - interval '13 days 23 hours';
  if not (get_stats()->>'goal_party')::boolean then bad := bad || E'\n  5: Feier endet zu früh'; end if;
  update milestones set reached_at = now() - interval '14 days 1 minute';
  perform check_active_goal();
  if (get_stats()->>'goal_party')::boolean then bad := bad || E'\n  5: Feier endet nicht oder beginnt erneut'; end if;

  -- 6. Rechte: nur get_stats() von außen, keine IDs
  if not has_function_privilege('anon', 'public.get_stats()', 'execute') then bad := bad || E'\n  6: anon darf get_stats() nicht aufrufen'; end if;
  select bad || coalesce(string_agg(E'\n  6: ' || rolle || ' darf ' || f, ''), '') into bad
  from unnest(array['anon', 'authenticated', 'service_role']) rolle,
       unnest(array['public.active_users(timestamptz,timestamptz)', 'public.check_active_goal()', 'public.refresh_veedel_aktive()',
             'public.active_by_cleanup(timestamptz,timestamptz)', 'public.photo_reports(timestamptz,timestamptz)', 'public.was_active_before(timestamptz)']) f
  where has_function_privilege(rolle, f, 'execute');
  if has_any_column_privilege('anon', 'public.milestones', 'select, insert, update')
     or has_any_column_privilege('authenticated', 'public.milestones', 'select, insert, update') then
    bad := bad || E'\n  6: milestones über die API erreichbar'; end if;
  if not (select relrowsecurity from pg_class where oid = 'public.milestones'::regclass) then bad := bad || E'\n  6: milestones ohne RLS'; end if;
  if not exists (select 1 from cron.job where jobname = 'active-goal') then bad := bad || E'\n  6: Zeitplan active-goal fehlt'; end if;

  if bad <> '' then raise exception 'aktiv_regel test failed: %', bad; end if;
end;
$$;

select 'aktiv_regel test ok' as ergebnis;
rollback;
