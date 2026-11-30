-- =====================================================================
-- Clean Veedel – Migration 5 (30.11.2026): Kontakt mit mehreren Themen
-- Eine Nachricht kann mehrere Anliegen haben. Aus topic (ein Wert) wird
-- topics (Liste). Bestehende Nachrichten behalten ihr Thema.
-- Zusammen mit der Edge Function submit-report (Feld "topics") ausrollen.
-- =====================================================================
alter table public.messages drop constraint if exists messages_topic_check;
alter table public.messages
  alter column topic type text[] using case when topic is null then null else array[topic] end;
alter table public.messages rename column topic to topics;
alter table public.messages add constraint messages_topics_check
  check (topics <@ array['verbesserung', 'feedback', 'vernetzen', 'sonstiges']::text[]);
