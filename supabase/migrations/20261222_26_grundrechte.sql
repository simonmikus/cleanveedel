-- Clean Veedel – Neue Objekte sind von vornherein verschlossen (unabhängige Prüfung, 22.12.2026)
--
-- Bisher bekamen neue Funktionen in public automatisch Ausführrechte für PUBLIC, anon und authenticated,
-- neue Tabellen und Sequenzen alle Rechte für anon und authenticated. Jede Migration musste das von Hand
-- zurücknehmen. Ab jetzt ist es umgekehrt: Was die Seite braucht, wird ausdrücklich freigegeben
-- (grant execute … to anon/authenticated, grant select (Spalten) … to anon usw.).
--
-- Bestehende Objekte ändern sich dadurch nicht, außer flags (Punkt 3).
-- service_role (Edge Functions) und postgres behalten ihre Rechte.
-- Gilt für Objekte, die postgres anlegt (alle Migrationen laufen als postgres). Die Grundrechte von
-- supabase_admin kann nur Supabase selbst ändern; dieser Benutzer legt in public nichts an.
--
-- Achtung für künftige Migrationen: Auch Funktionen, die in RLS-Regeln oder in security-invoker-Funktionen
-- aufgerufen werden, brauchen ein ausdrückliches grant execute für anon/authenticated.
begin;

-- 1. Funktionen: PUBLIC-Recht gilt für alle Schemas (nur so lässt es sich entziehen), anon/authenticated in public
alter default privileges for role postgres revoke execute on functions from public;
alter default privileges for role postgres in schema public revoke execute on functions from anon, authenticated;
-- Schema extensions (pgcrypto, uuid-ossp gehören postgres): dort alter Zustand, sonst wären Funktionen neuer
-- oder aktualisierter Erweiterungen für niemanden außer postgres aufrufbar
alter default privileges for role postgres in schema extensions grant execute on functions to public;

-- 2. Tabellen und Sequenzen in public
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;

-- 3. flags: Restrechte entfernen (Migration 15 hat nur insert/update/delete entzogen); select bleibt
revoke truncate, trigger, references on public.flags from anon, authenticated;

-- 4. Einzige bestehende Sequenz, die noch offen war (Migration 19); geschrieben wird nur über mod_*-Funktionen
revoke all on sequence public.moderation_log_id_seq from anon, authenticated;

commit;
