-- Clean Veedel – Migration 17 (Entscheidung Simon, 12.12.2026)
-- 1. route_points_preview(ids): „Diese Route bringt bis zu X Punkte“. Nur lesend, rechnet in der Datenbank.
-- 2. my_danger_reports(): eigene offene Gefahr-Meldungen, damit das Pin-Fenster der meldenden Person den
--    Kasten „Auch bei der Behörde melden?“ zeigen kann (reporter_id bleibt für den Browser verborgen).
-- Ändert keine Tabellen und keine bestehenden Funktionen.

-- ---------------------------------------------------------------------
-- 1. Punkte-Vorschau für eine Route
-- ---------------------------------------------------------------------
-- Zählt eine Stelle als möglichen Punkt, wenn sie
--   * offen oder grau markiert ist,
--   * ein Meldefoto hat (Stellen ohne Meldefoto zählen 0, Entscheidung 12.12.2026; mit eigenem
--     Vorher-Nachher-Foto gäbe es dort trotzdem einen Punkt, das sagt der Hinweistext),
--     und das Meldefoto wirklich hochgeladen ist (sonst lehnt der Trigger „nachher“ ab),
--   * nicht von der aufrufenden Person gemeldet wurde,
--   * nicht für ein anderes Konto reserviert ist (Reservierungen sind ohnehin öffentlich lesbar).
-- Bewusst nicht geprüft (unabhängige Prüfung 13.12.2026), damit „bis zu“ eine echte obere Schranke bleibt:
--   12-Stunden-Regel bei Meldungen ohne Konto und 24-Stunden-Sperre nach Zurückstufen können bis zum Abhaken am
--   Routenende ablaufen; die 12-Stunden-Regel verriete außerdem, ob ohne Konto gemeldet wurde.
-- Die Paar-Regel wird bewusst NICHT eingerechnet (Entscheidung Simon, 12.12.2026): Sonst ließe sich durch
-- Ausprobieren einzelner Stellen herausfinden, welche Meldungen von derselben Person stammen. Darum „bis zu“.
-- Team-Routen: der Wert ist das, was eine Person allein bekäme; geteilt wird beim Abschluss.
-- Höchstens 20 Stellen (wie ROUTE_MAX), doppelte IDs zählen einmal.
create or replace function public.route_points_preview(p_ids uuid[])
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
begin
  if uid is null then
    raise exception 'login';
  end if;
  if p_ids is null or cardinality(p_ids) = 0 then
    return 0;
  end if;
  if cardinality(p_ids) > 20 then
    raise exception 'too_many';
  end if;
  return (
    select count(*)::int
    from public.reports r
    where r.id = any (p_ids)
      and r.status in ('open', 'marked')
      and r.photo_path is not null
      and exists (select 1 from storage.objects o where o.bucket_id = 'photos' and o.name = r.photo_path)
      and r.reporter_id is distinct from uid
      and not exists (select 1 from public.reservations v
                      where v.report_id = r.id and v.user_id <> uid and v.expires_at > now())
  );
end;
$$;

revoke all on function public.route_points_preview(uuid[]) from public, anon;
grant execute on function public.route_points_preview(uuid[]) to authenticated;

-- ---------------------------------------------------------------------
-- 2. Eigene offene Gefahr-Meldungen (nur IDs der aufrufenden Person)
-- ---------------------------------------------------------------------
create or replace function public.my_danger_reports()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select r.id
  from public.reports r
  where r.reporter_id = (select auth.uid())
    and r.danger
    and r.status in ('open', 'marked')
  order by r.created_at desc
  limit 200;
$$;

revoke all on function public.my_danger_reports() from public, anon;
grant execute on function public.my_danger_reports() to authenticated;
