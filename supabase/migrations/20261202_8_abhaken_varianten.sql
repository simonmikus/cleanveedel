-- Clean Veedel – Abhaken in vier Varianten (Entscheidung Simon, 02.12.2026)
--
--   Art        Meldung       Fotos beim Abhaken                       Punkte  Rangliste  „Ecken sauber“
--   fotos      egal          eigenes Vorher- und Nachher-Foto         ja      ja         ja
--   nachher    mit Foto      nur Nachher-Foto (Meldefoto = Vorher)    ja      ja         ja
--   ohne_foto  ohne Foto     keine                                    nein    nein       ja
--   fake       ohne Foto     keine, Meldung wird ausgeblendet         nein    nein       nein
--
-- Meldungen mit Foto dürfen nur mit Foto abgehakt werden (fotos oder nachher).
-- ohne_foto und fake: zusammen höchstens 10 pro Person und Tag.
-- Fake: eine Person reicht (Pilot). Die Meldung wird nur ausgeblendet (status hidden),
-- Simon kann sie im Dashboard prüfen und wiederherstellen.
--
-- Zusätzlich geschlossen: Meldefotos (reports.photo_path) dürfen nicht als eigene
-- Vorher-/Nachher-Fotos einer Beseitigung wiederverwendet werden.
--
-- Außerdem (nach unabhängiger Prüfung):
--   * Meldefoto muss wirklich hochgeladen, eigen und einmalig sein (sonst ließe sich
--     eine Meldung „mit Foto“ anlegen, die niemand abhaken kann).
--   * restore_report(): ausgeblendete Fake-Meldung sauber wiederherstellen (nur Simon).
--
-- Ausführen im SQL Editor nach 20261202_7. Tests: supabase/tests/abhaken_test.sql

-- ---------------------------------------------------------------------
-- 0. Vorab: Meldefotos dürfen nicht doppelt vorkommen (für den eindeutigen Index unten)
-- ---------------------------------------------------------------------
do $$
begin
  if exists (select photo_path from public.reports where photo_path is not null
             group by photo_path having count(*) > 1) then
    raise exception 'Abbruch: Es gibt Meldungen mit demselben Foto. Bitte erst klären: '
      'select photo_path, count(*) from reports where photo_path is not null group by 1 having count(*) > 1;';
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- 1. Tabelle
-- ---------------------------------------------------------------------
alter table public.cleanups
  add column kind text not null default 'fotos'
    check (kind in ('fotos', 'nachher', 'ohne_foto', 'fake')),
  alter column before_photo_path drop not null,
  alter column after_photo_path  drop not null,
  alter column disposal          drop not null;

alter table public.cleanups add constraint cleanups_kind_fields check (
  case kind
    when 'fotos'     then before_photo_path is not null and after_photo_path is not null and disposal is not null
    when 'nachher'   then before_photo_path is not null and after_photo_path is not null and disposal is not null
    when 'ohne_foto' then before_photo_path is null and after_photo_path is null and disposal is not null
    when 'fake'      then before_photo_path is null and after_photo_path is null and disposal is null
  end
);

-- ---------------------------------------------------------------------
-- 2. Trigger beim Abhaken
-- ---------------------------------------------------------------------
create or replace function public.on_cleanup_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r    record;
  home text;
  key  text;
begin
  perform pg_advisory_xact_lock(hashtext('cleanup:' || new.user_id::text));

  if new.kind is null or new.kind not in ('fotos', 'nachher', 'ohne_foto', 'fake') then
    raise exception 'kind';
  end if;

  -- Höchstens 20 Beseitigungen pro Person und Tag (alle Arten)
  if (select count(*) from public.cleanups
      where user_id = new.user_id and created_at > now() - interval '1 day') >= 20 then
    raise exception 'limit';
  end if;

  -- Ohne Foto und Fake: zusammen höchstens 10 pro Person und Tag
  if new.kind in ('ohne_foto', 'fake') and (
    select count(*) from public.cleanups
    where user_id = new.user_id and kind in ('ohne_foto', 'fake')
      and created_at > now() - interval '1 day') >= 10 then
    raise exception 'limit_nofoto';
  end if;

  select photo_key::text, stadtteil into key, home from public.profiles where id = new.user_id;
  if key is null then
    raise exception 'photo';
  end if;

  select id, status, stadtteil, reporter_id, created_at, photo_path into r
  from public.reports where id = new.report_id for update;
  if r.id is null or r.status not in ('open', 'marked') then
    raise exception 'not_open';
  end if;

  if new.kind in ('ohne_foto', 'fake') then
    -- Nur Meldungen ohne Foto dürfen ohne Foto abgehakt werden
    if r.photo_path is not null then
      raise exception 'needs_photo';
    end if;
    new.before_photo_path := null;
    new.after_photo_path  := null;
    if new.kind = 'fake' then
      new.disposal := null;
    elsif new.disposal is null then
      raise exception 'disposal';
    end if;

  else
    if new.disposal is null then
      raise exception 'disposal';
    end if;

    if new.kind = 'nachher' then
      -- Das Meldefoto ist das Vorher-Foto. Es muss wirklich hochgeladen sein.
      if r.photo_path is null
         or not exists (select 1 from storage.objects o
                        where o.bucket_id = 'photos' and o.name = r.photo_path) then
        raise exception 'no_report_photo';
      end if;
      new.before_photo_path := r.photo_path;
    else
      -- fotos: eigenes Vorher-Foto, wirklich hochgeladen, im eigenen Ordner
      if split_part(new.before_photo_path, '/', 1) <> key
         or not exists (select 1 from storage.objects o where o.bucket_id = 'photos'
                        and o.name = new.before_photo_path and o.owner_id = new.user_id::text)
         or exists (select 1 from public.reports x where x.photo_path = new.before_photo_path) then
        raise exception 'photo';
      end if;
    end if;

    -- Nachher-Foto: immer eigenes, wirklich hochgeladen, im eigenen Ordner, kein Meldefoto
    if new.after_photo_path is null
       or new.after_photo_path = new.before_photo_path
       or split_part(new.after_photo_path, '/', 1) <> key
       or not exists (select 1 from storage.objects o where o.bucket_id = 'photos'
                      and o.name = new.after_photo_path and o.owner_id = new.user_id::text)
       or exists (select 1 from public.reports x where x.photo_path = new.after_photo_path) then
      raise exception 'photo';
    end if;
  end if;

  -- Punkte-Veedel: nur das eigene (Profil) oder das des Fundorts, sonst Fundort
  if new.stadtteil is null
     or (new.stadtteil is distinct from home and new.stadtteil is distinct from r.stadtteil) then
    new.stadtteil := coalesce(r.stadtteil, home);
  end if;

  -- Bringt diese Beseitigung einen Punkt?
  --  * nur mit Fotos (fotos oder nachher)
  --  * nie für die eigene Meldung
  --  * Meldung ohne Konto: erst, wenn sie mindestens 12 Stunden alt ist
  --  * pro Paar aus Melder und Beseitiger nur einmal
  new.counts := case
    when new.kind not in ('fotos', 'nachher') then false
    when r.reporter_id = new.user_id then false
    when r.reporter_id is null then r.created_at <= now() - interval '12 hours'
    else not exists (
      select 1 from public.cleanups c join public.reports x on x.id = c.report_id
      where c.user_id = new.user_id and c.counts and x.reporter_id = r.reporter_id)
  end;

  update public.reports
  set status     = case
                     when new.kind = 'fake'       then 'hidden'
                     when new.disposal = 'depot'  then 'depot'
                     else 'cleaned'
                   end::public.report_status,
      cleaned_at = case when new.kind = 'fake' or new.disposal = 'depot' then null else now() end,
      marked_at  = null
  where id = new.report_id;

  new.created_at := now();
  new.picked_up_at := null;
  return new;
end;
$$;

-- Rechte: kind darf beim Eintragen mitgeschickt werden. Lesen braucht die Seite nicht,
-- daher bleibt öffentlich verborgen, welche Meldungen als Fake ausgeblendet wurden.
grant insert (kind) on public.cleanups to authenticated;

-- ---------------------------------------------------------------------
-- 2b. Meldefoto: wirklich hochgeladen, von der meldenden Person, nur einmal benutzt
-- ---------------------------------------------------------------------
create unique index reports_photo_path_uq on public.reports (photo_path) where photo_path is not null;

create function public.check_report_photo()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.photo_path is null then
    return new;
  end if;
  if new.reporter_id is null
     or not exists (select 1 from storage.objects o where o.bucket_id = 'photos'
                    and o.name = new.photo_path and o.owner_id = new.reporter_id::text)
     or exists (select 1 from public.cleanups c
                where new.photo_path in (c.before_photo_path, c.after_photo_path)) then
    raise exception 'photo';
  end if;
  return new;
end;
$$;

create trigger report_photo_check
  before insert on public.reports
  for each row execute function public.check_report_photo();

-- ---------------------------------------------------------------------
-- 2c. Fake-Meldung wiederherstellen (nur im SQL Editor / Dashboard):
--     select public.restore_report('<id>');
--     Löscht den Fake-Eintrag, sonst könnte die Meldung nie mehr abgehakt werden.
-- ---------------------------------------------------------------------
create function public.restore_report(p_report uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.cleanups where report_id = p_report and kind = 'fake';
  if not found then
    raise exception 'not_fake';
  end if;
  update public.reports set status = 'open', cleaned_at = null, marked_at = null
  where id = p_report and status = 'hidden';
end;
$$;

-- ---------------------------------------------------------------------
-- 3. Zahlen: ohne_foto nur bei „Ecken sauber“, fake nirgends
-- ---------------------------------------------------------------------
create or replace function public.get_stats()
returns json
language sql
stable
security definer
set search_path = public
as $$
  select json_build_object(
    'open',       (select count(*) from reports where status in ('open', 'marked')),
    'clean_week', (select count(*) from cleanups
                   where kind <> 'fake' and created_at > now() - interval '7 days'),
    -- aktiv = mindestens eine bestätigte Beseitigung (mit Fotos) in 30 Tagen
    'active',     (select count(distinct user_id) from cleanups
                   where kind in ('fotos', 'nachher') and created_at > now() - interval '30 days'),
    'reported',   (select count(*) from reports where status <> 'hidden'),
    'cleaned',    (select count(*) from cleanups where kind <> 'fake')
  );
$$;

create or replace function public.veedel_ranking()
returns table (stadtteil text, ecken bigint)
language sql
stable
security definer
set search_path = public
as $$
  select stadtteil, count(*) as ecken
  from cleanups
  where kind in ('fotos', 'nachher') and created_at > now() - interval '30 days'
  group by stadtteil
  order by ecken desc, stadtteil
  limit 10;
$$;

create or replace function public.my_profile()
returns json
language sql
stable
security definer
set search_path = public
as $$
  with me as (select (select auth.uid()) as uid),
  mine as (
    select c.*, c.counts as zaehlt
    from cleanups c, me
    where c.user_id = me.uid and c.kind <> 'fake'
  )
  select json_build_object(
    'display_name', p.display_name,
    'stadtteil',    p.stadtteil,
    'honor',        p.honor,
    'photo_key',    p.photo_key,
    'ecken',        (select count(*) from mine),
    'punkte',       (select count(*) from mine where zaehlt),
    'disposal',     coalesce((select json_object_agg(disposal, n)
                              from (select disposal, count(*) n from mine group by disposal) d), '{}'::json),
    'veedel',       coalesce((select json_agg(json_build_object('name', stadtteil, 'punkte', n) order by n desc)
                              from (select stadtteil, count(*) n from mine where zaehlt group by stadtteil) v), '[]'::json)
  )
  from profiles p, me
  where p.id = me.uid;
$$;

-- create or replace behält die Rechte. Zur Sicherheit trotzdem erneut festlegen.
revoke execute on function public.on_cleanup_insert(), public.get_stats(),
  public.veedel_ranking(), public.my_profile(), public.check_report_photo(),
  public.restore_report(uuid) from public, anon, authenticated;
grant execute on function public.get_stats(), public.veedel_ranking() to anon, authenticated;
grant execute on function public.my_profile() to authenticated;
