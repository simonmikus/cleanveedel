-- Clean Veedel – Tests für den Wortfilter (Migrationen 20261202_6_wortfilter und _7_wortfilter_ganzwort)
-- Ausführen nach den Migrationen, z. B. im SQL Editor. Ändert keine Daten.
-- Bricht mit 'wortfilter test failed: …' ab, wenn ein Satz falsch eingestuft wird.
do $$
declare
  t record;
  bad text := '';
begin
  for t in select * from (values
    -- harmlos: muss durchgehen
    ('liegt seit Minuten da', false),
    ('Seit 10 minutes there is trash', false),
    ('Sperrmüll vor dem Haus, Schraubenmutter dabei', false),
    -- bekannte Grenze: "Nuten" (Fräsrillen) wird wie "Nutten" abgelehnt, weil doppelte Buchstaben einfach werden
    ('Prospekte vom Mongolei-Imbiss', false),
    ('Leere Packung Retardtabletten', false),
    ('Barsch-Verpackung am Rheinufer', false),
    ('Glasflaschen, z. B. Bier', false),
    ('Ein Penny-Beutel', false),
    ('', false),
    (null, false),
    -- beleidigend: muss abgelehnt werden
    ('Typisch Penner hier', true),
    ('SUPERPENNER', true),
    ('p e n n e r', true),
    ('P3NN3R', true),
    ('du nutte', true),
    ('alles nutten', true),
    ('n u t t e', true),
    ('mongo', true),
    ('deine Mutter', true),
    ('Drecksfotze', true),
    ('you retard', true),
    ('fick dich', true)
  ) as v(txt, expected)
  loop
    if public.has_blocked_words(t.txt) is distinct from t.expected then
      bad := bad || format(E'\n  %L: erwartet %s', t.txt, t.expected);
    end if;
  end loop;

  if bad <> '' then
    raise exception 'wortfilter test failed:%', bad;
  end if;
  raise notice 'wortfilter test ok';
end;
$$;

select 'wortfilter test ok' as ergebnis;
