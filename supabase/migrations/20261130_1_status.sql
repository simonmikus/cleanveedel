-- =====================================================================
-- Clean Veedel – Migration 1/3 (30.11.2026): neue Zustände für Meldungen
-- Einzeln ausführen: Postgres erlaubt neue Enum-Werte erst nach dem Commit.
--   marked   = ohne Konto als weggeräumt markiert (grau, 72 h, dann wieder offen)
--   depot    = gesammelt, wartet auf Abholung (orange)
--   archived = beseitigt vor mehr als 30 Tagen, nur noch Statistik
-- =====================================================================
alter type public.report_status add value if not exists 'marked';
alter type public.report_status add value if not exists 'depot';
alter type public.report_status add value if not exists 'archived';
