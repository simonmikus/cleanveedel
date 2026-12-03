-- Clean Veedel – Speicherfristen auf der Karte (Entscheidungen Simon, 03.12.2026)
--
--   * Beseitigte Stellen bleiben 7 statt 30 Tage als grüner Punkt auf der Karte, dann archiviert
--     (CLAUDE.md Aufgabe 6).
--   * Ein Depot bleibt offen, bis es abgeholt ist. Die Regel „Depot nach 30 Tagen automatisch
--     erledigt“ entfällt (CLAUDE.md Aufgabe 13).
--   * Höchstdauer für Depots (Speicherbegrenzung, Art. 5 Abs. 1 lit. e DSGVO; Befund der unabhängigen
--     Prüfung): nie als abgeholt gemeldet → 12 Monate nach dem Anlegen archivieren. Nicht löschen,
--     sonst verschwände über „on delete cascade“ auch die Beseitigung samt Punkt.
--   * Unverändert: nie beseitigte Meldungen nach 12 Monaten löschen, Kontaktnachrichten nach 12 Monaten.
--
-- Vorher geprüft: Rangliste (veedel_ranking), Punkte (my_profile), „Ecken diese Woche“ und „aktiv“
-- (get_stats) zählen aus cleanups, nicht aus reports.status = 'cleaned'. Das Archivieren ändert nur
-- reports und lässt diese Zahlen nicht schrumpfen.
--
-- Ausführen im SQL Editor nach 20261202_9. Test: supabase/tests/speicherfristen_test.sql

create or replace function public.purge_old_data()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Beseitigt vor mehr als 7 Tagen: archivieren, Texte löschen, Punkte bleiben
  update cleanups c set note = null
  from reports r
  where r.id = c.report_id and r.status = 'cleaned' and r.cleaned_at < now() - interval '7 days';

  update reports set status = 'archived', description = null
  where status = 'cleaned' and cleaned_at < now() - interval '7 days';

  -- Depots bleiben, bis sie abgeholt sind (keine automatische Erledigung mehr),
  -- höchstens 12 Monate nach dem Anlegen: dann archivieren, Texte löschen, Punkte bleiben
  update cleanups c set note = null
  from reports r
  where r.id = c.report_id and r.status = 'depot' and c.created_at < now() - interval '12 months';

  update reports r set status = 'archived', description = null
  where r.status = 'depot' and exists (
    select 1 from cleanups c where c.report_id = r.id and c.created_at < now() - interval '12 months');

  -- Nie beseitigt: nach 12 Monaten ganz löschen (daran hängen keine Punkte)
  delete from reports
  where status in ('open', 'marked', 'hidden') and created_at < now() - interval '12 months';

  -- Kontaktnachrichten nach 12 Monaten löschen
  delete from messages where created_at < now() - interval '12 months';
end;
$$;

-- create or replace behält die Rechte. Zur Sicherheit trotzdem erneut festlegen:
-- nur der Zeitplan (pg_cron, als postgres) ruft die Funktion auf.
revoke execute on function public.purge_old_data() from public, anon, authenticated;
