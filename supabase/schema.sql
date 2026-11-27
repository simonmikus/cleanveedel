-- =====================================================================
-- Clean Veedel – Datenbank (Supabase)
-- Einmal im Supabase SQL Editor ausführen: SQL Editor → New query →
-- alles einfügen → Run. Nicht zweimal ausführen.
--
-- Grundsatz gegen Fake-Meldungen und Punkte-Betrug:
--   * Meldungen kommen NUR über eine Edge Function (prüft Turnstile),
--     nie direkt aus dem Browser. Darum gibt es keine Insert-Regel.
--   * Punkte rechnet nur die Datenbank aus, nie der Browser.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Profile
-- ---------------------------------------------------------------------
create table public.profiles (
  id           uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 2 and 30),
  created_at   timestamptz not null default now()
);

-- Profil automatisch bei der Registrierung anlegen
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  wished text := trim(new.raw_user_meta_data ->> 'display_name');
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    case
      when char_length(wished) between 2 and 30 then wished
      else 'Aufräumer ' || left(new.id::text, 6)
    end
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- ---------------------------------------------------------------------
-- 2. Meldungen
-- ---------------------------------------------------------------------
create type public.report_status as enum ('open', 'cleaned', 'hidden');

create table public.reports (
  id          uuid primary key default gen_random_uuid(),
  -- Nur Punkte im Raum Köln sind erlaubt
  lat         double precision not null check (lat between 50.83 and 51.09),
  lng         double precision not null check (lng between 6.77 and 7.17),
  category    text not null
              check (category in ('kleinmuell', 'sperrmuell', 'glas', 'sonstiges')),
  description text check (char_length(description) <= 500),
  photo_path  text,
  reporter_id uuid references public.profiles(id) on delete set null,  -- leer = ohne Konto
  status      public.report_status not null default 'open',
  flag_count  int not null default 0,
  created_at  timestamptz not null default now()
);

create index reports_status_idx on public.reports (status);


-- ---------------------------------------------------------------------
-- 3. Beseitigungen (nur mit Konto, Vorher-Nachher-Foto Pflicht)
-- ---------------------------------------------------------------------
create table public.cleanups (
  id                uuid primary key default gen_random_uuid(),
  report_id         uuid not null unique references public.reports(id) on delete cascade,
  user_id           uuid not null references public.profiles(id) on delete cascade,
  method            text not null
                    check (method in ('mitgenommen', 'auto', 'muelleimer', 'awb_gemeldet')),
  effort            text not null check (effort in ('gering', 'mittel', 'hoch')),
  note              text check (char_length(note) <= 300),
  before_photo_path text not null,
  after_photo_path  text not null,
  verified          boolean not null default false,  -- setzt nur die Moderation
  created_at        timestamptz not null default now()
);

create function public.on_cleanup_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Höchstens 20 Beseitigungen pro Person und Tag
  if (select count(*) from public.cleanups
      where user_id = new.user_id
        and created_at > now() - interval '1 day') >= 20 then
    raise exception 'Tageslimit für Beseitigungen erreicht';
  end if;

  -- Nur offene Meldungen können abgehakt werden
  update public.reports set status = 'cleaned'
  where id = new.report_id and status = 'open';
  if not found then
    raise exception 'Diese Meldung ist nicht mehr offen';
  end if;

  new.verified := false;
  return new;
end;
$$;

create trigger cleanup_before_insert
  before insert on public.cleanups
  for each row execute function public.on_cleanup_insert();


-- ---------------------------------------------------------------------
-- 4. Hinweise auf Fake-Meldungen (ab 3 Hinweisen verschwindet sie)
-- ---------------------------------------------------------------------
create table public.flags (
  report_id  uuid not null references public.reports(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  reason     text not null check (reason in ('fake', 'doppelt', 'unangemessen', 'schon_weg')),
  created_at timestamptz not null default now(),
  primary key (report_id, user_id)   -- eine Person, ein Hinweis pro Meldung
);

create function public.on_flag_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.reports
  set flag_count = flag_count + 1,
      status = case
                 when flag_count + 1 >= 3 and status = 'open' then 'hidden'::public.report_status
                 else status
               end
  where id = new.report_id;
  return new;
end;
$$;

create trigger flag_after_insert
  after insert on public.flags
  for each row execute function public.on_flag_insert();


-- ---------------------------------------------------------------------
-- 5. Punkte
--    Zählt nur bestätigte Beseitigungen, und nicht die eigener Meldungen
--    (sonst könnte man sich Punkte selbst erzeugen).
-- ---------------------------------------------------------------------
create view public.leaderboard as
select
  p.id,
  p.display_name,
  count(c.id) filter (
    where c.verified and r.reporter_id is distinct from c.user_id
  ) as points,
  count(c.id) filter (where not c.verified) as pending
from public.profiles p
left join public.cleanups c on c.user_id = p.id
left join public.reports  r on r.id = c.report_id
group by p.id, p.display_name;


-- ---------------------------------------------------------------------
-- 6. Zugriffsregeln (Row Level Security)
-- ---------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.reports  enable row level security;
alter table public.cleanups enable row level security;
alter table public.flags    enable row level security;

create policy "Profile sind lesbar" on public.profiles
  for select using (true);
create policy "Eigenes Profil ändern" on public.profiles
  for update to authenticated
  using (auth.uid() = id) with check (auth.uid() = id);

-- Meldungen: alle sehen offene und beseitigte, versteckte niemand.
-- Kein Insert/Update: Meldungen kommen nur über die Edge Function.
create policy "Meldungen sind lesbar" on public.reports
  for select using (status <> 'hidden');

create policy "Beseitigungen sind lesbar" on public.cleanups
  for select using (true);
create policy "Eigene Beseitigung eintragen" on public.cleanups
  for insert to authenticated
  with check (auth.uid() = user_id and verified = false);

create policy "Eigenen Hinweis geben" on public.flags
  for insert to authenticated with check (auth.uid() = user_id);
create policy "Eigene Hinweise lesen" on public.flags
  for select to authenticated using (auth.uid() = user_id);


-- ---------------------------------------------------------------------
-- 7. Fotos (max. 5 MB, nur Bilder)
--    Angemeldete laden nur in ihren eigenen Ordner hoch.
--    Fotos zu Meldungen ohne Konto lädt die Edge Function hoch.
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "Fotos sind lesbar" on storage.objects
  for select using (bucket_id = 'photos');
create policy "Eigene Fotos hochladen" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);
