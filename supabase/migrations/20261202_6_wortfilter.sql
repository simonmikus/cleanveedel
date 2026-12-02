-- Clean Veedel – Wortfilter für Meldungstexte (02.12.2026)
-- Meldungen mit Beleidigungen in der Beschreibung werden abgelehnt (Fehler 'wording').
-- Gilt für beide Wege: Edge Function (ohne Konto) und direktes Melden mit Konto.
--
-- Liste pflegen (im SQL Editor):
--   insert into public.blocked_words (term) values ('neueswort');
--   delete from public.blocked_words where term = 'wort';
-- Einzelwörter treffen auch als Teil eines Wortes ("penner" trifft "superpenner").
-- Begriffe mit Leerzeichen treffen nur als ganze Wortfolge ("deine mutter").
-- Keine harmlosen Wortteile eintragen (z. B. "arsch" trifft "Barsch", "mutter" trifft "Schraubenmutter").

-- 1. Liste der gesperrten Begriffe (nicht öffentlich lesbar)
create table public.blocked_words (
  term       text primary key check (term ~ '^[a-zäöüß]+( [a-zäöüß]+)*$'),
  created_at timestamptz not null default now()
);
alter table public.blocked_words enable row level security;
revoke all on public.blocked_words from anon, authenticated;

-- 2. Text vereinheitlichen: klein, 0→o 1→i 3→e 4→a 5→s 7→t @→a $→s,
--    alles andere als Buchstaben wird Leerzeichen, doppelte Buchstaben werden einfach
--    ("PEEENNNER" → "pener"), Ergebnis mit Leerzeichen am Rand.
create function public.wortfilter_norm(p text)
returns text
language sql
immutable
set search_path = public
as $$
  select ' ' || trim(regexp_replace(
           regexp_replace(
             regexp_replace(translate(lower(coalesce(p, '')), '013457@$', 'oieastas'),
                            '[^a-zäöüß]+', ' ', 'g'),
             '([a-zäöüß])\1+', '\1', 'g'),
           ' +', ' ', 'g')) || ' ';
$$;

-- 3. Prüfen, ob ein Text einen gesperrten Begriff enthält.
--    Auseinandergezogene Buchstaben ("p e n n e r") werden vorher zusammengefügt.
create function public.has_blocked_words(p text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  norm   text := public.wortfilter_norm(p);
  glued  text := '';
  tok    text;
  prev1  boolean := false;
begin
  if trim(norm) = '' then
    return false;
  end if;

  -- Einzelbuchstaben hintereinander zu einem Wort zusammenfügen
  foreach tok in array string_to_array(trim(norm), ' ') loop
    if length(tok) = 1 and prev1 then
      glued := glued || tok;
    else
      glued := glued || ' ' || tok;
    end if;
    prev1 := length(tok) = 1;
  end loop;
  glued := public.wortfilter_norm(glued);

  return exists (
    select 1 from public.blocked_words b
    where case
      -- Wortfolge: nur als ganze Wörter
      when position(' ' in b.term) > 0 then
        norm like '%' || public.wortfilter_norm(b.term) || '%'
        or glued like '%' || public.wortfilter_norm(b.term) || '%'
      -- Einzelwort: auch als Teil eines Wortes
      else exists (
        select 1 from regexp_split_to_table(trim(norm) || ' ' || trim(glued), ' ') w
        where w like '%' || trim(public.wortfilter_norm(b.term)) || '%'
      )
    end
  );
end;
$$;
revoke all on function public.has_blocked_words(text) from public, anon, authenticated;

-- 4. Vor jeder neuen Meldung prüfen (feuert vor report_before_insert, weil der Name alphabetisch vorher kommt)
create function public.on_report_wording()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if public.has_blocked_words(new.description) then
    raise exception 'wording';
  end if;
  return new;
end;
$$;
revoke all on function public.on_report_wording() from public, anon, authenticated;

create trigger report_0_wording
  before insert on public.reports
  for each row execute function public.on_report_wording();

-- 5. Startliste (bewusst ohne mehrdeutige Wörter wie "behindert", "opfer", "nazi", "arsch")
insert into public.blocked_words (term) values
  ('penner'), ('deine mutter'), ('deine mudda'), ('deinemutter'), ('deinemudda'),
  ('hurensohn'), ('huso'), ('hure'), ('nutte'), ('schlampe'), ('fotze'),
  ('wichser'), ('wixer'), ('arschloch'), ('missgeburt'), ('spast'), ('mongo'),
  ('vollidiot'), ('schwuchtel'), ('kanake'), ('neger'), ('nigger'), ('zigeuner'),
  ('heil hitler'), ('sieg heil'), ('ficken'), ('fick dich'), ('fuck'),
  ('bitch'), ('cunt'), ('asshole'), ('motherfucker'), ('retard')
on conflict do nothing;
