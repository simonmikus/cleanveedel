# Clean Veedel – Anweisungen für Claude Code

Meldekarte für Müll in Köln. Menschen melden Müll (ohne Konto), räumen ihn selbst weg
und haken ihn ab (mit Konto). Eine Heatmap zeigt, wo am meisten liegt.
Betreiber im Pilot: Simon (später ein Verein). Kommunikation mit Simon auf Deutsch.

## Arbeitsweise

- Vor dem Bauen Grundsatzfragen klären, höchstens eine Frage auf einmal. Kleinigkeiten nicht aufhalten.
- Nur nachweislich Getestetes als erledigt melden. Sagen, was getestet ist und was nicht.
- Sicherheitsregeln (RLS, Edge Functions, Punkte) und Impressum/Datenschutz zusätzlich unabhängig prüfen lassen.
- Kritik klar und kompakt, mit Umsetzungsvorschlag. Keine Beschönigungen.
- Kleine, nachvollziehbare Commits. Vor dem Push zeigen, was sich ändert.

## Feste Entscheidungen (nicht neu diskutieren ohne neuen Grund)

- Hosting: GitHub Pages (kostenlos), Repo öffentlich, Lizenz AGPL.
- Backend: Supabase (Free). Spamschutz: Cloudflare Turnstile. Laufende Kosten unter 5 € im Monat.
- Kein Framework-Zwang: statische Seite, Bibliotheken nur per CDN mit fester Version.
- Deutsch und Englisch, Smartphone zuerst, keine Cookies, kein localStorage für Tracking, keine Banner.
- Farben: Kölner Rot (#c8001a) und Weiß. Slogan im Yoda-Stil (Platzhalter: „Sauber dein Veedel werden wird.“).
- Melden ohne Konto, nur über die Edge Function `submit-report` (prüft Turnstile, Köln-Grenzen, Duplikate in 25 m / 24 h).
  Im Pilot keine Fotos bei Meldungen ohne Konto.
- Abhaken nur mit Konto und Vorher-Nachher-Foto.
- Punkte rechnet nur die Datenbank, nie der Browser.
- Pilotziel: 100 aktive Aufräumer drei Monate nach dem offiziellen Launch (Aufräum-Event Anfang Januar 2027).
  Aktiv = mindestens eine bestätigte Beseitigung im Monat.

## Öffentliche Konfiguration (darf ins Repo)

- Supabase Project URL: https://ifnouiasuwgcgjztgcrb.supabase.co
- Supabase Publishable Key: sb_publishable_DvQyYZBhYNmFQ4N99mSPpg_WU5LL071
- Turnstile Site Key: 0x4AAAAAAGV2JV4cDfDnco4k
- Website: https://simonmikus.github.io/cleanveedel/ (später https://cleanveedel.de)

## NIE ins Repo

service_role/secret key von Supabase, Turnstile Secret Key, `.env`-Dateien.
Der Turnstile Secret Key liegt nur als Edge-Function-Secret `TURNSTILE_SECRET` in Supabase.
Wird ein Schlüssel versehentlich committet: sofort bei Supabase/Cloudflare neu erzeugen.

## Dateien

- `index.html` – Karte (Leaflet 1.9.4 + leaflet.heat 0.2.0, OSM-Kacheln), Heatmap, Meldeformular mit Turnstile, DE/EN.
- `supabase/schema.sql` – Tabellen `profiles`, `reports`, `cleanups`, `flags`, View `leaderboard`, RLS, Storage-Bucket `photos`.
  Bereits in Supabase ausgeführt (27.11.2026). Änderungen ab jetzt als neue Migrationsdatei, nie das alte Skript erneut ausführen.
- `supabase/functions/submit-report/index.ts` – Edge Function, deployt, „Verify JWT“ aus.

## Stand (27.11.2026)

- Website ist unter simonmikus.github.io/cleanveedel/ erreichbar. Melden ist noch nicht auf dem Handy getestet.
- cleanveedel.de ist noch nicht mit GitHub Pages verbunden. Vorher klären, ob die Nameserver für
  E-Mail-Weiterleitung (kontakt@cleanveedel.de) auf Cloudflare umziehen – dann DNS nur einmal, bei Cloudflare, einrichten.

## Nächste Aufgaben

1. Meldefluss mit Simon auf dem Handy testen, Fehler beheben.
2. Punkte-Logik nach Simons Entscheidung umbauen (ersetzt die manuelle Bestätigung `verified`):
   - Punkte nur für das Beseitigen von Meldungen anderer Personen.
   - Dieselbe Kombination aus Melder und Beseitiger bringt nach dem ersten Mal keine weiteren Punkte,
     bis ausgeschlossen ist, dass es eine Fake-Kombination ist.
   - Die Prüfung soll automatisch laufen, mit KI-Unterstützung. Vorschlag ausarbeiten und mit Simon abstimmen,
     bevor gebaut wird (Kosten unter 5 €/Monat beachten).
3. Konten (Supabase Auth), Abhaken mit Vorher-Nachher-Foto, Profil mit Punkten.
4. `LICENSE` (AGPL-3.0) anlegen und Simon kurz erklären, was AGPL bedeutet.
5. Eigene Domain verbinden (CNAME-Datei, DNS, HTTPS erzwingen).
