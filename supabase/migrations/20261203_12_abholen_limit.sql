-- Clean Veedel – Tagesgrenze für „Abgeholt“ bei Depots (Aufgabe 16, Entscheidung Simon 03.12.2026)
-- Bisher konnte jedes Konto beliebig viele Depots als abgeholt markieren und so von der Karte nehmen.
-- Neu: höchstens 10 Depots pro Konto und Berliner Kalendertag. Dafür wird gespeichert, wer abgeholt hat.
-- Die Zuordnung zum Konto wird nur für die Zählung am selben Tag gebraucht und danach von purge_old_data()
-- wieder gelöscht (Speicherbegrenzung; Befund der unabhängigen Prüfung).
-- Die Grenze gilt pro Kalendertag (Berliner Zeit), nicht für fortlaufende 24 Stunden (bewusst, wie „pro Tag“).
-- Ausführen im Supabase SQL Editor (als postgres) nach _11. Danach Test supabase/tests/abholen_test.sql.

-- Wer ein Depot als abgeholt markiert hat. Nicht öffentlich lesbar (keine Spaltenrechte für anon/authenticated).
-- Wird das Konto gelöscht, bleibt die Abholung bestehen, nur ohne Person.
alter table public.cleanups
  add column if not exists picked_up_by uuid references auth.users (id) on delete set null;

create index if not exists cleanups_picked_up_by_idx on public.cleanups (picked_up_by, picked_up_at)
  where picked_up_by is not null;

create or replace function public.mark_picked_up(p_report uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  tagesbeginn timestamptz := date_trunc('day', now() at time zone 'Europe/Berlin') at time zone 'Europe/Berlin';
begin
  if uid is null then
    raise exception 'login';
  end if;

  -- Gleichzeitige Aufrufe desselben Kontos nacheinander, sonst könnten parallele Klicks die Grenze überspringen
  perform pg_advisory_xact_lock(hashtext('pickup:' || uid::text));

  -- Gezählt werden Depots (nicht Zeilen): an einer Meldung können mehrere Beseitigungen hängen
  if (select count(distinct report_id) from public.cleanups
      where picked_up_by = uid and picked_up_at >= tagesbeginn) >= 10 then
    raise exception 'limit';
  end if;

  update public.reports set status = 'cleaned', cleaned_at = now()
  where id = p_report and status = 'depot';
  if not found then
    raise exception 'not_depot';
  end if;
  update public.cleanups set picked_up_at = now(), picked_up_by = uid where report_id = p_report;
end;
$$;

-- Rechte wie bisher: nur angemeldete Konten (create or replace behält sie, hier nur zur Sicherheit)
revoke execute on function public.mark_picked_up(uuid) from public, anon;
grant execute on function public.mark_picked_up(uuid) to authenticated;

-- purge_old_data() wie in Migration _10, ergänzt um das Löschen der Konto-Zuordnung bei Abholungen
-- vor dem heutigen Berliner Tag. Der Zeitplan läuft nachts (nach Berliner Mitternacht), die Zählung
-- für den laufenden Tag bleibt also vollständig.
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

  -- Wer ein Depot abgeholt hat: nur für die Tagesgrenze nötig, nach Ablauf des Tages löschen
  update cleanups set picked_up_by = null
  where picked_up_by is not null
    and picked_up_at < date_trunc('day', now() at time zone 'Europe/Berlin') at time zone 'Europe/Berlin';

  -- Nie beseitigt: nach 12 Monaten ganz löschen (daran hängen keine Punkte)
  delete from reports
  where status in ('open', 'marked', 'hidden') and created_at < now() - interval '12 months';

  -- Kontaktnachrichten nach 12 Monaten löschen
  delete from messages where created_at < now() - interval '12 months';
end;
$$;

revoke execute on function public.purge_old_data() from public, anon, authenticated;
