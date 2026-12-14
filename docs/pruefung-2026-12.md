# Sicherheitsprüfung Dezember 2026

* **Datum:** 14.12.2026
* **Prüfer:** unabhängiger Agent (Claude), hat den Code nicht geschrieben
* **Branch:** `betrieb-lizenz-pruefung` (nichts geändert außer dieser Datei und dem neuen Prüfskript)

## Gegenstand

* Migrationen `20261203_13_team_routen`, `20261205_14_kategorien_abstand`, `20261205_15_ergaenzungen_fake`,
  `20261205_16_zurueckstufen` (live) und `20261212_17_routenpunkte_eigene_gefahr` (noch nicht ausgeführt).
  Frühere Migrationen und `supabase/schema.sql` nur, soweit für die Rechte nötig.
* `supabase/functions/submit-report/index.ts`, `assets/cv.js`, `assets/route.js`, `index.html`, `profil.html`
  nur zur Frage: Stehen Token oder geheime Werte in Logs oder Adressen?

## Methode: was wirklich gemacht wurde

| Art | Umfang | Stand |
|---|---|---|
| **Statisch gelesen** | Alle Funktionen, Trigger, Policies, Grants und Revokes aus 13–17, dazu die Rechte aus `schema.sql`, Migration 3, 4, 9, 12. Geprüft für die Rollen `anon` (ohne Konto) und `authenticated` (normales Konto). | erledigt |
| **Live mit `anon`** | 61 Anfragen an die öffentliche REST-Schnittstelle, nur mit dem öffentlichen Publishable Key, nur zufällige, nicht vorhandene UUIDs bzw. ungültige Tokens. 30 lesende GET, 23 RPC-Aufrufe, 8 Schreibversuche auf Tabellen. | erledigt, Ergebnis unten |
| **Rolle `authenticated` live** | nicht möglich (kein Testkonto, Captcha, kein SQL-Zugang) | **nicht geprüft** |
| **Prüfskript** | `supabase/tests/pruefung_2026_12_test.sql`: prüft die wichtigsten Aussagen mit echtem Rollenwechsel (`set local role authenticated` / `anon`). Teil 7 (Migration 17) läuft nur, wenn 17 ausgeführt ist, sonst Hinweis „Teil 17 übersprungen“. | **geschrieben, NICHT ausgeführt** |

Das Prüfskript ist noch nie gelaufen. Es kann Tippfehler oder falsche Annahmen enthalten. Erst nach Simons Okay
im SQL Editor ausführen (als postgres, alles wird per `rollback` zurückgenommen).

## Ergebnis der Live-Prüfung (anon)

Kein einziger Schreibversuch ging durch. Alle Ergebnisse wie erwartet.

| Prüfung | Anfragen | Ergebnis |
|---|---|---|
| Öffentliche Spalten lesbar (`reports.id`, `cleanups.id/demoted_at`, `report_additions.id/report_id`, `cleanup_disputes.id/cleanup_id`, `reservations.report_id/expires_at`) | 5 | 200, wie gewollt |
| Ausgeblendete Meldungen (`status=hidden`) | 1 | 200, leere Liste (RLS greift) |
| `flags` lesen | 1 | 200, leere Liste (RLS: anon sieht nichts) |
| Verborgene Spalten: `reports.reporter_id`, `reports.flag_count`, Filter auf `reporter_id`; `cleanups.user_id/counts/team_route_id/picked_up_by`; `report_additions.user_id`; `cleanup_disputes.user_id`; `reservations.user_id` | 10 | alle 401 „permission denied“ |
| Gesperrte Tabellen: `profiles`, `team_routes` (auch `token_hash`), `team_route_reports/members/shares/points`, `team_totals`, `team_pairs`, `reservation_log`, `messages`, `veedel_aktive`, `blocked_words` | 13 | alle 401 „permission denied“ |
| Schreib-RPCs ohne Konto: `add_to_report`, `flag_fake`, `dispute_cleanup`, `join_team_route`, `create_team_route`, `finish_team_route`, `mark_picked_up`, `reserve_reports`, `my_profile` | 9 | alle 401 „permission denied for function“ |
| Interne Funktionen: `team_route_by_token`, `team_route_settle`, `team_route_recount`, `cleanup_demote`, `restore_demotion`, `restore_report`, `mark_report`, `photo_ok`, `photo_in_use`, `cv_norm_categories` | 10 | alle 401 „permission denied for function“ |
| `team_route_info` mit ungültigem Token (64 Nullen, „abc“) | 2 | 400 „token“, nichts verraten |
| `route_points_preview`, `my_danger_reports` (Migration 17) | 2 | 404, Migration 17 ist live noch nicht da (erwartet) |
| Direktes Schreiben: POST `flags`, `report_additions`, `cleanup_disputes`, `team_route_members`, `reports`; PATCH `cleanups`, `reports`; DELETE `flags` | 8 | alle 401 „permission denied for table“ |

Nicht live aufgerufen, weil sie bei einer Lücke echte Daten ändern würden: `team_routes_maintain`, `purge_old_data`,
`refresh_veedel_aktive`, `release_reservations`. Für diese Funktionen liegen die Rechte statisch geprüft vor
(Revoke in 13 bzw. 16), und das Prüfskript fragt sie über `has_function_privilege` ab.

## Ergebnis der statischen Prüfung

Geprüft und in Ordnung (Stand Code, für `authenticated` nicht live bestätigt):

* **Rechte:** Jede neue Funktion aus 13–17 wird von `public`, `anon` und `authenticated` entzogen und nur gezielt
  freigegeben. Alle `security definer`-Funktionen haben ein festes `search_path`. Neue Tabellen haben RLS an und
  `revoke all`; lesbar sind nur ausgewählte Spalten, nie Konto-IDs.
* **Team-Routen:** Token nur als sha256 in der DB, nach Abschluss gelöscht. Beitritt nur mit gültigem Token, laufender
  Route, Konto und unter 20 Personen (Zeile gesperrt, danach erneut geprüft). Abhaken der Routen-Stellen nur durch den
  Host (Trigger `check_team_route`, gilt auch bei direktem Tabellenzugriff); `team_route_id` und `counts` können
  Konten nicht setzen. Punkte nur in `team_route_settle` beim Abschluss; `team_totals` ist für Konten nicht beschreibbar.
* **Fake mit Foto (`flag_fake`):** Melder wird abgelehnt und nicht mitgezählt, jedes Konto nur einmal, Ausblenden erst
  beim zweiten anderen Konto, Tagesgrenze gemeinsam mit Abhaken ohne Foto (gleiche Sperre), direktes Schreiben in
  `flags` entzogen. Gleichzeitige Aufrufe laufen über die Zeilensperre der Meldung nacheinander.
* **Zurückstufen (`dispute_cleanup`):** Beseitiger, Melder und alle Teilnehmenden der Team-Route werden abgelehnt;
  jedes Konto nur einmal; Pflichtfoto muss eigenes, unbenutztes Foto sein; Tagesgrenze 10 mit Sperre je Konto;
  `demoted_at` und `cleanup_disputes` sind für Konten nicht beschreibbar.
* **Ergänzen (`add_to_report`):** nur offene/markierte Meldungen, nur über die Funktion, nichts wird überschrieben
  (eigene Zeile), nur `danger`/`deadly` werden gesetzt; Foto nur eigenes, unbenutztes; Übernahme als Meldefoto nur,
  wenn kein anderes Konto die Stelle reserviert hat; Grenze 20 je 24 h mit Sperre je Konto.
* **Migration 17:** `route_points_preview` vergleicht nur mit dem eigenen Konto (eigene Meldung, eigene Reservierung).
  Ausgeblendete, archivierte und nicht vorhandene IDs ergeben alle 0, sind also nicht unterscheidbar. Ob eine Meldung
  von einem Konto oder ohne Konto stammt und von wem, lässt sich auch mit gezielten ID-Listen nicht ablesen.
  Fotopfade und Reservierungen sind ohnehin öffentlich. `my_danger_reports` liefert nur eigene IDs. Beide sind
  `security definer`, `stable`, `search_path = public`, ausführbar nur für `authenticated`.
* **Token und Geheimnisse in Browser und Edge Function:** Der Team-Token steht nur hinter `#` (geht nicht an Server
  und nicht in den Referer), wird beim Öffnen per `replaceState` aus der Adresszeile genommen und nur im POST-Body
  an die DB geschickt. Keine `console`-Ausgaben in `cv.js`/`route.js`. Die Edge Function loggt nur den HTTP-Status
  von Resend, keine Schlüssel, Tokens oder Mailadressen. Service-Role-Key und Secrets nur über `Deno.env`.

## Funde

Keine kritischen, hohen oder mittleren Funde.

| # | Schwere | Ort | Auswirkung | Umsetzungsvorschlag |
|---|---|---|---|---|
| 1 | niedrig | `schema.sql:131–151` (`on_flag_insert`, Trigger `flag_after_insert`) zusammen mit `purge_old_data` (`_16`:718–720) | Der alte Trigger aus der ersten Fassung läuft noch: Ab `flag_count` 3 blendet er eine offene Meldung aus, unabhängig von der Zwei-Konten-Regel in `flag_fake`. `flag_count` wird beim nächtlichen Löschen alter Hinweise nicht zurückgesetzt. Über mehrere Runden (Hinweis → beseitigt → 2 Tage → zurückgestuft → wieder Hinweis) könnte so am Ende **ein** Konto eine Meldung mit Foto ausblenden. Praktisch schwer, braucht zwei Zurückstufungen durch je zwei andere Konten. | In einer neuen Migration Trigger `flag_after_insert` entfernen (die Regel steckt jetzt vollständig in `flag_fake`) oder `flag_count` nur noch aus vorhandenen `fake`-Hinweisen zählen. Test ergänzen. |
| 2 | niedrig | `_16`:328–332 (`dispute_cleanup`) mit `_13`:111–112, 259 (`team_route_id … on delete set null`, Löschen nach 31 Tagen) | Der Ausschluss der Team-Teilnehmenden hängt an `cleanups.team_route_id`. Wird die Route nach 31 Tagen gelöscht, fällt er weg. Betrifft nur Stellen, die danach noch grün sind, also vor allem spät abgeholte Depots: Dann dürfen frühere Teilnehmende mitstimmen. Wer ein Depot abgeholt hat (`picked_up_by`), ist ebenfalls nicht ausgeschlossen. | Bewusst belassen (passt zum bekannten Randfall „spät abgeholtes Depot“) oder Zurückstufen nur erlauben, solange die Beseitigung höchstens 30 Tage alt ist. |
| 3 | Hinweis | `_15`:184 (`flags`) | Bei `flags` wurden nur insert/update/delete entzogen; `anon`/`authenticated` behalten u. a. `truncate`. Über die REST-Schnittstelle nicht erreichbar (live: Lesen leer, Schreiben 401), nur bei direktem SQL-Zugang relevant. | Bei Gelegenheit `revoke all on public.flags from anon, authenticated;` und danach `grant select` für `authenticated` (eigene Hinweise), wie bei den anderen Tabellen. |
| 4 | Hinweis | alle `security definer`-Funktionen, z. B. `_16`:553–662 (`get_stats`, `veedel_ranking`, `my_profile`, `purge_old_data` mit Tabellennamen ohne `public.`) | `search_path = public` ohne `pg_temp` am Ende: Theoretisch könnte eine temporäre Tabelle gleichen Namens vorgezogen werden. Über die REST-Schnittstelle kann niemand temporäre Tabellen anlegen, daher kein praktischer Angriff. | In künftigen Migrationen `set search_path = public, pg_temp` oder Tabellen immer mit `public.` schreiben. Kein Eilbedarf. |
| 5 | Hinweis | `_15`:166–170 (`add_to_report`) mit `_13`:593–608 | Ist die Reservierung einer Team-Stelle abgelaufen, die Route aber noch in der 2-Stunden-Nachfrist, übernimmt eine Ergänzung ihr Foto als Meldefoto. Der Host kann die Stelle dann nicht mehr „ohne Foto“ abhaken (`needs_photo`), nur mit Fotos. Kein Sicherheitsproblem, nur ein Ärgernis. | Bedingung um laufende Team-Routen erweitern (`team_route_reports` der nicht abgeschlossenen Route prüfen) oder so lassen. |
| 6 | Hinweis | `_16`:358 (`dispute_cleanup`) | Fehlerreihenfolge: `own` und `already` kommen vor der Fotoprüfung. Damit erfährt ein Konto durch Ausprobieren, ob es selbst als Teilnehmende/r einer Route zählt – das weiß es ohnehin. Kein Leck fremder Daten. | keiner |

## Bekannte, in CLAUDE.md bewusst belassene Risiken (keine neuen Funde)

* Zwei Konten (oder Zweitkonten) reichen für „Fake mit Foto“ und für „Zurückstufen“; Fake ohne Foto: ein Konto.
* Ergänzungsfoto „schützt“ eine Fake-Meldung ohne Foto.
* Team-Routen: Restpunkte für den Host (auch mit Zweitkonten, eigenen Meldungen, gesperrten Paaren), Beitritt kurz
  vor Abschluss, Host hakt erst nach der Nachfrist ab, öffentlicher Link verwässert Anteile, eine Foto-Beseitigung
  macht bis zu 20 Konten aktiv, Randfälle Zurückstufen nach Routenlöschung bzw. Wiederherstellen.
* Punkte-Vorschau: Paar-Regel, 12-Stunden-Regel und 24-h-Sperre bewusst nicht eingerechnet („bis zu“).
* Fotopfade mit festem `photo_key` (CLAUDE.md Punkt 17, Plan offen). Ergänzung aus dieser Prüfung: Mit 15/16 sind
  zwei weitere öffentlich lesbare Fotopfade dazugekommen (`report_additions.photo_path`, `cleanup_disputes.photo_path`).
  Damit lassen sich auch Ergänzungen und „Nicht sauber“-Meldungen derselben Person zuordnen; wer zurückgestuft wurde,
  sieht das Pseudonym der Meldenden. Das relativiert auch die Begründung in 17 („Paar-Regel nicht einrechnen, sonst
  Melder gruppierbar“): Meldungen mit Foto sind über den Pfad schon gruppierbar. Punkt 17 sollte vor dem Launch kommen.
* Zurückstufen und danach selbst abhaken (Notiz „nach dem Pilot ändern, wenn die Lücke wirkt“).

## Was noch fehlt

1. Prüfskript `supabase/tests/pruefung_2026_12_test.sql` nach Okay einmal ausführen. Erwartet: `pruefung_2026_12 test ok`
   (vor Migration 17 mit Hinweis „Teil 17 übersprungen“, danach erneut ausführen).
2. Nach Ausführen von Migration 17 die beiden Funktionen live mit `anon` gegenprüfen (erwartet: 401 statt 404).
3. Rolle `authenticated` live wurde nicht getestet. Die Aussagen dazu beruhen auf dem Lesen des Codes und, sobald
   ausgeführt, auf dem Prüfskript.

## Nachtrag 14.12.2026

- Fund 1 (alter Trigger `flag_after_insert`): behoben mit Migration `20261214_18_alter_hinweis_trigger_weg.sql`, Test `supabase/tests/hinweis_trigger_test.sql`, unabhängig gelesen (keine Funde). Noch nicht ausgeführt.
