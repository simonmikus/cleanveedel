-- =====================================================================
-- Clean Veedel – Migration 2026-11-28: Speicherfristen und Statistik
-- Im Supabase SQL Editor einmal ausführen. Setzt schema.sql voraus.
--
-- Fristen (siehe datenschutz.html, §4):
--   * Offen oder versteckt:  höchstens 12 Monate, dann ganz gelöscht.
--   * Beseitigt:             30 Tage grau auf der Karte, dann archiviert:
--                            Beschreibung und Notiz werden gelöscht,
--                            Ort, Kategorie und Zeitpunkte bleiben.
--   Archivieren statt Löschen, weil cleanups mit "on delete cascade" an
--   reports hängt: ein DELETE würde Beseitigungen und Punkte mitlöschen.
--
-- Noch nicht enthalten (Schritt 3, Konten): Löschen der Fotos im
-- Storage. Das geht nur über die Storage-API, nicht per SQL.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Neuer Status "archived": nicht mehr auf der Karte, nur Statistik
-- ---------------------------------------------------------------------
alter type public.report_status add value if not exists 'archived';

-- Lesbar sind nur noch offene und beseitigte (grau) Meldungen.
-- Wichtig: 'archived' hier nicht als Wert verwenden – ein neuer
-- Enum-Wert darf erst nach dem Commit benutzt werden.
drop policy "Meldungen sind lesbar" on public.reports;
create policy "Meldungen sind lesbar" on public.reports
  for select using (status in ('open', 'cleaned'));


-- ---------------------------------------------------------------------
-- 2. Aufräumfunktion
-- ---------------------------------------------------------------------
create function public.purge_old_data()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  -- a) Beseitigt vor mehr als 30 Tagen: archivieren, Texte löschen
  update public.cleanups c
  set note = null
  from public.reports r
  where r.id = c.report_id
    and r.status = 'cleaned'
    and c.created_at < now() - interval '30 days';

  update public.reports r
  set status = 'archived',
      description = null
  from public.cleanups c
  where c.report_id = r.id
    and r.status = 'cleaned'
    and c.created_at < now() - interval '30 days';

  -- b) Offen oder versteckt seit mehr als 12 Monaten: ganz löschen.
  --    Daran hängen keine Beseitigungen, also keine Punkte.
  delete from public.reports
  where status in ('open', 'hidden')
    and created_at < now() - interval '12 months';
end;
$$;

-- Nur die Datenbank selbst (Cron) darf aufräumen
revoke execute on function public.purge_old_data() from public, anon, authenticated;


-- ---------------------------------------------------------------------
-- 3. Jede Nacht um 03:00 UTC ausführen (pg_cron, im Free-Plan enthalten)
-- ---------------------------------------------------------------------
create extension if not exists pg_cron with schema pg_catalog;

select cron.schedule('purge-old-data', '0 3 * * *', 'select public.purge_old_data()');


-- ---------------------------------------------------------------------
-- 4. Statistik für alle lesbar (nur Zahlen, keine Einzeldaten)
--    Als Funktion statt View: sie muss auch archivierte Meldungen
--    zählen, die per RLS nicht lesbar sind.
--    Versteckte (Fake-)Meldungen zählen nicht mit.
-- ---------------------------------------------------------------------
create function public.get_stats()
returns table (reported bigint, cleaned bigint, open bigint,
               reported_30d bigint, cleaned_30d bigint)
language sql
stable
security definer
set search_path = public
as $$
  select
    (select count(*) from reports where status <> 'hidden'),
    (select count(*) from cleanups),
    (select count(*) from reports where status = 'open'),
    (select count(*) from reports where status <> 'hidden' and created_at > now() - interval '30 days'),
    (select count(*) from cleanups where created_at > now() - interval '30 days');
$$;

revoke execute on function public.get_stats() from public;
grant execute on function public.get_stats() to anon, authenticated;
