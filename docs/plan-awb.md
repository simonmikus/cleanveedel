# Plan: Depots beseitigen und AWB (Aufgabe 13)

Stand 03.12.2026. Nur Plan, noch nichts gebaut. Bereits umgesetzt (Migration `20261203_10`):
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

## Teil B: AWB (erst nach Zusage der AWB, NICHT bauen)

Ziel: Neue Depots mit Foto gehen automatisch an die AWB. Die AWB markiert ein Depot als „Abholung kommt“
(Pin blau, Fenster mit blauem Rahmen). Solche Depots kann nur die AWB beseitigen oder ändern.

### Datenbank (neue Migrationsdateien)

1. Status: `alter type report_status add value 'pickup_scheduled'` (eigene Datei, weil neue Enum-Werte
   nicht in derselben Transaktion benutzt werden dürfen).
2. Rolle: Tabelle `awb_accounts (user_id uuid primary key references auth.users, created_at)`. RLS an,
   **keine** Rechte für `anon`/`authenticated`; Einträge setzt nur Simon im SQL-Editor.
   Hilfsfunktion `is_awb()` (security definer, `stable`, liest `awb_accounts` für `auth.uid()`).
3. Funktionen (security definer, `revoke` von `public`, `grant` nur an `authenticated`):
   * `awb_schedule_pickup(p_report)`: nur wenn `is_awb()`, nur von `depot` nach `pickup_scheduled`.
   * `awb_unschedule(p_report)`: zurück auf `depot` (Abholung fällt aus).
   * `mark_picked_up(p_report)`: Depot mit `pickup_scheduled` nur wenn `is_awb()`, sonst Fehler `awb_only`.
4. Absicherung in der Datenbank, nicht nur im Browser: Trigger `before update or delete on reports` und
   `before insert on cleanups`, der jede Änderung an Meldungen mit `pickup_scheduled` ablehnt, wenn nicht `is_awb()`.
   Gilt auch für Fake-Markieren, Reservieren (Route) und Wortfilter-Korrekturen. Prüfen, ob `restore_report`
   und `purge_old_data` (laufen als Eigentümer) davon ausgenommen sein müssen.
5. Lese-Policy für `reports` um `pickup_scheduled` erweitern; Rangliste, Statistik und Zahl im Knopf „Depots“
   zählen `pickup_scheduled` als Depot.
6. Tests `supabase/tests/awb_test.sql`: normales Konto kann blaues Depot nicht abholen, markieren, reservieren
   oder abhaken; AWB-Konto kann; Nicht-AWB kann `awb_schedule_pickup` nicht aufrufen; Endzeile „awb test ok“.

### Meldung an die AWB

* Weg nach Wunsch der AWB (Antwort abwarten): E-Mail je neuem Depot, tägliche Sammel-Mail oder eine
  Liste, die AWB-Konten auf der Seite sehen. Die Liste braucht keinen neuen Dienst und kostet nichts;
  E-Mail bräuchte einen Versanddienst (Kosten und Datenschutz prüfen, Budget unter 5 €/Monat).
* Nur Depots mit Foto. Übermittelt werden Ort, Zeit, Kategorie, Foto; nie Konto, Name oder `photo_key`.
* Fotos können Personen oder Kennzeichen zeigen: vor der Weitergabe klären, ob die AWB das Foto wirklich
  braucht oder ob Ort und Anzahl Säcke reichen.

### Seite

* Pin blau mit „D“, Fenster mit blauem Rahmen, Text „Abholung durch die AWB geplant“; ohne Knöpfe für
  Nicht-AWB-Konten. AWB-Konten sehen „Abholung geplant“ / „Abgeholt“.
* Erklärung in „Fragen“ (q2/a2) ergänzen, DE/EN.

### Rechtstexte

* `datenschutz.html` und `privacy.html`: Weitergabe an die AWB (Empfänger, Zweck, Rechtsgrundlage, welche Daten),
  AWB-Konten als eigene Rolle. Unabhängig prüfen lassen.
* Sicherheitsregeln (Rolle, Trigger, Funktionen) unabhängig prüfen lassen.

## Offene Fragen an Simon

1. Text für Teil A freigeben (oder ändern).
2. Tagesgrenze für „Abgeholt“ (Vorschlag 10) als eigene kleine Aufgabe aufnehmen?
3. Teil B: nach Antwort der AWB den Meldeweg festlegen.
