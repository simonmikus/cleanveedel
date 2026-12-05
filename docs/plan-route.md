# Plan: Routenfunktion (Entwurf, 02.12.2026)

Ziel: Aufräumer laufen mehrere gemeldete Stellen nacheinander ab und haken am Ende alles in einem Rutsch ab.
Stellen mit Foto 📷 sind in der Route hervorgehoben, weil dort ein Nachher-Foto nötig ist.

Status: **nicht gebaut**. Offene Fragen stehen unten und werden einzeln mit Simon geklärt.

## Entscheidungen (Simon, 02.12.2026)

* Abhaken **erst am Ende** der Route. Route und Fotos liegen bis dahin im **Zwischenspeicher des Browsers**
  (IndexedDB). Er wird nach dem Abschluss gelöscht und kommt in die Datenschutzerklärung (§ 8).
* Stellen einer gespeicherten Route werden für den Routeninhaber **reserviert**. Dafür ist eine kleine Tabelle
  in der Datenbank nötig. Öffentlich sichtbar ist nur „reserviert bis …“, nicht von wem.
* **Team-Routen**: Der Host lädt per Link ein. Mitglieder stimmen einmal zu und sammeln dann nur. Der Host hakt ab.
  Die Punkte der Route werden **gleichmäßig auf alle geteilt** (z. B. 2,5 Punkte). Der Host bekommt zusätzlich
  **Hostpunkte** für Organisation und Durchführung.
* **Reservierung** gilt bis Tagesende, höchstens 12 Stunden, dann automatisch frei. Andere Konten können die
  Stelle in der Zeit weder abhaken noch in eine eigene Route aufnehmen. Ohne Konto als weggeräumt markieren
  (grau) bleibt erlaubt.
* Bau in zwei Stufen: **Stufe 1** Route allein mit Zwischenspeicher und Reservierung. **Stufe 2** Team,
  Einladung, Aufteilung, Hostpunkte.

* **Navigation** nur auf der eigenen Karte (gerade Linien), kein Link zu Google Maps.
* **Auswahl**: Vorschlag im Umkreis, dann per Antippen anpassen.
* Route nur mit Konto (die Reservierung gehört einem Konto).

## Grundsätze (aus den festen Entscheidungen)

* Weg, Standort und Fotos bleiben im Browser. In der Datenbank liegen nur die Reservierungen. Es entsteht keine Bewegungsspur.
* Keine neuen Dienste, keine Kosten: Die Reihenfolge berechnet die Seite selbst, ohne Routing-Server.
* Abhaken am Ende nutzt genau die vier Wege aus Migration `20261202_8`. Punkte rechnet weiter nur die Datenbank.
* Abhaken braucht ein Konto. Die Route auch, weil die Reservierung an ein Konto gebunden ist (Frage 4 erledigt).

## Ablauf

1. **Route anlegen** (entschieden: Vorschlag + Anpassen): Auf der Karte „Route planen“ tippen und einen Umkreis
   wählen (z. B. 500 m, 1 km, 2 km um den eigenen Standort). Die Seite schlägt alle offenen, nicht reservierten
   Stellen darin vor, die nächsten zuerst. Per Antippen nimmt man Stellen heraus oder fügt weitere hinzu.
   Höchstens 20 Stellen, weil man pro Tag höchstens 20 abhaken kann (davon höchstens 10 ohne Foto).
   „Route speichern“ reserviert die Stellen.
2. **Reihenfolge:** Die Seite startet am eigenen Standort und geht jeweils zur nächsten Stelle
   (Nächster-Nachbar-Verfahren). Danach verbessert sie die Reihenfolge, indem sie Wegstücke tauscht, die sich
   kreuzen (2-opt). Bei 20 Stellen geht das sofort. Auf der Karte erscheinen gerade Linien, keine Straßen.
   Die Gesamtlänge wird angezeigt (Luftlinie).
3. **Unterwegs:** Die Liste zeigt die nächste Stelle groß. Der eigene Standort wird laufend angezeigt, aber
   nicht gespeichert. An jeder Stelle:
   * **Mit Foto 📷:** Das Meldefoto ist zu sehen. Ein Knopf „Nachher-Foto“ öffnet die Kamera.
   * **Ohne Foto:** Man wählt zwischen „Vorher-Foto, dann Nachher-Foto“ (Punkte), „Beseitigt“ und
     „Nichts da / Fake“ (beide ohne Punkte).
   * Außerdem bei jeder Stelle: wohin der Müll kam (Tüte, Müllsack …). Vorschlag: Die letzte Wahl wird
     übernommen, weil man auf einer Runde meist gleich entsorgt.
   * Stellen kann man überspringen.
4. **Abschluss:** „Route abschließen“ zeigt eine Übersicht: welche Stellen erledigt sind, welche Fotos fehlen.
   Ein Tipp lädt alle Fotos hoch und hakt alles nacheinander ab. Danach erscheint pro Stelle das Ergebnis:
   Punkt, kein Punkt, oder Fehler. Ein Fehler ist zum Beispiel, wenn jemand anderes die Stelle inzwischen
   abgehakt hat.

## Technik (Stufe 1)

* Neuer Bereich in `index.html`, auf dem Handy im Fenster von unten, am Desktop in der Seitenleiste.
* Standort: `navigator.geolocation.watchPosition`, nur solange die Route läuft, nie gespeichert.
* Navigation: nur die eigene Karte (entschieden) mit nummerierten Stellen, geraden Linien und eigenem Standort.
  Kein Link zu Google Maps, es geht nichts an Dritte.
* Zwischenspeicher: IndexedDB im Browser für Route, Fortschritt und Fotos. Fotos werden sofort nach der
  Aufnahme verkleinert (etwa 8 MB für 20 Stellen mit je zwei Fotos). Nach dem Abschluss oder Abbruch gelöscht.
* Reservierung: neue Migration mit Tabelle `reservations` (Stelle, Konto, Ablaufzeit), eindeutig pro Stelle.
  * Anlegen und Freigeben nur über Datenbank-Funktionen mit Konto, höchstens 20 gleichzeitig pro Konto.
  * Öffentlich lesbar nur Stelle und Ablaufzeit, nie das Konto.
  * Der Trigger beim Abhaken lehnt Stellen ab, die für ein anderes Konto reserviert sind.
  * Abgelaufene Reservierungen zählen nicht mehr. Ein bestehender Aufräum-Job kann sie zusätzlich löschen.
* Abhaken: dieselben Aufrufe wie heute (`saveCleanup`), nacheinander. Danach wird die Reservierung frei.
* Datenschutzerklärung DE und EN: § 8 (Speicher im Browser) und Reservierungen (welche Daten, wie lange).
  Unabhängige Prüfung von Migration und Texten wie bei den anderen Sicherheitsregeln.

## Risiken und Kritik

* **Neuladen oder Seite geschlossen:** durch den Zwischenspeicher abgefangen. Nicht abgefangen: Handywechsel,
  oder iPhone löscht den Speicher nach etwa 7 Tagen ohne Nutzung (für eine Route egal).
* **Grenzen 20/10 pro Tag** begrenzen die Route. Die Seite warnt schon beim Planen, nicht erst beim Abschluss.
* **Schlechtes Netz unterwegs:** kein Problem, hochgeladen wird erst beim Abschluss.
* **Gerade Linien** können über Gleise oder den Rhein führen. Die Reihenfolge ist trotzdem meist gut. Den
  genauen Weg sucht man selbst.
* **Reservieren und nicht hingehen:** begrenzt durch Tagesende/12 Stunden und höchstens 20 Stellen pro Konto.
  Seit der Sicherheitsprüfung (02.12.2026): 12 Stunden gelten ab der ersten Reservierung einer Stelle (erneutes
  Speichern verlängert nicht, danach 24 Stunden Sperre für dieses Konto), höchstens 40 verschiedene Stellen in
  24 Stunden, Ablaufzeit auf volle Stunde gerundet. Bleibt: viele Konten können zusammen viele Stellen blockieren
  (wie bei Fake-Meldungen; im Pilot beobachten).

## Offene Fragen

Stufe 1: alle entschieden.

Stufe 2 (Team), vor dem Bau klären:

* Hostpunkte: wie viele, und ab welcher Teamgröße und Stellenzahl?
* Gegen Punkte-Vermehrung mit Zweitkonten: Mindestgröße, höchstens eine Team-Route mit Hostpunkten pro Tag?
* Punkte als Kommazahl (2,5): Die Datenbank zählt bisher ganze Punkte. Das wird für Team-Routen umgestellt.

## Aufwand (Schätzung, Stufe 1)

Etwa 500–700 Zeilen in `index.html`, eine neue Migration (Reservierungen) mit Tests, Datenschutz DE/EN.
Danach Test im Browser und auf einem echten Handy draußen (GPS und Kamera lassen sich am Rechner nur teilweise
testen).

## Stufe 2: Team-Routen (gebaut 03.12.2026)

Entscheidung Simon (03.12.2026) ersetzt „Stufe 2 nicht bauen“. Umsetzung: Migration
`supabase/migrations/20261203_13_team_routen.sql`, Test `supabase/tests/team_routen_test.sql`,
Oberfläche in `assets/route.js` (Host: `teamBox`, Teilnehmende: `readTeamLink`/`renderTeam`).

* Jede gespeicherte Route hat einen Einladungslink `…/index.html#team=<Token>` (64 Hex-Zeichen, in der DB nur sha256).
  Der Token steht nur hinter `#`, wird sofort aus der Adresszeile entfernt und geht nur im POST-Body an die DB.
* Kurzerklärung vor dem Beitritt: „Gemeinsam sammeln: Der Routenhost macht die Fotos und hakt die Stellen ab.
  Punkte gibt es für alle Teilnehmenden mit Konto.“
* Ohne Konto: nur ansehen, nichts gespeichert. Mit Konto: beitreten (höchstens 20 Personen).
* Abhaken nur der Host (Trigger `cleanup_team_route`), je Stelle so lange wie ihre Reservierung.
* Punkte beim Abschluss (`finish_team_route`, Abbrechen, Freigeben oder Zeitplan nach Ablauf): pro Stelle 1 Punkt,
  geteilt durch alle berechtigten Teilnehmenden, pro Person abgerundet, Rest an den Host.
