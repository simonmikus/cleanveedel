-- Clean Veedel – Test für verschlossene Grundrechte (Migration 20261222_26)
-- Im SQL Editor als postgres ausführen, NACH der Migration. Nimmt am Ende ALLES zurück (rollback).
-- Ergebnis: Zeile 'grundrechte test ok' oder Abbruch mit 'grundrechte test failed: …'.
begin;

create function public.cv_rechte_probe() returns int language sql as $$ select 1 $$;
create table public.cv_rechte_probe_t (id bigint generated always as identity primary key, x int);
create function extensions.cv_rechte_probe_ext() returns int language sql as $$ select 1 $$;

do $$
declare
  bad text := '';
  seq text := pg_get_serial_sequence('public.cv_rechte_probe_t', 'id');
  r text;
begin
  -- 1. Neue Funktion: weder PUBLIC noch anon/authenticated dürfen sie aufrufen, service_role schon
  foreach r in array array['anon', 'authenticated'] loop
    if has_function_privilege(r, 'public.cv_rechte_probe()', 'execute') then
      bad := bad || E'\n  1: neue Funktion für ' || r || ' aufrufbar'; end if;
  end loop;
  if exists (select 1 from pg_proc p, aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
             where p.oid = 'public.cv_rechte_probe()'::regprocedure and a.grantee = 0) then
    bad := bad || E'\n  1: neue Funktion hat ein PUBLIC-Recht'; end if;
  if not has_function_privilege('service_role', 'public.cv_rechte_probe()', 'execute') then
    bad := bad || E'\n  1: service_role kann neue Funktion nicht aufrufen'; end if;

  -- 2. Neue Tabelle und Sequenz: keine Rechte für anon/authenticated, service_role behält sie
  foreach r in array array['anon', 'authenticated'] loop
    if has_table_privilege(r, 'public.cv_rechte_probe_t',
         'select, insert, update, delete, truncate, references, trigger') then
      bad := bad || E'\n  2: neue Tabelle für ' || r || ' zugänglich'; end if;
    if has_sequence_privilege(r, seq, 'usage, select, update') then
      bad := bad || E'\n  2: neue Sequenz für ' || r || ' zugänglich'; end if;
  end loop;
  if not has_table_privilege('service_role', 'public.cv_rechte_probe_t', 'select, insert') then
    bad := bad || E'\n  2: service_role hat keine Rechte an neuer Tabelle'; end if;

  -- 3. flags: nur noch select für anon/authenticated
  foreach r in array array['anon', 'authenticated'] loop
    if has_table_privilege(r, 'public.flags', 'insert, update, delete, truncate, references, trigger') then
      bad := bad || E'\n  3: flags hat Restrechte für ' || r; end if;
  end loop;

  -- 3b. moderation_log_id_seq verschlossen, service_role behält sie
  foreach r in array array['anon', 'authenticated'] loop
    if has_sequence_privilege(r, 'public.moderation_log_id_seq', 'usage, select, update') then
      bad := bad || E'\n  3b: moderation_log_id_seq für ' || r || ' zugänglich'; end if;
  end loop;
  if not has_sequence_privilege('service_role', 'public.moderation_log_id_seq', 'usage') then
    bad := bad || E'\n  3b: service_role hat keine Rechte an moderation_log_id_seq'; end if;

  -- 3c. Schema extensions: PUBLIC-Ausführrecht für neue Funktionen von postgres bleibt
  if not exists (select 1 from pg_default_acl d, aclexplode(d.defaclacl) a
                 where d.defaclrole = 'postgres'::regrole and d.defaclnamespace = 'extensions'::regnamespace
                   and d.defaclobjtype = 'f' and a.grantee = 0 and a.privilege_type = 'EXECUTE') then
    bad := bad || E'\n  3c: extensions ohne PUBLIC-Ausführrecht'; end if;
  if not has_function_privilege('service_role', 'extensions.cv_rechte_probe_ext()', 'execute') then
    bad := bad || E'\n  3d: neue Funktion in extensions für service_role nicht aufrufbar'; end if;

  -- 4. Bestehendes unverändert: Beispiele, die die Seite braucht
  if not has_function_privilege('anon', 'public.get_stats()', 'execute') then
    bad := bad || E'\n  4: get_stats für anon nicht mehr aufrufbar'; end if;
  if not has_function_privilege('anon', 'public.veedel_ranking()', 'execute') then
    bad := bad || E'\n  4: veedel_ranking für anon nicht mehr aufrufbar'; end if;
  if not has_function_privilege('authenticated', 'public.flag_fake(uuid)', 'execute') then
    bad := bad || E'\n  4: flag_fake für authenticated nicht mehr aufrufbar'; end if;

  if bad <> '' then raise exception 'grundrechte test failed: %', bad; end if;
end;
$$;

select 'grundrechte test ok' as ergebnis;
rollback;
