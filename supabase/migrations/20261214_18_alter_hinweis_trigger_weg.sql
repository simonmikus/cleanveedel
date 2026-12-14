-- Clean Veedel – Migration 18: alten Hinweis-Trigger entfernen (Fund 1 der Sicherheitsprüfung, docs/pruefung-2026-12.md)
-- Entscheidung Simon, 14.12.2026.
--
-- Hintergrund:
--   * schema.sql (27.11.2026) legte den Trigger flag_after_insert an: Jeder Eintrag in flags zählt
--     reports.flag_count hoch, ab 3 wird eine offene Meldung ausgeblendet.
--   * Seit Migration _15 schreibt nur noch flag_fake() in flags und blendet selbst aus, wenn zwei andere Konten
--     (nicht der Melder) einen Fake-Hinweis gegeben haben. Der alte Trigger lief trotzdem weiter.
--   * purge_old_data() löscht alte Hinweise, flag_count blieb aber stehen. Über mehrere Runden (Hinweis →
--     beseitigt → zurückgestuft → wieder Hinweis) hätte so am Ende ein einzelnes Konto eine Meldung ausblenden können.
--
-- Änderung:
--   * Trigger flag_after_insert und Funktion on_flag_insert() entfernen. Die Regel steckt vollständig in flag_fake().
--   * flag_count bleibt als Spalte (restore_report() setzt sie weiter), wird einmalig auf die Zahl der vorhandenen
--     Hinweise gesetzt und von nichts mehr ausgewertet.
--   * Nichts wird wieder eingeblendet: Meldungen, die schon ausgeblendet sind, bleiben es
--     (Wiederherstellen wie bisher mit select public.restore_report('<id>');).

drop trigger if exists flag_after_insert on public.flags;
drop function if exists public.on_flag_insert();

update public.reports r
set flag_count = (select count(*) from public.flags f where f.report_id = r.id)
where r.flag_count is distinct from (select count(*) from public.flags f where f.report_id = r.id);

comment on column public.reports.flag_count is
  'Veraltet seit Migration 18: wird nicht mehr hochgezählt und nicht ausgewertet. Fake-Regel: flag_fake().';
