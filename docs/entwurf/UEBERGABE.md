# Clean Veedel – Übergabe an Claude Code: Version 2 nach Entwurf

Stand: 29.11.2026. Repo: `simonmikus/cleanveedel`.

## Auftrag

Baue die Website als neue Version nach dem Entwurf in `docs/entwurf/`. Die drei `.dc.html`-Dateien sind Prototypen aus einem Design-Werkzeug: Sie zeigen Aufbau, Texte, Farben und Abläufe. Übernimm das Aussehen und Verhalten, nicht den Code selbst.

Arbeite auf einem eigenen Branch `version-2` und bring alles in **einem** Pull Request zusammen. Keine einzelnen Mini-Commits auf `main`. Melde am Ende nur, was du wirklich getestet hast, und nenne, was offen ist.

## Feste Entscheidungen (nicht neu diskutieren)

- Hosting kostenlos über GitHub Pages, Datenbank und Konten über Supabase, Spamschutz über Cloudflare Turnstile. Laufende Kosten unter 5 € im Monat.
- Repository öffentlich. Schlüssel (service_role, Turnstile Secret, .env) kommen nie ins Repo.
- Deutsch und Englisch. Smartphone zuerst. Keine Cookies, kein Cookie-Banner.
- Melden geht ohne Konto, nur über eine Serverfunktion mit Turnstile-Prüfung. Nur Meldungen im Raum Köln werden angenommen.
- Abhaken mit Konto nur mit Vorher-Nachher-Foto. Punkte berechnet nur die Datenbank. Wer die eigene Meldung abhakt, bekommt keinen Punkt.
- Nach drei Hinweisen auf Fake verschwindet eine Meldung.

## Neue Entscheidungen aus dem Entwurf (29.11.2026)

### Navigation
- Desktop: Leiste über die ganze Breite im Header. Punkte: Karte, So geht's, Rangliste, Fragen, Über uns, Kontakt, DE/EN, Anmelden.
- Smartphone: Menü-Knopf oben rechts. Das Menü öffnet sich **rechtsbündig als schmales Feld** (ca. 232 px), nicht über den ganzen Bildschirm.
- Smartphone: Beim Hineinzoomen in die Karte verschwindet die ganze Kopfzeile, beim Herauszoomen kommt sie zurück.

### Status-Knöpfe im Header
- Drei abgerundete Knöpfe unter der Navigation, später anklickbar für Details:
  - „[Zahl] Ecken diese Woche sauber“: grün `#1E7F4F`, weiße Schrift
  - „[Zahl] offene Stellen“: hellgrau `#F1EFED`, dunkle Schrift, roter Punkt
  - „[Zahl] Aufräumer aktiv“: helllila `#F0E9F7`, Schrift `#4B2370`, lila Punkt
- Desktop: leichter Schatten, beim Überfahren heben sie sich an, kleiner Pfeil rechts. Hintergrund der Zeile weiß.

### Karte
- Echte Karte mit OpenStreetMap (z. B. Leaflet). Hinweis „© OpenStreetMap-Mitwirkende“ muss sichtbar sein.
- Ein Tipp auf einen Punkt öffnet die Meldung (Desktop: Seitenleiste, Smartphone: Fenster von unten).
- Ein Tipp auf eine freie Stelle meldet neuen Müll, aber **erst ab einer Zoomstufe, auf der Straßen erkennbar sind** (Vorschlag: ab Zoom 16). Darunter erscheint „Näher heran“.
- Punkte nach Zustand:
  - offen: rot `#C8102E`, Zeichen „!“
  - ohne Konto markiert: grau `#6B7280`, Zeichen „?“
  - Depot (wartet auf Abholung): orange `#B45309`, eckig, Zeichen „D“
  - sauber: grün `#1E7F4F`, Haken. Bleibt einige Tage sichtbar, dann verschwindet der Punkt.
- Filter: Müll aktiv, „Gefahr“ sichtbar aber deaktiviert („später“).
- **Offen:** Die Heatmap fehlt im Entwurf. Vorschlag: beim Herauszoomen Heatmap, beim Hineinzoomen einzelne Punkte.

### Wegräumen und Punkte
- Auswahl, wohin der Müll kam: Tüte, Müllsack, öffentlicher Mülleimer, Depot zum Abholen.
- Mit Konto: „Mit Konto bestätigen · Punkte“ (mit Vorher-Nachher-Foto). Bei „Depot“ wird der Punkt orange statt grün.
- Ohne Konto: „Ohne Konto markieren“ macht den Punkt grau. Jemand mit Konto kontrolliert vor Ort mit Foto und bekommt die Punkte.
- Depot: Knopf „Wurde abgeholt“ macht den Punkt grün.
- Beim Bestätigen wählt man, für welches Veedel man punktet. Vorausgewählt ist das eigene Veedel aus dem Profil, als zweite Wahl das Veedel des Fundorts. Der Fundort wird immer gespeichert.

### Rangliste, Profil, Ehrung
- Rangliste nur für Veedel (bestätigte Beseitigungen der letzten 30 Tage). **Keine Rangliste für Personen.**
- Profil: Ecken, Punkte, was weggeräumt wurde (Tüte, Sack, Mülleimer, Depot), für welches Veedel gepunktet wurde.
- Haken im Profil „Bei der Jahres-Ehrung nennen“, standardmäßig **aus**. Ein- bis zweimal im Jahr werden die drei Engagiertesten vorgestellt, nur mit diesem Haken.

### Inhalte
- Slogan: „Zusammen für saubere Veedel.“
- „So geht's“: drei Schritte (Melden, Wegräumen, Bestätigen), erklärt an Ausschnitten der echten Karte.
- Fragen und Antworten: Texte aus dem Entwurf übernehmen (Konto, Depots, Markieren ohne Konto, Punkte). Eigene Frage stellen nur eingeloggt.
- Über uns: Text aus dem Entwurf. **Keine Partnerliste**, nur der Kasten „Partner werden“.
- Kontakt: Formular mit Auswahl Verbesserung, Feedback, Vernetzen, Sonstiges, dazu Name (freiwillig), E-Mail, Nachricht. Kein Konto nötig, Turnstile-Schutz.
- Fußzeile: Kontakt, Impressum, Datenschutz, Instagram (@cleanveedel).

### Marke
- Wortmarke kleingeschrieben in Montserrat: „clean“ Light (300) dunkelgrau `#3D3935`, „veedel“ Medium (500) rot `#C8102E`. Fließtext Inter.
- **Kein Bildzeichen.** Das Logo zeichnet Simon selbst, es kommt später.

## Achtung beim Bauen

- **Schriften selbst hosten.** Montserrat und Inter nicht von Google Fonts laden, sondern als Dateien ins Repo legen. Das Laden von Google-Servern überträgt die IP-Adresse und passt nicht zu „keine Cookies, datensparsam“.
- Die Kartenkacheln von OpenStreetMap übertragen ebenfalls die IP-Adresse an OSM. Das muss in die Datenschutzerklärung.
- Alle Zahlen im Entwurf sind Platzhalter `[ZAHL]`. Die Meldungen im Entwurf sind Beispiele und dürfen nicht live gehen.

## Tests vor dem Pull Request

1. Auf dem Handy: Menü öffnen und schließen, Zoom mit Kopfzeile, Melden per Tipp, Wegräumen mit und ohne Konto, Depot und Abholung.
2. Melden außerhalb von Köln wird abgelehnt.
3. Ohne Turnstile-Prüfung kann nichts gemeldet werden.
4. Eigene Meldung abhaken gibt keinen Punkt.
5. Keine Schlüssel im Repo, keine Anfragen an Google Fonts im Netzwerk-Tab.
