-- Clean Veedel – Meldung erweitern und Fake auch bei Meldungen mit Foto (Entscheidung Simon, 04.12.2026)
--
-- A. Meldung erweitern („Hier liegt noch mehr“), nur mit Konto
--   * Bei offenen und markierten Meldungen (auch Gefahr). Kategorien/Gefahren hinzufügen, Zusatztext,
--     ein weiteres Foto. Nichts wird überschrieben: jede Ergänzung ist eine eigene Zeile in report_additions.
--     Änderungen an der Meldung selbst: Wird eine Gefahr ergänzt, wird reports.danger = true (bei Lebensgefahr
--     auch reports.deadly). Hat die Meldung noch kein Foto, wird das Foto der Ergänzung ihr Foto
--     (reports.photo_path, Entscheidung Simon 06.12.2026): Die Stelle lässt sich dann mit nur einem Nachher-Foto
--     abhaken (das Ergänzungsfoto ist das Vorher-Foto), und „Fake“ braucht zwei Konten. Das Foto bleibt auch
--     in der Ergänzung eingetragen; die Seite zeigt es nur einmal.
--   * Wortfilter gilt für den Text. Höchstens 20 Ergänzungen pro Konto in 24 Stunden. Keine Punkte.
--   * Öffentlich lesbar: Kategorien, Text, Foto, Zeitpunkt – nie das Konto. Das Konto (user_id) wird nur für
--     die Tagesgrenze gebraucht und nach 2 Tagen von purge_old_data() gelöscht (Migration _16).
--   * Eintragen nur über add_to_report() (keine Insert-Rechte auf die Tabelle).
--
-- B. Fake („Nichts da / Fake“)
--   * Meldung ohne Foto: unverändert, ein Konto reicht (Beseitigung kind = 'fake', ausgeblendet).
--   * Meldung mit Foto: neu über flag_fake(). Erst ein zweites, anderes Konto blendet sie aus.
--     Nach dem ersten Hinweis bleibt sie sichtbar. Wer die Meldung erstellt hat, zählt nicht (Fehler 'own').
--     Die Hinweise liegen in der vorhandenen Tabelle flags (reason = 'fake').
--     Zählt zur Tagesgrenze „ohne Foto und Fake zusammen höchstens 10“.
--     Für eine Route reservierte Stellen: wie beim Abhaken nur die reservierende Person (Fehler 'reserved').
--   * Bisher durfte jedes Konto direkt in flags schreiben (die Seite nutzt das nicht). Das wird entzogen,
--     sonst ließen sich Tagesgrenze und Melder-Regel umgehen.
--   * restore_report() stellt jetzt auch über flags ausgeblendete Meldungen wieder her und löscht deren
--     Fake-Hinweise (sonst würde ein weiterer Hinweis sie sofort wieder ausblenden).
--
-- C. photo_in_use(): ein Foto darf in der ganzen Datenbank nur einmal vorkommen (Meldung, Vorher/Nachher,
--    Ergänzung; ab Migration _16 auch „Nicht sauber“). Die Prüfung beim Abhaken nutzt sie ab _16.
--
-- Setzt 20261205_14 voraus. Test: supabase/tests/ergaenzungen_fake_test.sql

-- ---------------------------------------------------------------------
-- A1. Tabelle
-- ---------------------------------------------------------------------
create table public.report_additions (
  id          uuid primary key default gen_random_uuid(),
  report_id   uuid not null references public.reports (id) on delete cascade,
  user_id     uuid references public.profiles (id) on delete set null,   -- nur für die Tagesgrenze, nicht lesbar
  categories  text[] not null default '{}'
              check (array_position(categories, null) is null and categories <@ public.cv_categories()),
  note        text check (char_length(note) between 1 and 500),
  photo_path  text unique,
  created_at  timestamptz not null default now(),
  check (cardinality(categories) > 0 or note is not null or photo_path is not null)
);
create index report_additions_report_idx on public.report_additions (report_id, created_at);
create index report_additions_user_idx on public.report_additions (user_id, created_at) where user_id is not null;

alter table public.report_additions enable row level security;
revoke all on public.report_additions from anon, authenticated;
grant select (id, report_id, categories, note, photo_path, created_at) on public.report_additions to anon, authenticated;
-- Nur Ergänzungen zu Meldungen, die auch auf der Karte zu sehen sind (RLS von reports greift in der Unterabfrage)
create policy "Ergänzungen sichtbarer Meldungen sind lesbar" on public.report_additions
  for select using (exists (select 1 from public.reports r where r.id = report_id));

-- ---------------------------------------------------------------------
-- C. Foto schon irgendwo benutzt?
-- ---------------------------------------------------------------------
create function public.photo_in_use(p text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.reports where photo_path = p)
      or exists (select 1 from public.cleanups where before_photo_path = p or after_photo_path = p)
      or exists (select 1 from public.report_additions where photo_path = p);
$$;

-- Eigenes, wirklich hochgeladenes Foto im eigenen Ordner, noch nirgends benutzt.
-- Sperre je Foto bis Transaktionsende: zwei gleichzeitige Aufrufe (Ergänzung, „Nicht sauber“, Abhaken) können
-- dasselbe Foto nicht beide verwenden; der zweite wartet und sieht dann das benutzte Foto.
create function public.photo_ok(p text, p_user uuid)
returns boolean
language plpgsql
volatile
security definer
set search_path = public
as $$
begin
  if p is null then
    return false;
  end if;
  perform pg_advisory_xact_lock(hashtext('photo:' || p));
  return split_part(p, '/', 1) = (select photo_key::text from public.profiles where id = p_user)
     and exists (select 1 from storage.objects o
                 where o.bucket_id = 'photos' and o.name = p and o.owner_id = p_user::text)
     and not public.photo_in_use(p);
end;
$$;

-- Meldefoto: zusätzlich nicht als Ergänzungsfoto benutzt (vorher nur Vorher/Nachher geprüft)
create or replace function public.check_report_photo()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.photo_path is null then
    return new;
  end if;
  if new.reporter_id is null or not public.photo_ok(new.photo_path, new.reporter_id) then
    raise exception 'photo';
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------
-- A2. Ergänzen
-- ---------------------------------------------------------------------
create function public.add_to_report(p_report uuid, p_categories text[] default '{}',
                                     p_note text default null, p_photo text default null)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  uid  uuid := (select auth.uid());
  st   public.report_status;
  cats text[];
  txt  text := nullif(trim(coalesce(p_note, '')), '');
  a    public.report_additions;
  r    record;
begin
  if uid is null then
    raise exception 'login';
  end if;
  perform pg_advisory_xact_lock(hashtext('addition:' || uid::text));

  if (select count(*) from public.report_additions
      where user_id = uid and created_at > now() - interval '24 hours') >= 20 then
    raise exception 'limit';
  end if;

  select status into st from public.reports where id = p_report for update;
  if st is null or st not in ('open', 'marked') then
    raise exception 'not_open';
  end if;

  cats := public.cv_norm_categories(p_categories);   -- unbekannte Werte: 'category'
  if txt is not null and char_length(txt) > 500 then
    raise exception 'note';
  end if;
  if public.has_blocked_words(txt) then
    raise exception 'wording';
  end if;
  if p_photo is not null and not public.photo_ok(p_photo, uid) then
    raise exception 'photo';
  end if;
  if cardinality(cats) = 0 and txt is null and p_photo is null then
    raise exception 'empty';
  end if;

  insert into public.report_additions (report_id, user_id, categories, note, photo_path)
  values (p_report, uid, cats, txt, p_photo)
  returning * into a;

  update public.reports
  set danger     = danger or cats && public.cv_danger(),
      deadly     = deadly or cats && public.cv_deadly(),
      -- Nicht, solange ein anderes Konto die Stelle für eine Route reserviert hat: Die Route hat sie als
      -- „ohne Foto“ geplant und könnte sie sonst nicht mehr abhaken (needs_photo). Die Ergänzung bleibt.
      photo_path = case when exists (select 1 from public.reservations v
                                     where v.report_id = p_report and v.user_id <> uid and v.expires_at > now())
                        then photo_path else coalesce(photo_path, p_photo) end
  where id = p_report
  returning danger, deadly, photo_path into r;

  return json_build_object('id', a.id, 'report_id', a.report_id, 'categories', a.categories,
                           'note', a.note, 'photo_path', a.photo_path, 'created_at', a.created_at,
                           'danger', r.danger, 'deadly', r.deadly, 'report_photo', r.photo_path);
end;
$$;

-- ---------------------------------------------------------------------
-- B1. Fake-Hinweis bei Meldungen mit Foto
-- ---------------------------------------------------------------------
drop policy "Eigenen Hinweis geben" on public.flags;
revoke insert, update, delete on public.flags from anon, authenticated;

create function public.flag_fake(p_report uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  r   record;
  n   int;
begin
  if uid is null then
    raise exception 'login';
  end if;
  -- dieselbe Sperre wie beim Abhaken: die Tagesgrenze zählt beides zusammen
  perform pg_advisory_xact_lock(hashtext('cleanup:' || uid::text));

  if (select count(*) from public.cleanups
      where user_id = uid and kind in ('ohne_foto', 'fake') and created_at > now() - interval '1 day')
     + (select count(*) from public.flags
        where user_id = uid and reason = 'fake' and created_at > now() - interval '1 day') >= 10 then
    raise exception 'limit_nofoto';
  end if;

  select id, status, photo_path, reporter_id into r from public.reports where id = p_report for update;
  if r.id is null or r.status not in ('open', 'marked') then
    raise exception 'not_open';
  end if;
  if r.photo_path is null then
    raise exception 'no_photo';           -- ohne Foto: wie bisher als Beseitigung kind = 'fake'
  end if;
  if r.reporter_id = uid then
    raise exception 'own';
  end if;
  if exists (select 1 from public.reservations v
             where v.report_id = p_report and v.user_id <> uid and v.expires_at > now()) then
    raise exception 'reserved';
  end if;

  insert into public.flags (report_id, user_id, reason) values (p_report, uid, 'fake')
  on conflict do nothing;
  if not found then
    raise exception 'already';
  end if;

  select count(*) into n from public.flags
  where report_id = p_report and reason = 'fake' and user_id is distinct from r.reporter_id;
  if n >= 2 then
    update public.reports set status = 'hidden', marked_at = null where id = p_report;
    delete from public.reservations where report_id = p_report;
    return 'hidden';
  end if;
  return 'noted';
end;
$$;

-- ---------------------------------------------------------------------
-- B2. Wiederherstellen (nur im SQL Editor): select public.restore_report('<id>');
-- ---------------------------------------------------------------------
create or replace function public.restore_report(p_report uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  n_clean int;
  n_flag  int;
begin
  delete from public.cleanups where report_id = p_report and kind = 'fake';
  get diagnostics n_clean = row_count;
  delete from public.flags where report_id = p_report and reason = 'fake';
  get diagnostics n_flag = row_count;
  if n_clean = 0 and n_flag = 0 then
    raise exception 'not_fake';
  end if;
  update public.reports set status = 'open', cleaned_at = null, marked_at = null,
                            flag_count = (select count(*) from public.flags where report_id = p_report)
  where id = p_report and status = 'hidden';
end;
$$;

-- ---------------------------------------------------------------------
-- Rechte
-- ---------------------------------------------------------------------
revoke execute on function public.photo_in_use(text), public.photo_ok(text, uuid), public.check_report_photo(),
  public.add_to_report(uuid, text[], text, text), public.flag_fake(uuid), public.restore_report(uuid)
  from public, anon, authenticated;
grant execute on function public.add_to_report(uuid, text[], text, text), public.flag_fake(uuid) to authenticated;
