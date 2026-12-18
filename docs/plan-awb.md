# Plan: Depots beseitigen und AWB (Aufgabe 13)

Stand 03.12.2026, Teil B geändert 18.12.2026. Nur Plan, noch nichts gebaut. Bereits umgesetzt (Migration `20261203_10`):
Ein Depot bleibt offen, bis es beseitigt ist; die Regel „nach 30 Tagen automatisch erledigt“ ist gestrichen.
Depots werden nach 12 Monaten archiviert, nicht gelöscht.

## Heute

* Depot entsteht beim Abhaken mit „Depot zum Abholen“ (`cleanups.disposal = 'depot'` → `reports.status = 'depot'`).
* Im Fenster eines Depot-Pins (`#pinDepot`): Text, Link „Was ist ein Depot?“, Knopf „Abgeholt“ (`#pickupBtn`).
* `mark_picked_up(p_report)` (security definer): jedes angemeldete Konto darf jedes Depot als abgeholt markieren,
  Status wird `cleaned`, `cleanups.picked_up_at` gesetzt. Keine Punkte, **keine Tagesgrenze**.

## Teil A: Entsorgungshinweis beim Beseitigen (nach Freigabe des Textes bauen)

Ablauf: „Abgeholt“ antippen → im selben Fenster erscheint ein kurzer Hinweis und der Knopf
„Ja, richtig entsorgt“ (erst dieser ruft `mark_picked_up` auf) sowie „Abbrechen“. Kein neues Fenster.

Textvorschlag (von Simon freizugeben):

> **So entsorgst du richtig**
> * Normale Säcke mit Restmüll: in die eigene Restmülltonne oder zum Wertstoffhof der AWB.
> * Glas, Papier, Verpackungen getrennt in die passenden Container, wenn möglich.
> * Sperrmüll meldet man bei der AWB an oder auf www.awbkoeln.de/wilder-muell
> * Nichts Gefährliches anfassen (Spritzen, Chemikalien, Batterien): liegen lassen und der Stadt melden or auf www.awbkoeln.de/wilder-muell

> **How to dispose of it properly**
> * Ordinary bags of residual waste: your own residual-waste bin or an AWB recycling centre.
> * Glass, paper, packaging separately in the matching containers where possible.
> * Report bulky waste to the AWB at www.awbkoeln.de/wilder-muell
> * Don't touch anything dangerous (needles, chemicals, batteries): leave it and report it to the city or www.awbkoeln.de/wilder-muell

Offen: Ob Wertstoffhöfe Säcke aus Sammelaktionen kostenlos annehmen, mit der AWB klären, bevor der Text live geht.

**Fund (Vorschlag, eigene kleine Migration):** `mark_picked_up` hat keine Grenze. Ein einzelnes Konto
könnte alle Depots auf einmal „abholen“ und damit von der Karte nehmen. Vorschlag: höchstens 10 pro Tag
und Konto (wie „ohne Foto“), gezählt über `cleanups.picked_up_at`; dafür eine Spalte `picked_up_by` ergänzen.

## Teil B: AWB (nach dem Pilot, voraussichtlich ab März 2027, NICHT bauen)

Geändert 17.12.2026 (Entscheidung Simon): Die AWB bekommt **kein Konto**, sondern pro Depot einen geheimen Link in der Mail.
Mails mit Knöpfen an die Betriebshöfe sind mit der AWB grundsätzlich abgestimmt.

Voraussetzungen vor dem Bau: Empfängeradresse der AWB und rechtliche Prüfung der Datenweitergabe.

### Ablauf

1. Neues Depot → Mail an die AWB mit Ort, Zeit, Kategorien und dem geheimen Link.
2. Der Link öffnet eine Seite mit den Knöpfen „Abholung kommt“ und „Abgeholt“.
   **Erst der Knopf ändert etwas**, nie das Öffnen. Sonst haken Mail-Scanner, die Links vorab aufrufen, Depots ab.
3. „Abholung kommt“ → Pin blau, Fenster mit blauem Rahmen. „Abgeholt“ → Stelle sauber.

Kein Foto, keine Punkte, keine Wertung für die AWB. Die Punkte der Freiwilligen bleiben. Die Grenze von 10 Abholungen
pro Tag und Konto gilt hier nicht.

### Datenbank (neue Migrationsdateien)

1. Status: `alter type report_status add value 'pickup_scheduled'` (eigene Datei, weil neue Enum-Werte
   nicht in derselben Transaktion benutzt werden dürfen).
2. Tabelle `depot_links (report_id, token_hash, expires_at, created_at)`: Link lang und zufällig, nur als Hash gespeichert
   (wie bei Team-Routen), nur für dieses eine Depot, mit Ablaufdatum. RLS an, keine Rechte für die API.
   Schlüssel im Link hinter „#“, damit er in keinem Server-Protokoll landet.
3. Funktionen (security definer), die den Schlüssel prüfen statt eines Kontos: Depot ansehen (nur lesen),
   „Abholung kommt“, „Abholung fällt aus“ (zurück auf Depot), „Abgeholt“. Ungültig, abgelaufen und fremdes Depot
   geben dieselbe Antwort.
4. Blaue Depots ändert nur die AWB (über ihren Link), **Ausnahme: Admin** (`is_admin()`, Migration `20261218_19`).
   In der Datenbank erzwingen, nicht nur im Browser: `mark_picked_up`, Markieren, Fake, Reservieren, Zurücksetzen.
   Läuft der Link ab, ohne dass abgeholt wurde, wird das Depot wieder orange.
5. Lese-Policy, Rangliste, Statistik, Moderation (`mod_*`, `purge_old_data`) und die Zahl im Knopf „Depots“ kennen
   `pickup_scheduled` als Depot.
6. Tests `supabase/tests/awb_test.sql`: Öffnen ändert nichts; falscher, abgelaufener und fremder Schlüssel scheitern;
   normales Konto kann blaue Depots nicht ändern, Admin schon; keine Punkte; Endzeile „awb test ok“.

Entfällt gegenüber dem Stand vom 03.12.2026: Tabelle `awb_accounts`, Funktion `is_awb()`, eigene Rolle für AWB-Konten.

### Meldung an die AWB

* Übermittelt werden nur Ort, Zeit, Kategorien und der Link; nie Konto, Name oder Fotopfad.
* Versand über Resend (schon im Einsatz). Tagesgrenze des kostenlosen Tarifs beachten.

### Seite

* Pin blau mit „D“, Fenster mit blauem Rahmen, Text „Abholung durch die AWB geplant“, ohne Knöpfe (außer Admin).
* Eigene kleine Seite für den Link, ohne Anmeldung, groß und am Handy bedienbar.
* Erklärung in „Fragen“ (q2/a2) ergänzen, DE/EN.

### Rechtstexte und Prüfung

* `datenschutz.html` und `privacy.html`: Weitergabe an die AWB (Empfänger, Zweck, Rechtsgrundlage, welche Daten).
* Sicherheitsregeln (Link, Funktionen, Sperre) und Rechtstexte unabhängig prüfen lassen.

## Offene Fragen an Simon

1. Text für Teil A freigeben (oder ändern).
2. Teil B: Empfängeradresse der AWB und rechtliche Prüfung.
