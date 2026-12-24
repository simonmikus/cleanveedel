-- =====================================================================
-- Clean Veedel – Migration 27 (24.12.2026): Thema „Event-Anmeldung“ im Kontaktformular
-- Übergabe Version 7, A4. Erlaubt in public.messages zusätzlich das Thema 'event'.
-- Nichts sonst ändert sich: keine neue Tabelle, keine neuen Rechte, bestehende Nachrichten bleiben.
--
-- Reihenfolge beim Ausrollen (sonst geht die Anmeldung verloren):
--   1. diese Migration
--   2. Edge Function submit-report mit TOPICS inkl. "event"
--   3. Seite (index.html) mit dem neuen Knopf
-- Die Liste muss gleich bleiben mit TOPICS in supabase/functions/submit-report/index.ts und index.html.
-- =====================================================================
begin;
alter table public.messages drop constraint messages_topics_check;
alter table public.messages add constraint messages_topics_check
  check (topics <@ array['event', 'verbesserung', 'feedback', 'vernetzen', 'sonstiges']::text[]);
commit;
