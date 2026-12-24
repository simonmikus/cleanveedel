# Plan: Fotopfade ohne festes Pseudonym (Punkt 17)

Stand 24.12.2026, erst mit Simon abstimmen, dann bauen.

## Problem

Heute liegt jedes Foto unter `photos/<photo_key>/<zufall>.jpg`. `photo_key` gehört fest zu einem Konto und
ändert sich nie. Die Fotopfade sind öffentlich lesbar (Spalten `photo_path`, `before_photo_path`,
`after_photo_path` in `reports`, `cleanups`, `report_additions`, `cleanup_disputes`). Wer alle Pfade abfragt
und nach dem Ordner gruppiert, sieht alle Meldungen, Abhakungen, Ergänzungen und „Nicht sauber“-Fotos
eines Kontos mit Ort und Uhrzeit, also ein Bewegungsprofil. Name und E-Mail-Adresse bleiben unsichtbar.
Die Datenschutzerklärung (Abschnitt 5) nennt das heute offen.

Live geprüft (24.12.2026): 33 Fotos in 5 Ordnern, alle mit `owner_id`. Der Bucket ist öffentlich lesbar,
aber es gibt keine Regel zum Auflisten (nur zum Hochladen); Dateinamen erfährt man also nur über die Spalten.

## Ziel

Jedes Foto bekommt einen eigenen zufälligen Namen ohne Ordner: `photos/<zufall>.jpg`.
Ob ein Foto „eigenes“ ist, prüft die Datenbank nur noch über `storage.objects.owner_id`
(setzt Supabase beim Hochladen selbst aus dem Zugangsschlüssel, der Browser kann es nicht fälschen).

## Wo heute der Ordner geprüft wird (live)

| Stelle | Heute | Neu |
| --- | --- | --- |
| Storage-Regel „Eigene Fotos hochladen“ | 1. Ordner = `my_photo_key()` | angemeldet und Name = `<uuid>.jpg` ohne Ordner |
| `photo_ok(p, user)` (genutzt von `check_report_photo`, `add_to_report`, `dispute_cleanup`, `on_cleanup_insert`) | Ordner = `photo_key` und `owner_id` = Konto und noch nicht benutzt | nur `owner_id` = Konto und noch nicht benutzt |
| RLS `reports` „Mit Konto melden“ | Ordner = `my_photo_key()` | Teil streichen (der Trigger `report_photo_check` prüft über `photo_ok` ohnehin) |
| `account_delete_prepare` | `owner_id` oder eigener Ordner | bleibt (Ordner nur noch für alte Fotos) |
| `active_users`, `my_report_stats`, `route_points_preview` | schon `owner_id` bzw. nur „Datei vorhanden“ | bleibt |
| `orphan_photos` | Name egal | bleibt |

Browser: `CV.uploadPhoto` / `CV.uploadBlob` in `assets/cv.js` bauen den Pfad ohne Ordner; die Aufrufe in
`index.html` (4×) und `assets/route.js` (2×) geben `photo_key` nicht mehr mit. Nummer `?v=` erhöhen.
`photo_key` bleibt vorerst als Spalte und in `my_profile()` (alte Seitenstände im Zwischenspeicher).

## Ausrollen ohne Störung

1. Migration `_29` ausführen: Hochladen erlaubt **beides** (alter Ordner oder neuer Name), `photo_ok` ohne Ordner,
   RLS-Teil weg, Bucket nur JPEG. Alte Seiten (bis zu 10 Minuten im Zwischenspeicher) laufen weiter.
2. Edge Function `move-photos` deployen (Verify JWT aus) und einmal aufrufen. Erst weiter, wenn sie
   `failed: 0` meldet (sonst erneut aufrufen).
3. Seite mit neuen Pfaden mergen. Etwa eine Stunde später `move-photos` ein zweites Mal aufrufen
   (Fotos, die alte Seiten im Zwischenspeicher noch im Ordner abgelegt haben).
4. Frühestens eine Woche später Migration `_30`: nur noch Zufallsnamen beim Hochladen und in `photo_ok`.
   Sie bricht ab, wenn noch benutzte Fotos im Ordner liegen (dann `move-photos` aufrufen). Danach
   `move-photos` im Dashboard löschen. (Die Route lädt Fotos nach 48 h neu hoch, dann schon ohne Ordner.)

Probelauf 24.12.2026 gegen die Live-DB (zurückgenommen): Test bestanden, alle 33 Fotos ließen sich (per SQL
nachgestellt) verschieben, danach lief `_30` durch. Gefunden: 2 „Nicht sauber“-Einträge gelöschter Konten verweisen
auf Fotos, die es nicht mehr gibt (ohne Folgen, `_30` übergeht Ordner gelöschter Konten).

## Alte Fotos (Entscheidung Simon)

* **A, verschieben (gewählt, Simon 24.12.2026):** einmalige Edge Function (nur service_role, danach löschen, wie damals
  `einmal-fotos-loeschen`) verschiebt die 33 Dateien auf neue Namen und trägt die neuen Pfade in allen
  fünf Spalten nach. Reihenfolge je Foto: Datei verschieben, dann Verweise; wiederholbar, falls etwas abbricht.
  Das Aufräumen löscht verwaiste Fotos erst nach 3 Tagen, ein Zwischenstand schadet also nicht.
  Danach ist die Verknüpfung auch für alte Fotos weg, der Satz in der Datenschutzerklärung entfällt ganz.
  Vorher prüfen: Behält `move` die `owner_id`? Sonst gelten verschobene Fotos nicht mehr als eigene.
* **B, liegen lassen:** alte Fotos bleiben bis zur Löschung (spätestens 12 Monate) verknüpfbar;
  die Datenschutzerklärung sagt das für Fotos bis zum Umstellungsdatum.

## Was bleibt

* Upload-Zeit steht weiter im öffentlichen Abruf der Datei (Last-Modified); das entspricht ohnehin
  `created_at` der Meldung bzw. Abhakung.
* Paar-Regel, Punkte, Fake-Regeln hängen an `reporter_id`/`user_id`, nicht am Pfad: keine Änderung.

## Tests

* Neuer Test `fotopfade_test.sql`: fremde Datei wird abgelehnt (Melden, Abhaken, Ergänzen, „Nicht sauber“),
  eigene Datei ohne Ordner geht, doppelte Nutzung abgelehnt, Hochladen in fremden oder beliebigen Ordner
  abgelehnt, Name mit Ordner nach `_30` abgelehnt.
* Bestehende Tests (`abhaken`, `ergaenzungen_fake`, `zurueckstufen`, `aktiv_regel`, `konto_loeschen`,
  `meine_meldungen`) als Probelauf gegen die Live-DB.
* Seite: Melden mit Foto, Abhaken (Vorher/Nachher), Ergänzen, „Nicht sauber“, Route mit Fotos, am Handy.

## Unabhängig prüfen lassen

Storage-Regel, `photo_ok`, RLS `reports`, ggf. die Verschiebe-Funktion, Datenschutzerklärung DE/EN Abschnitt 5.
