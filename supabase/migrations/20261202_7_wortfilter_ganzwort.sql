-- Clean Veedel – Wortfilter: Begriffe nur als ganzes Wort (02.12.2026)
-- Korrigiert 20261202_6_wortfilter: Dort traf jedes Einzelwort auch als Wortteil.
-- Weil doppelte Buchstaben einfach werden, wurde "nutte" als "nute" verglichen und
-- traf "Minute"/"Minuten" – harmlose Meldungen wie "liegt seit Minuten da" wurden abgelehnt.
--
-- Neu: Spalte whole_word. Begriffe mit whole_word = true treffen nur als ganzes Wort.
-- Liste pflegen (im SQL Editor):
--   insert into public.blocked_words (term) values ('neueswort');                 -- auch als Wortteil
--   insert into public.blocked_words (term, whole_word) values ('wort', true);    -- nur als ganzes Wort
--   delete from public.blocked_words where term = 'wort';
-- Vor dem Eintragen mit harmlosen Sätzen prüfen, z. B.:
--   select public.has_blocked_words('liegt seit Minuten da');   -- muss false sein
-- Tests: supabase/tests/wortfilter_test.sql

-- 1. Neue Spalte
alter table public.blocked_words
  add column whole_word boolean not null default false;

-- 2. Prüfung: whole_word wie Wortfolgen behandeln (nur ganze Wörter)
create or replace function public.has_blocked_words(p text)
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
      -- Wortfolge oder whole_word: nur als ganze Wörter
      -- (norm und glued haben genau ein Leerzeichen zwischen den Wörtern und an den Rändern)
      when b.whole_word or position(' ' in b.term) > 0 then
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

-- 3. Begriffe, die als Wortteil harmlose Wörter treffen, nur noch als ganzes Wort:
--    "nutte" → "nute" (Minute, Minuten), "mongo" (Mongolei), "retard" (Retardtabletten, retardiert)
--    Mehrzahl eigens eintragen, weil sie als ganzes Wort sonst nicht trifft.
--    Bekannte Grenze: "nutten" wird als "nuten" verglichen und trifft auch "Nuten" (Fräsrillen).
update public.blocked_words
  set whole_word = true
  where term in ('nutte', 'mongo', 'retard');

insert into public.blocked_words (term, whole_word) values
  ('nutten', true), ('mongos', true), ('retards', true)
on conflict (term) do update set whole_word = true;
