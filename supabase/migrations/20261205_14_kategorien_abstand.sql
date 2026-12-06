-- Clean Veedel – Mehrere Kategorien, Gefahr, Duplikat-Abstand 10 m (Entscheidung Simon, 04.12.2026)
--
--   * Eine Meldung hat jetzt eine Liste von Kategorien (reports.categories), mindestens eine.
--     kippen, plastik, papier (Papier/Pappe), flaschen (Flaschen/Dosen), glas, sperrmuell, sonstiges,
--     scherben, gefahr, lebensgefahr (Giftköder oder andere Lebensgefahr für Tier/Mensch, z. B. nach Sturm).
--     Scherben und Gefahr: Entscheidung Simon 06.12.2026. Die Seite zeigt sie als Schnellknöpfe.
--   * reports.danger = scherben, gefahr oder lebensgefahr gewählt (auch über eine spätere Ergänzung, Migration _15).
--     reports.deadly = lebensgefahr gewählt. Beides setzt nur die Datenbank. Die Seite zeigt Gefahr-Stellen
--     rot-gelb gestreift, bei Lebensgefahr zusätzlich mit schwarzem Totenkopf (Entscheidung Simon 06.12.2026).
--   * Alte Meldungen werden übernommen: categories = {category}.
--       sperrmuell → sperrmuell, glas → glas, sonstiges → sonstiges (gleiche Bedeutung).
--       kleinmuell → bleibt kleinmuell. Keine neue Kategorie passt genau (Kippen, Plastik, Papier …
--       wären geraten). Der Wert ist nur noch für alte Meldungen erlaubt und wird weiter als „Kleinmüll“
--       angezeigt; neue Meldungen und Ergänzungen können ihn nicht wählen.
--   * Die alte Spalte category bleibt als Hauptkategorie (erster Eintrag der Liste). Sie setzt nur der Trigger.
--     So laufen Team-Routen (team_route_info, assets/route.js) und ältere Seitenstände weiter.
--     Ältere Seitenstände, die nur category schicken, bekommen categories = {category}.
--   * Doppelte Meldung: offene oder markierte Meldung im Umkreis von 10 m (statt ca. 25 m) in den letzten
--     24 Stunden, damit beide Straßenseiten gemeldet werden können. Jetzt als echter Abstand (Kreis), nicht
--     als Rechteck. Der Fehler 'duplicate' nennt in „detail“ die ID der nächsten vorhandenen Meldung,
--     damit die Seite „Meldung erweitern“ anbieten kann (die Meldung ist ohnehin öffentlich sichtbar).
--
-- Ausführen im SQL Editor (als postgres) nach 20261203_13. Test: supabase/tests/kategorien_test.sql

-- ---------------------------------------------------------------------
-- 1. Erlaubte Werte (feste Liste, Reihenfolge = Anzeigereihenfolge)
-- ---------------------------------------------------------------------
create function public.cv_categories()
returns text[]
language sql
immutable
set search_path = public
as $$
  select array['kippen', 'plastik', 'papier', 'flaschen', 'glas', 'sperrmuell', 'sonstiges',
               'scherben', 'gefahr', 'lebensgefahr']::text[];
$$;

create function public.cv_danger()
returns text[]
language sql
immutable
set search_path = public
as $$
  select array['scherben', 'gefahr', 'lebensgefahr']::text[];
$$;

create function public.cv_deadly()
returns text[]
language sql
immutable
set search_path = public
as $$
  select array['lebensgefahr']::text[];
$$;

-- Liste vereinheitlichen: nur erlaubte Werte (p_legacy: zusätzlich kleinmuell), ohne doppelte,
-- in fester Reihenfolge. Unbekannte Werte → Fehler 'category' (nicht still verwerfen).
create function public.cv_norm_categories(p text[], p_legacy boolean default false)
returns text[]
language plpgsql
immutable
set search_path = public
as $$
declare
  allowed text[] := public.cv_categories() || case when p_legacy then array['kleinmuell'] else '{}'::text[] end;
begin
  if exists (select 1 from unnest(coalesce(p, '{}'::text[])) x where x is null or not (x = any (allowed))) then
    raise exception 'category';
  end if;
  return array(select a from unnest(allowed) with ordinality as t (a, ord)
               where a = any (p) order by ord);
end;
$$;

-- ---------------------------------------------------------------------
-- 2. Spalten
-- ---------------------------------------------------------------------
alter table public.reports
  add column categories text[],
  add column danger boolean not null default false,
  add column deadly boolean not null default false;

update public.reports set categories = array[category] where categories is null;

alter table public.reports
  alter column categories set not null,
  add constraint reports_categories_check check (
    cardinality(categories) between 1 and 12
    and array_position(categories, null) is null
    and categories <@ (public.cv_categories() || array['kleinmuell']));

alter table public.reports drop constraint reports_category_check;
alter table public.reports add constraint reports_category_check
  check (category = any (public.cv_categories() || array['kleinmuell']));

-- ---------------------------------------------------------------------
-- 3. Trigger bei neuer Meldung (unverändert aus 20261130_3 bis auf Kategorien und Duplikat-Abstand)
-- ---------------------------------------------------------------------
create or replace function public.on_report_insert()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  dup uuid;
begin
  -- Echte Stadtgrenze statt Rechteck
  new.stadtteil := public.stadtteil_at(new.lat, new.lng);
  if new.stadtteil is null then
    raise exception 'outside';
  end if;

  -- Kategorien: Liste, sonst (ältere Seitenstände) die eine Kategorie. kleinmuell nur über category.
  if new.categories is null or cardinality(new.categories) = 0 then
    new.categories := public.cv_norm_categories(array[new.category], true);
  else
    new.categories := public.cv_norm_categories(new.categories);
  end if;
  if cardinality(new.categories) = 0 then
    raise exception 'category';
  end if;
  new.category := new.categories[1];
  new.danger := new.categories && public.cv_danger();
  new.deadly := new.categories && public.cv_deadly();

  -- Doppelt: offene oder markierte Meldung im Umkreis von 10 m in den letzten 24 h.
  -- Vorfilter als Rechteck (etwas größer), dann echter Abstand (1° Breite ≈ 111,32 km).
  select r.id into dup
  from public.reports r
  where r.status in ('open', 'marked')
    and r.created_at > now() - interval '24 hours'
    and abs(r.lat - new.lat) <= 0.0001
    and abs(r.lng - new.lng) <= 0.00017
    and sqrt(power((r.lat - new.lat) * 111320, 2)
             + power((r.lng - new.lng) * 111320 * cos(radians(new.lat)), 2)) <= 10
  order by power(r.lat - new.lat, 2) + power((r.lng - new.lng) * cos(radians(new.lat)), 2)
  limit 1;
  if dup is not null then
    raise exception 'duplicate' using detail = dup::text;
  end if;

  -- Mit Konto: höchstens 30 Meldungen pro Stunde
  if new.reporter_id is not null then
    perform pg_advisory_xact_lock(hashtext('report:' || new.reporter_id::text));
  end if;
  if new.reporter_id is not null and (
    select count(*) from public.reports
    where reporter_id = new.reporter_id and created_at > now() - interval '1 hour'
  ) >= 30 then
    raise exception 'limit';
  end if;

  -- Diese Felder setzt nur die Datenbank
  new.status := 'open';
  new.mark_count := 0;
  new.marked_at := null;
  new.cleaned_at := null;
  new.flag_count := 0;
  new.created_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Rechte
--    Lesen: categories und danger. Melden mit Konto: categories statt category.
--    category bleibt beim Eintragen erlaubt (ältere Seitenstände), wird aber vom Trigger überschrieben.
--    danger darf niemand setzen (keine Spaltenrechte; der Trigger setzt es ohnehin).
-- ---------------------------------------------------------------------
grant select (categories, danger, deadly) on public.reports to anon, authenticated;
grant insert (categories) on public.reports to authenticated;

revoke execute on function public.on_report_insert(), public.cv_norm_categories(text[], boolean)
  from public, anon, authenticated;
-- cv_categories()/cv_danger() verraten nur die feste Liste; dürfen alle (die Prüfregel braucht sie)
grant execute on function public.cv_categories(), public.cv_danger(), public.cv_deadly() to anon, authenticated;
