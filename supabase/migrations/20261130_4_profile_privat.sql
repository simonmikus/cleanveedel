-- =====================================================================
-- Clean Veedel – Migration 4 (30.11.2026): Profile nur für die Person selbst
-- Bisher konnte jeder alle Anzeigenamen abrufen. Keine Funktion braucht das;
-- genannt wird nur, wer der Jahres-Ehrung zustimmt (Auswahl durch Simon).
-- =====================================================================
drop policy "Profile sind lesbar" on public.profiles;
create policy "Eigenes Profil lesen" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
revoke select on public.profiles from anon;
