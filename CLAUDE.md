# Clean Veedel – Anweisungen für Claude Code

Meldekarte für Müll in Köln. Menschen melden Müll (ohne Konto), räumen ihn selbst weg
und haken ihn ab (mit Konto). Eine Heatmap zeigt, wo am meisten liegt.
Betreiber im Pilot: Simon (später ein Verein). Kommunikation mit Simon auf Deutsch.

## Arbeitsweise

* Vor dem Bauen Grundsatzfragen klären, höchstens eine Frage auf einmal. Kleinigkeiten nicht aufhalten.
* Nur nachweislich Getestetes als erledigt melden. Sagen, was getestet ist und was nicht.
* Sicherheitsregeln (RLS, Edge Functions, Punkte) und Impressum/Datenschutz zusätzlich unabhängig prüfen lassen.
* Kritik klar und kompakt, mit Umsetzungsvorschlag. Keine Beschönigungen.
* Feste Regel für Texte (Simon, 16.12.2026): Zu viel Text schreckt ab. Sichtbar höchstens ca. 20 Wörter pro
  Antwort/Hinweis, Rest hinter ein i. Kleine Fenster scrollen nie.
* Kleine, nachvollziehbare Commits. Vor dem Push zeigen, was sich ändert.

## Feste Entscheidungen (nicht neu diskutieren ohne neuen Grund)

* Grundsatz (Entscheidung Simon, 04.12.2026): Es geht darum, wirklich Müll zu entfernen, nicht um die meisten Punkte.
  Punkte sind Motivation, keine Währung. Wer physisch mitgesammelt hat, zählt als aktiv, auch mit 0 Punkten
  (z. B. Teilnehmende einer Team-Route). Bei jeder neuen Regel prüfen: Hilft sie, mehr Müll zu entfernen, oder nur,
  mehr Punkte zu sammeln?
* Hosting: GitHub Pages (kostenlos), Repo öffentlich, Lizenz AGPL.
* Backend: Supabase (Free). Spamschutz: Cloudflare Turnstile. Laufende Kosten unter 5 € im Monat.
* Kein Framework-Zwang: statische Seite, Bibliotheken nur per CDN mit fester Version.
  Ausnahme Schriften: Montserrat und Inter liegen als Dateien im Repo, nie von Google Fonts laden.
* Deutsch und Englisch, Smartphone zuerst, keine Cookies, kein localStorage für Tracking, keine Banner.
* Design nach `docs/entwurf/` (Version 2, 29.11.2026): Rot #C8102E, Weiß, Wortmarke „clean“ (Montserrat 300, #3D3935)
  + „veedel“ (Montserrat 500, rot), Fließtext Inter. Slogan: „Zusammen für saubere Veedel.“ Bildzeichen ist da (05.12.2026), Quelle `assets/logo-neu/`: Header 3D mit Schatten, Fußzeile gefüllt rot mit weißer Outline, Standort-Knopf gefüllt rot. Favicon und App-Symbole (`favicon-cv-32.png`, `favicon-cv.svg`, `favicon.ico` im Wurzelverzeichnis; seit 18.12.2026 umbenannt statt `?v=`, weil Safari alte Favicons behält, `apple-touch-icon.png`, `icon-192/512.png`, SVG-Favicon) zeigen seit 18.12.2026 das 3D-Logo mit Schatten (Simon), Symbole weiß hinterlegt, Verweise mit `?v=2`; neu erzeugen per Chrome headless aus `cleanveedel-logo-3d-schatten.svg`. Anmeldefenster: Wort-Bildmarke (Bildmarke aus der Kopfzeile geklont). Standort-Punkt auf der Karte bleibt der rote gestrichelte Kreis (`.draft`), nie das Logo. Logo-Farben nur über `:root` (`--red`, `--logo-light`, `--logo-dark`, `--logo-shadow`).
* Kartenpunkte: offen rot „!“, ohne Konto als weggeräumt gesagt rot „?“ (seit Übergabe Version 6, A1, vorher grau), Depot orange eckig „D“, sauber grün „✓“ (bleibt 7 Tage, Entscheidung 03.12.2026).
  Gefahr rot-gelb gestreift mit „!“ im weißen Kreis, Lebensgefahr (Giftköder, Sturmschäden u. Ä.) zusätzlich mit
  schwarzem Totenkopf (SVG, kein Emoji) (Entscheidung 06.12.2026, ersetzt „gelb mit ⚠“): Vorrang vor „offen“
  und „?“ (Gefahr mit „?“: gestreift mit „?“ im Kreis; Lebensgefahr mit „?“: Totenkopf plus kleines „?“ unten links),
  zählt in Legende, Heatmap und Knopf „offen“ wie offene Stellen; „?“-Stellen zählen seit A1 auch in der Heatmap.
* Rangliste nur für Veedel, nie für Personen. Jahres-Ehrung nur mit Haken im Profil (Standard aus).
* Melden ohne Konto, nur über die Edge Function `submit-report` (prüft Turnstile, Köln-Grenzen, Duplikate in 10 m / 24 h,
  geändert 04.12.2026, damit beide Straßenseiten gemeldet werden können; echter Abstand, Fehler nennt die vorhandene
  Meldung → Knopf „Meldung erweitern“). Im Pilot keine Fotos bei Meldungen ohne Konto.
* Kategorien (Entscheidung 04.12.2026, Migration `20261205_14`): mehrere pro Meldung als Schnellknöpfe (`reports.categories`,
  feste Liste `cv_categories()`), Text bleibt optional. Kippen, Plastik, Papier/Pappe, Flaschen/Dosen, Glas, Sperrmüll,
  Sonstiges, Scherben, Gefahr (Scherben und Gefahr: Entscheidung 06.12.2026), dazu eigener Knopf „Giftköder /
  Lebensgefahr“ (Wert `lebensgefahr`, Totenkopf). `reports.danger` (Scherben, Gefahr, Lebensgefahr) und `reports.deadly`
  (Lebensgefahr) setzt nur die DB. Alte Meldungen: `categories = {category}`; `kleinmuell` bleibt nur für alte
  Meldungen. `category` bleibt als Hauptkategorie (erster Eintrag) für Team-Routen und ältere Seitenstände.
* Meldung erweitern (Entscheidung 04.12.2026, Migration `_15`): „Hier liegt noch mehr“ bei offenen/markierten Meldungen, nur mit
  Konto, nur über `add_to_report()`. Kategorien/Gefahren, Text, ein Foto; nichts wird überschrieben (Tabelle `report_additions`),
  einzig `danger`/`deadly` werden gesetzt. Wortfilter, max. 20/Tag pro Konto, keine Punkte. Konto nach 2 Tagen gelöscht.
  Ergänzung mit Foto bei Meldung ohne Foto (Entscheidung 06.12.2026): das Foto wird `reports.photo_path`, die Stelle
  gilt als „mit Foto“ (Abhaken nur mit Nachher-Foto, Fake braucht zwei Konten, Kamera-Symbol). Nicht, solange ein
  anderes Konto die Stelle für eine Route reserviert hat. Bekanntes Risiko (belassen): Ein Konto kann eine Fake-Meldung
  ohne Foto durch ein eigenes Ergänzungsfoto „schützen“, Ausblenden braucht dann zwei Konten.
* Zurückstufen (Entscheidung 04.12.2026, Migration `_16`): „Hier ist nicht sauber“ bei grünen Stellen, mit Konto, Pflicht-Foto,
  Text optional, nur über `dispute_cleanup()`, max. 10/Tag. Erst das zweite Konto stuft zurück; wer abgehakt hat (Team-Route:
  alle Teilnehmenden) und wer gemeldet hat, zählt nicht. Dann `cleanups.demoted_at`, Meldung wieder offen, Punkte abgezogen
  (Team: `team_route_recount`), zählt nicht mehr für Rangliste, Ecken, aktiv; nichts wird gelöscht. Pro Meldung höchstens eine
  gültige Beseitigung. Zurückgestufte Person: 24 h Sperre an dieser Stelle. Paar-Regel bleibt (gibt das Paar nicht frei).
  Wiederherstellen nur mit `select public.restore_demotion('<report-id>');`.
  Bekannte Randfälle (Prüfung 05.12.2026, belassen): Wird eine Team-Beseitigung erst nach Löschung der Route (31 Tage,
  z. B. spät abgeholtes Depot) zurückgestuft, bleiben die Team-Punkte stehen. Wird sie während der laufenden Route
  zurückgestuft und nach dem Abschluss wiederhergestellt, gibt es dafür keine Team-Punkte.
* Abhaken nur mit Konto (Entscheidung 02.12.2026, Migration `20261202_8`):
  Meldung mit Foto → nur Nachher-Foto (Meldefoto = Vorher), Punkte.
  Meldung ohne Foto → eigenes Vorher-Nachher-Foto (Punkte) oder ohne Foto als „beseitigt“ bzw. „Fake“ (keine Punkte,
  zusammen max. 10/Tag). Ohne Foto zählt nur bei „Ecken sauber“, nicht in der Veedel-Rangliste. Fake ohne Foto: eine Person
  reicht (Pilot), Meldung wird ausgeblendet (`hidden`). Fake mit Foto (Entscheidung 04.12.2026, Migration `_15`): über
  `flag_fake()`, erst das zweite, andere Konto blendet aus, der Melder zählt nicht; Hinweise in `flags` (direktes Schreiben
  entzogen), zählen zur Grenze 10/Tag. Fake-Knopf bei allen offenen Meldungen (mit Konto). Kartenpunkte mit Foto zeigen ein Kamera-Symbol.
* Route Stufe 1 (Entscheidung 02.12.2026, `assets/route.js`, Plan `docs/plan-route.md`): nur mit Konto, Stellen per
  Umkreis-Vorschlag + Antippen, max. 20, Reihenfolge im Browser (Luftlinie, nur eigene Karte, kein Google-Maps-Link).
  Gespeicherte Route reserviert die Stellen bis Tagesende, max. 12 h (andere Konten können nicht abhaken/reservieren,
  grau markieren ohne Konto bleibt erlaubt). Unterwegs bleibt alles im Browser (IndexedDB), am Ende wird alles abgehakt.
  Stufe 2 Team-Routen (Entscheidung 03./04.12.2026, ersetzt „nicht bauen“, Migration `20261203_13`): jede gespeicherte
  Route hat einen Einladungslink `#team=<Token>` (nie als `?`-Parameter; in der DB nur sha256, gilt solange die Route
  läuft). Mitmachen mit Konto, ansehen auch ohne (dann nichts speichern). Abhaken nur der Host (Trigger).
  Fenster schließen/wischen behält eine geladene Team-Route auf der Karte (Token nur im Arbeitsspeicher), Routensymbol
  öffnet sie wieder, „Route ausblenden“, Neuladen oder Ablauf verwirft sie (05.12.2026). Zahl der Teilnehmenden lädt
  beim Öffnen und alle 30 s neu.
  Punkte nur beim Abschluss durch die DB: pro Stelle 1 Punkt geteilt durch alle Teilnehmenden mit Konto außer
  Melder und bestehendem Paar, pro Person abrunden, Rest an den Host (Beispiel: 7 Punkte, 3 Personen →
  Host 3, die anderen je 2). Profil zeigt „an X Team-Routen teilgenommen“. Bekanntes Risiko (bewusst so belassen,
  Prüfung 03.12.2026): Host + Zweitkonten erzeugen Restpunkte für den Host; Beitritt kurz vor Abschluss teilt mit;
  hakt der Host erst mehr als 2 h nach Ablauf ab (Zeitplan hat abgeschlossen), punktet er allein.
  Weitere Risiken (Prüfung 04.12.2026, Regeln unverändert, offen für Simon): Über den Rest bekommt der Host auch
  bei eigenen Meldungen oder gesperrten Paaren Punkte (bis Teilnehmende − 1 pro Route); die Paar-Sperre greift auch
  bei 0 ganzen Punkten, Austreten/Entfernen gibt es nicht (öffentlich geteilter Link: Fremde verwässern Anteile);
  eine Foto-Beseitigung macht bis zu 20 Konten 30 Tage „aktiv“ (Pilotziel, Veedel-Aktive).
  Teilnehmende abgeschlossener Routen mit Foto-Beseitigung zählen 30 Tage als aktiv. Route/Teilnahme/Anteile nach
  31 Tagen gelöscht, dauerhaft nur `team_totals` (Punkte, Zahl Routen) und `team_pairs`.
  Karte und Route (Entscheidung Simon, 12.12.2026, Branch `verbesserungen-karte-route`):
  Routensymbol ist ein Schalter (`aria-pressed`, an = dunkel, aus = blass): blendet eigene Route und geladene
  Team-Route auf der Karte ein/aus, auch bei geschlossenem Fenster; einschalten öffnet das Fenster wieder. Fenster
  schließen beendet die Route nicht. Während der Planung heißt „aus“ verwerfen (noch nichts gespeichert).
  Planung am Handy: Fenster startet als schmale Leiste unten (Titel, Umkreis, Zahl der Stellen, „Weiter“), die ganze
  Karte ist frei; Antippen klappt auf, Berühren der Karte, X, Wischen oder ein Meter-Knopf klappt wieder zur Leiste.
  Startpunkt: die Stelle am nächsten am eigenen Standort, ohne Standort die nächste zur Kreismitte; unterwegs
  „Hier starten“ macht die angezeigte Stelle zu Stelle 1 und sortiert den Rest neu (Luftlinie, im Browser).
  Team-Teilnehmende sehen weiter die gespeicherte Reihenfolge.
  Punktehinweis „Diese Route bringt bis zu X Punkte“ nur aus der DB (`route_points_preview`, Migration `20261212_17`):
  zählt offene/markierte Stellen mit Meldefoto, nicht eigene, nicht für andere reserviert, Meldefoto wirklich im Storage;
  12-h-Regel (ohne Konto) und 24-h-Sperre nach Zurückstufen bewusst nicht geprüft (laufen bis Routenende ab, Prüfung
  13.12.2026). Stellen ohne Meldefoto = 0. Paar-Regel bewusst NICHT eingerechnet (Simon, 12.12.2026), sonst ließen sich Melder
  durch Ausprobieren gruppieren; Team-Teilung nur als Hinweis „bis zu“.
  Handy (bis 899 px): links und rechts neben der Karte je 18 px Streifen in Seitenfarbe, dort scrollt Wischen die Seite
  (entfallen seit „Karte als Hauptseite“, 15.12.2026: nichts mehr zu scrollen).
  Kopfzeile bleibt auch hineingezoomt stehen (Wunsch Simon, 13.12.2026; vorher klappte sie am Handy ab Zoom 15 weg).
* Gefahr bei der Behörde melden (Entscheidung Simon, 12.12.2026): Nach dem Melden einer Gefahr (Scherben, Gefahr,
  Lebensgefahr) zeigt das Pin-Fenster den Kasten „Auch bei der Behörde melden?“, später für die meldende Person per
  Knopf (mit Konto über `my_danger_reports()`, ohne Konto nur im selben Seitenaufruf). Lebensgefahr/Giftköder:
  Polizei 110 bzw. 0221 229-0; Gefahr: Ordnungsamt Einsatzleitzentrale 0221 221-32000, Notfall 110/112; Scherben und
  wilder Müll: „Sag's uns“ (https://sags-uns.stadt-koeln.de/, Kategorie „Wilder Müll“). Geprüft 13.12.2026 auf
  stadt-koeln.de (Produkt 20153, Artikel 73279) und sags-uns.stadt-koeln.de/kategorien; vor Launch erneut prüfen.
  Ort nur als Koordinaten + Veedel zum Kopieren (keine Adresssuche bei Dritten), nichts wird an Behörden gesendet.
  Seit 16.12.2026 ersetzt durch den Kasten „Auch hier melden?“ (s. „Hilfe & Nummern“).
* Willkommens-Box und Texte (Entscheidung Simon, 14.12.2026, Branch `texte-willkommen`): Kompakte Box über der Karte
  (Bauart wie „Depots richtig anlegen“, X 44 × 44 px), Titel, Satz, drei Schritte Melden/Wegräumen/Sehen, Konto-Satz,
  Knöpfe „Los geht's“ (schließt) und „So geht's“ (springt). Daneben Knopf „EN“/„DE“, schaltet die ganze Seite um.
  Ohne Scrollen sichtbar auf 360 × 640 und Desktop, DE und EN, höchstens ca. 60 % der Kartenhöhe, Fließtext ≥ 14 px;
  Texte nicht kürzen ohne Simon. Einmal pro Browser-Sitzung (sessionStorage `cv-welcome-seen`, kein Cookie, kein
  localStorage), nicht über `#team=`-Links, „?“-Knopf an der Karte öffnete sie wieder (seit 14.12.2026: Info-Knopf „i“, s. u.). Fokus in die Box, Esc/X/„Los
  geht's“ schließen und geben den Fokus zurück. heroText bleibt. Neue Fragen q5–q10 (Kartenpunkte, Gefahren,
  wohin mit dem Müll, Team-Route, warum kein Punkt, Meldung stimmt nicht), a1/a2/a4/about2 neu, Absatz `aboutFree`.
  DE-Texte wörtlich von Simon, EN sinngemäß.
* Fenster und Knöpfe nach Usability-Test 1 (Entscheidung Simon, 14.12.2026, Übergabe `uebergabe-version-4.md` Teil A,
  Branch `fenster-knoepfe`): Nach Melden, Abhaken, „Als weggeräumt markieren“ und „Hier ist nicht sauber“ schließt das
  Fenster selbst, die Stelle bleibt mittig, kurze Einblendung (verschwindet von allein, Dauer nach Textlänge). Das Fenster
  der neuen Stelle öffnet nach dem Melden nicht mehr (Tester hatte dort versehentlich „weggeräumt“ angetippt).
  Gefahr/Scherben/Lebensgefahr: danach ein kleines Fenster nur mit „Auch bei der Behörde melden?“ (aufgeklappt), ohne
  Wegräumen und Abhaken (`#p-pin.govonly`). Knopf „Ohne Konto markieren“ heißt „Als weggeräumt markieren“.
  Standort-Knopf (ändert 05.12.2026): Logo-Pin mit Kreis darunter, Strich von Ecke zu Ecke (Pin ausgespart), bis die Position wirklich da ist;
  bei Ablehnung bleibt der Strich, Hinweis `geoDenied`. Routen-Knopf: Linie gestrichelt, Zielfahne oben statt Kreis.
  „?“ wird Info-Knopf „i“: öffnet ein Overlay (`<dialog class="overlay">`, wiederverwendbar, Schließen per X, Klick
  daneben, Esc) mit Grundinfos und „So geht's“. Willkommens-Box erscheint weiter einmal pro Sitzung, aber nicht mehr per Knopf.
  Rahmen (Vorschlag, Simon entscheidet im PR): Standort rot, Route `--ink`, Info `--text`, je 2 px, Kontrast zur Karte ≥ 3,5 : 1.
  Leiste der vier Status-Knöpfe schmaler (Handy 32 px hoch, Karte 12 px höher). Standort, Route und Info sitzen unten
  rechts über der Quellenangabe (Simon, 14.12.2026; Schalter `TOOLS_BOTTOM_RIGHT`), über der Routen-Leiste am Handy
  angehoben (`--sheet-h`). Kasten „Tippe auf einen Punkt …“ mit X (nur für den Seitenaufruf).
* Willkommen, Fragen, Web-App, Klick-zum-Melden (Übergabe `uebergabe-version-4.md` Teil B, Branch `willkommen-faq-webapp`,
  15.12.2026, Vorschläge von CC, gemergt als PR #20; Willkommens-Box, Demo und Route-Regler seit Branch
  `willkommen-demo-ueberuns` geändert, s. u.): Willkommens-Box nur noch zwei Schritte Melden/Wegräumen, je mit
  kleinem „i“ (`.ibtn`, klappt einen Satz auf), „Sehen“ nur als Legende (rot offen, grün sauber), Konto-Satz steckt im „i“.
  Knöpfe „Los geht's“ (startet Demo) und „Überspringen“ (ersetzt „So geht's“ in der Box). Weiter einmal pro Sitzung
  (sessionStorage); dauerhaft ausblenden erst nach Simons Okay zum Browser-Speicher. Demo-Ablauf: 4 Schritte als Karte
  unten auf der Karte mit Attrappen-Punkten in der Kartenmitte, kein Aufruf an Supabase, Kartenklick meldet währenddessen
  nicht; auch aus dem Info-Overlay („Kurze Vorschau ansehen“). Fragen als Overlay (`#faqDlg`, Menüpunkt und `#fragen`
  öffnen es), alle zu, höchstens eine offen; Depot-Link öffnet q2 darin. Web-App: `manifest.webmanifest`, Symbole
  `assets/logo-neu/icon-192.png`/`icon-512.png` (aus dem roten Logo, weiß hinterlegt), kein Service Worker; Hinweis
  „Als App auf den Startbildschirm“ (Android/iPhone) aufklappbar im Info-Overlay. Papagei bei „So geht's“ max. 190 px,
  `pointer-events: none`. Route: Starterfrage „Möchtest du eine Route planen?“, Schieberegler (Stufen 50 m bis 2 km) mit
  Gehzeit bis zum Rand (80 m/Min.) statt 100/250/500, Erklärungen hinter „i“, „Route speichern“ fest am unteren Rand.
  Klick-zum-Melden (Experiment, Schalter `CLICK_TO_REPORT` in `index.html`): Klick unter Zoom 16 fliegt auf Zoom 18
  (`ZOOM_CLICK`, ca. 0,4 m/px), Klick ab 16 fragt „Hier Müll melden?“, erst „Ja“ öffnet das Melden; Punkte haben Vorrang,
  Doppeltipp zoomt (Klick wartet 300 ms). An: Kasten „Tippe auf einen Punkt …“ ausgeblendet; aus: alles wie vorher.
* Willkommen, Demo, Route, Über uns (Entscheidung Simon, 15.12.2026, Branch `willkommen-demo-ueberuns`, ersetzt Teile von
  Teil B): Willkommens-Box mit drei Zeilen (Nummer, fettes Stichwort, Halbsatz, „i“): „Melden“ – „Stelle antippen“,
  „Wegräumen“ – „mit Foto abhaken“, „Punkten“ – „mit Konto sammeln“; der ausführliche Satz steht nur hinter dem „i“
  (Texte wörtlich von Simon, EN Report/Clean up/Score). In der Box ist immer nur ein „i“ offen (alle drei passen am Handy
  nicht ohne Scrollen); Abstände eng, damit es auf 360 × 640 und 1280 × 800 mit offenem „i“ passt. Legende in der Box:
  offen, Gefahr, Depot, sauber; im Info-Fenster alle sieben Symbole der Kartenlegende. Die Symbole werden aus der
  Kartenlegende (`#mapLegend [data-lg]`) geklont, nie nachgebaut (`data-legend="open danger …"`, `clean:welLgClean`
  = kürzere Beschriftung). Demo „Kurze Vorschau“ mit echten Fenstern, 6 Schritte: Stelle antippen → „Müll melden“
  (Kategorien, dann Foto-Knopf hervorgehoben) → roter Punkt → Abhak-Fenster (Nachher-Foto hervorgehoben) → grün,
  Hinweis Punkte im Profil. Immer die Ansicht mit Konto, Hinweis „mit Konto“ (Simon). Nur Vorschau: Fenster `inert`,
  Attrappe `r.demo` lädt keine Fotos, kein Turnstile, keine Kamera, kein Upload, keine Anfrage an Supabase; X/Esc bricht
  ab und stellt das Fenster wieder her (`renderAuth`). Erklärtexte 16 px. Am Handy steht die Demo-Karte oben, das Fenster
  ist niedriger (52svh), die Stelle liegt im freien Streifen dazwischen. Route: kein Schieberegler mehr, Umkreis nur
  per Zoomen/Verschieben (Simon), Zeile „Umkreis ca. X m“ bleibt; Punkte-Erklärung (`rtPtsNote`) hinter „i“, offene
  „i“ bleiben beim Neuzeichnen offen. Kopfzeile: `scroll-padding-top: 0` am Handy entfernt (stammte aus der Zeit, als
  die Kopfzeile beim Zoomen wegklappte); Sprungziele landen jetzt überall unter der Kopfzeile (`--head-h` + 8 px).
  Über uns: Titel „Köln räumt selbst auf - Zesamme för subbere Veedel!“, Absätze about1–about4 wörtlich von Simon,
  klein und kursiv am Ende „Wir nutzen keine Cookies.“ (seit 18.12.2026 stattdessen in der Fußzeile, `noCookies`); `aboutFree` und das alte „Weil du dein
  Veedel liebst.“ entfallen. Ziel g3: „Enge Zusammenarbeit mit Organisationen und der Abfallwirtschaft“.
* Karte als Hauptseite, Abschnitte als Overlays (Entscheidung Simon, 15.12.2026, Variante A, Branch `karte-overlays`):
  Kein Seitenscrollen mehr. Die Karte füllt Breite und Höhe unter der Kopfzeile (100dvh − `--head-h`), Handy und
  Desktop; großer Titelblock (Hero) und Werkzeugleiste mit Legende über der Karte entfallen (Slogan als unsichtbare h1,
  Legende im Info-Fenster und in der Willkommens-Box). So geht's, Rangliste, Fragen, Über uns, Kontakt sind
  `<dialog class="overlay">` (`dlg-sogehts`, `dlg-rangliste`, `faqDlg`, `dlg-ueber`, `dlg-kontakt`), geöffnet über
  `openPage(name)`. Jedes hat seine Adresse (`#rangliste` usw.): Links und Direktaufrufe öffnen es, Zurück-Taste, X,
  Esc und Klick daneben schließen es und führen zur Karte; Wechsel zwischen Overlays ersetzt den Verlaufseintrag.
  `#team=` bleibt unberührt. Fußzeile entfällt. Impressum nur im Kontakt-Overlay (zusammen mit Mail, Instagram,
  Datenschutz); Datenschutz zusätzlich klein im Fenster „Müll melden“ und beim Anmelden/Registrieren (`.privnote`),
  nicht auf der Karte (Entscheidung Simon, 15.12.2026; bekanntes Restrisiko: am Handy 3 Tipps bis zum Impressum,
  Seitenaufruf mit OSM-Kacheln ohne dauerhaft sichtbaren Datenschutz-Link). Desktop: das Fenster (Melden, Pin, Route) schwebt
  rechts über der Karte (380 px), nur wenn etwas offen ist; Zoom-, Standort-, Routen- und Info-Knopf rücken dann
  nach links, eine verdeckte Stelle wird daneben geschoben, Routenkreis und Demo richten sich nach der freien Fläche.
  Papagei sitzt direkt hinter der Überschrift „So geht's“ in derselben Reihe (Wunsch Simon).
* Profil-Knopf und Fußleiste (Entscheidung Simon, 15.12.2026, Branch `profil-fussleiste`): Menüpunkt „Karte“ entfällt
  (Overlays schließen über X, Zurück-Taste, Esc und Klick aufs Logo). Profil-Knopf `#profBtn` unten links auf der Karte,
  44 × 44 px, 10 px Radius, weiß, feine rote Kontur, immer Personen-Symbol (seit 16.12.2026 schwarz wie Info, 34 px) (Simon, 15.12.2026, statt Anfangs-
  buchstabe; seit 16.12.2026 gefüllte Person im Kreisring nach Simons Vorlage, eigene SVG-Zeichnung): abgemeldet öffnet er „Anmelden“, angemeldet führt er zu profil.html; `aria-label` „Anmelden“/„Profil“ (EN „Sign in“/„Profile“).
  „Anmelden“ im Menü bleibt. Info-Knopf: „i“ mit Serifen wie das internationale Info-Zeichen (Simon, 16.12.2026). Ausgeblendet während der Demo und am Handy bei offenem unterem Fenster, über der
  Routen-Leiste angehoben wie die Knöpfe rechts. Fußleiste `#mapFoot` unter der Karte: 30 px, weiß, oben 1 px rote
  Linie, links Slogan in der Schrift der Wortmarke (Montserrat 500, 13 px, `--text`) „Zusammen für saubere Veedel.“ (EN „Together for clean Veedel.“), rechts „© OpenStreetMap“ mit
  Link; ersetzt die Leaflet-Quellenangabe. Platz für den iPhone-Rand (`env(safe-area-inset-bottom)`, `--foot-h`);
  passt die Zeile nicht, wird der Slogan ausgeblendet (`fitFoot()`), die Quellenangabe bleibt.
* Luftbild NRW (Entscheidung Simon, 16.12.2026, Branch `luftbild-nrw`): Knopf `#layerBtn` unter den Zoom-Knöpfen
  (Leaflet-Control oben rechts, `aria-pressed`, an = dunkel) schaltet zwischen Straßenkarte (OSM) und Luftbild um.
  Luftbild = amtliche Orthophotos Geobasis NRW (WMTS `wmts_nw_dop`, Raster `EPSG_3857_16`, TileMatrix = Zoom − 5)
  plus Straßennamen (`wmts_nw_dop_overlay`), Lizenz „Datenlizenz Deutschland – Zero 2.0“, kostenlos, kein Schlüssel,
  keine Cookies (geprüft 16.12.2026). Kacheln vom Land erst nach dem Umschalten; Wahl gilt nur für den Seitenaufruf
  (kein Speicher). Fußleiste zeigt dann „© Geobasis NRW“ (Link bezreg-koeln.nrw.de/geobasis-nrw) statt OSM.
  Datenschutzerklärung DE/EN Abschnitt 7 ergänzt (Stand 16.12.2026).
* Konto löschen (Entscheidung Simon, 16.12.2026, Branch `konto-loeschen`): im Profil Kasten „Konto löschen“, Fenster mit
  Liste, was gelöscht wird; Knopf erst aktiv nach Eintippen von „LÖSCHEN“ (Server prüft das Wort erneut, EN „DELETE“).
  Edge Function `delete-account` (Verify JWT aus, Person nur aus dem Zugangsschlüssel): `account_delete_prepare(uid)`
  (Migration `_18`, nur service_role) listet alle Fotos (owner_id oder eigener Ordner), löst Meldefoto/Ergänzungsfoto,
  löscht Ergänzungen nur mit Foto; Dateien über die Storage-API löschen (zwei Durchgänge), dann `deleteUser(uid, false)`;
  den Rest erledigen die Fremdschlüssel. Entscheidung A: alle Fotos werden gelöscht, auch das Meldefoto offener Stellen
  (Stelle gilt dann als ohne Foto). Abgehakte Stellen anderer mit diesem Meldefoto als Vorher-Foto bleiben (Punkte
  bleiben, Bild wird auf der Seite ausgeblendet). Bekannte Folgen (Prüfung 16.12.2026, belassen): Fake-Abhakung des
  gelöschten Kontos verschwindet, die Meldung bleibt ausgeblendet, `restore_report` geht dann nicht („not_fake“);
  wieder einblenden nur per Hand. Vom Konto abgehakte Stellen bleiben bis zur Archivierung grün ohne Abhakung.
  Erneute Anmeldung vor dem Löschen (Simon, 16.12.2026): Die Edge Function verlangt, dass die Anmeldung dieser
  Sitzung höchstens 15 Minuten her ist (JWT-Claim `amr`, nur Arten password/recovery/otp/magiclink/email/signup,
  nicht totp), sonst 403 `reauth`. Profil zeigt dann „Neu anmelden“: meldet ab, `index.html#anmelden` öffnet das
  Anmeldefenster, danach zurück zu `profil.html#loeschen` (sessionStorage `cv-return`, 10 Minuten gültig, nur dieses
  Ziel). Damit die Sperre hält, im Dashboard: „Secure password change“ an (sonst setzt ein gestohlener Schlüssel ein
  neues Passwort und meldet sich frisch an) und MFA/TOTP aus. Beides erledigt von Simon (16.12.2026), „Passwort
  vergessen“ danach live getestet (Mail kam, neues Passwort, Anmeldung klappt).
  Mails im Postfach (kontakt@): 12 Monate nach dem letzten Austausch, dann von Hand löschen (Simon, 16.12.2026,
  Datenschutz Abschnitt 6).
* Event-Box und Kölle putzmunter (Entscheidung Simon, 16.12.2026, Branch `event-putzmunter`):
  Event-Box über der Karte, Bauart wie der Depot-Kasten (X 44 × 44, kein Scrollen auf 360 × 640), Texte DE wörtlich
  von Simon, EN sinngemäß. Alles zum Event steht zentral in der Konstante `EVENT` in `index.html` (id, start/end mit
  Berliner Zeitverschiebung, Ort, Koordinaten, Texte DE/EN); neues Event = `EVENT` ersetzen mit neuer id, `null` blendet
  alles aus. Erstes Event: „Ein guter Start beginnt gemeinsam ❤️“ (EN „A good start begins together ❤️“, Herz als Emoji, Wunsch Simon 17.12.2026), So 10.01.2027, 13:00–15:30, Treffpunkt Helmholtzplatz,
  Ecke Nonniweg/Helmholtzstraße (OSM-Knoten 34028726, 50.95475 / 6.90432). Reihenfolge: beim ersten Besuch erst die
  Willkommens-Box, nach dem Schließen (oder nach der Vorschau über „Los geht's“) die Event-Box, nie beide zugleich;
  auch der Depot-Kasten blendet sie aus (gleicher Platz). Geschlossen bleibt sie für die Sitzung zu (sessionStorage
  `cv-event-closed` = Event-id), nicht über `#team=`-Links. Kalender-Knopf `#evBtn` links über dem Profil-Knopf öffnet sie
  wieder. „Im Kalender speichern“ erzeugt die .ics im Browser (TZID=Europe/Berlin mit VTIMEZONE, keine Anfrage).
  „Auf der Karte zeigen“ fliegt auf Zoom 17 und setzt einen Event-Pin (weißes Quadrat mit roter Kontur, Kalender,
  Datum darunter); am Handy schließt die Box dabei. Rückmeldung „Kurze Nachricht …“ führt zum Kontakt-Overlay
  (`#kontakt`), freiwillig. Ab `EVENT.end` (10.01.2027 15:30 Berliner Zeit) verschwinden Box, Knopf und Pin von selbst
  (auch bei offener Seite, Prüfung jede Minute und beim Zurückkehren in den Tab). Kleiner Papagei in der Box: Einzelbilder
  der „So geht's“-Animation (geklont, nicht nachgebaut), hüpft und flattert, bei `prefers-reduced-motion` still.
  Kein Logo von Kölle putzmunter. Bekannt: Am Handy (360 × 640) deckt die offene Box den Standort-Knopf ab (ca. 70 %
  der Kartenhöhe, Texte nicht gekürzt).
  Material (geändert 17.12.2026, Branch `material-awb`): Satz „Säcke gibt's kostenlos bei der AWB, auch ohne Aktion.“
  mit zwei Links „Material bestellen“ (`MAT_URL` = https://www.awbkoeln.de/putzmunter/material-bestellen, Bestellung
  ohne eigene Aktion) und „Größere Aktion anmelden“ (`REG_URL` = …/koelle-putzmunter/aktion-anmelden), neuer Tab,
  `rel="noopener"`; in q7 hinter dem „i“, unter den Schritten in „So geht's“ und beim Planen der Route hinter dem „i“,
  nicht im Depot-Kasten. In „Hilfe & Nummern“ (Block Müll) Zeile „Material holen“ (Bestellen). Die Zeile „Säcke abholen
  lassen“ (Mail an putzmunter@awbkoeln.de) ist entfallen (Simon, 18.12.2026). Handschuhe laut AWB zurzeit nicht lieferbar, daher nur „wenn vorrätig“.
  Mehr Luft (Simon, 17.12.2026): Willkommens- und Event-Box mit größerem Zeilenabstand; Kleingedrucktes der Event-Box
  durch eine Linie von den Knöpfen getrennt, 👉 vor dem Link „Kurze Nachricht …“. Willkommens-Box vereinzelt mit Emojis
  (👋 im Titel, 👇 vor den Schritten, sonst keine, damit sie wirken). Dafür darf die Willkommens-Box am Handy höher werden
  als 60 % (360 × 640: 51–69 %, je nach offenem „i“); sie schneidet nie mehr ab (vorher fehlten mit dem dritten „i“
  unten 14 px). Event-Box am Handy ca. 79 % (DE), deckt Standort-, Routen- und Kalender-Knopf ab, solange sie offen ist.
  Sicherheit: neue Frage q11 „Worauf muss ich beim Sammeln achten?“ (nach q6, Text wörtlich von Simon). Im Fenster
  „Müll melden“ steht „Nicht anfassen.“, sobald Scherben, Gefahr oder Giftköder/Lebensgefahr gewählt ist.
* Hilfe & Nummern, kurze Texte (Entscheidung Simon, 16.12.2026, Branch `hilfe-und-kurze-texte`):
  Menüpunkt „Hilfe & Nummern“ (EN „Help & numbers“), Overlay `dlg-hilfe` (`#hilfe`, `openPage("hilfe")`), Zeilen aus
  `HELP` in `index.html`. Drei Blöcke Müll (Kopflinie grau), Gefahr (orange), Notruf (rot); jede Zeile Name links,
  Aktion rechts, optional „i“, kein Fließtext; darunter klein „Clean Veedel ersetzt keinen Notruf.“ Externe Links neuer
  Tab, `rel="noopener"`. Sag's uns immer `https://sags-uns.stadt-koeln.de/report`.
  Jede Telefonnummer der Seite ist ein Knopf mit Rückfrage (`callDlg`: „{Nummer} anrufen?“, wer das ist, Fokus auf
  „Abbrechen“, erst „Anrufen“ ist der `tel:`-Link); Nummern zentral in `PHONES`. `format-detection telephone=no`,
  damit iOS Nummern im Text nicht selbst verlinkt.
  Gefahr melden: Wer „Gefahr“ oder „Giftköder / Lebensgefahr“ wählt, sieht zuerst nur „Akute Gefahr? Notruf 112“ und
  „Weiter melden“ (einmal pro Formular; Scherben nicht). „Scherben, Spritzen“ im Overlay startet die nächste Meldung
  mit „Gefahr“.
  Nach jedem Melden (nicht nur Gefahr) kleines Fenster „Auch hier melden?“ mit höchstens zwei Zeilen je nach
  Kategorie (Lebensgefahr → Polizei 110/0221 229-0; Gefahr → Ordnungsamt/112; Scherben → „Nicht anfassen.“ + Sag's uns;
  Sperrmüll → Sag's uns; sonst „Viel Müll?“ + Sag's uns), dazu „Alle Nummern“, „Ort kopieren“, „Nein danke“.
  Für die meldende Person später per Knopf im Pin-Fenster: mit Konto Gefahr-Meldungen aus der DB
  (`my_danger_reports`), alle anderen nur im selben Seitenaufruf (kein Browser-Speicher, keine Migration).
  Depot-Kasten: drei Zeilen „Säcke zuknoten / Wege frei lassen / kein Sperrmüll, nichts Gefährliches“, „i“ öffnet
  „Hilfe & Nummern“. Fragen: q9 entfällt (in q4), a5 ist die Legende (geklont, kurze Beschriftungen `lgMarkedS`,
  `lgPhotoS`), lange Teile hinter dem „i“ (`data-info`, Listen als Array).
  Kopfzeile: enge Stufe 900–1279 px, noch enger 900–1099 px, damit sechs Menüpunkte in eine Zeile passen.
* Gefahr-Zeilen in „Hilfe & Nummern“ (Simon, 18.12.2026, Branch `hilfe-gefahr-symbole`): Symbol vor dem Namen
  (eigene SVG in `HICO`, kein Emoji): „Scherben, Spritzen“ Biogefahr, „Giftköder“ Totenkopf (`SKULL_SVG`),
  „Blindgänger, Munition“ Explosion. Die Knöpfe im Block Gefahr haben einen schwarz-gelben Warnrand (`.hact.hz`).
  „Scherben, Spritzen“: Knopf „Gefahr melden“, „Nicht anfassen. Verletzungs- und Infektionsgefahr.“ hinter dem „i“.
  Im Fenster „Müll melden“ steht bei Scherben oder Gefahr „Nicht anfassen. Verletzungs- und Infektionsgefahr.“,
  bei nur Giftköder/Lebensgefahr weiter „Nicht anfassen.“
  Block Müll: „Bestellen“ und „Anmelden“ mit grünem Rahmen (`.hact.g`), „Wertstoff-Center“ mit gelbem (`.hact.y`).
* Moderation (Entscheidung Simon, 17./18.12.2026, Branch `moderation`, Migration `20261218_19`, `assets/moderation.js`):
  Rollen in `staff_roles`: Admin (nur Simon, einmalig per SQL, Abfrage nicht im Repo) und Moderatoren (ernennt der Admin
  in der Anwendung über die E-Mail-Adresse). Kein TOTP. Ernennen, Entfernen und endgültig löschen nur mit
  Anmeldung von höchstens 15 Minuten (`amr`). Der letzte Admin kann sich nicht entfernen; löscht er sein Konto, ist die Rolle weg.
  Moderatoren moderieren nichts Eigenes, der Admin schon (gemeldet, abgehakt, Team-Route mitgemacht; Teilnahme nach 31 Tagen nicht mehr bekannt).
  Jede Aktion nur über `mod_*`/`staff_*`, mit Grund, genau ein Eintrag in `moderation_log` (Fotopfade nie, 12 Monate).
  Ausblenden ist der Standard statt Löschen, Punkte bleiben; `report_hidden` merkt den vorherigen Status.
  Foto entfernen und endgültig löschen nur über die Edge Function `moderate` (Verify JWT aus, erst Datei, dann Verweis).
  Schalter `community_reset_enabled` (`app_settings`): aus = zwei Konten stufen nicht mehr zurück, Hinweise nur in die
  Prüfliste. Zusätze gegenüber der Übergabe: „Hinweise verwerfen“ (`mod_dismiss`) und Grund „Geprüft, in Ordnung“,
  sonst blieben geprüfte Stellen ewig in der Prüfliste. Abhakungen sind nur noch zu Stellen öffentlich lesbar, die auf der
  Karte sind (auch archivierte nicht mehr). Der alte Zähl-Trigger `flag_after_insert` aus `schema.sql` fehlte live schon;
  die Migration entfernt ihn überall. Unabhängig geprüft 18.12.2026. Bekanntes Risiko (offen für Simon): Ein Moderator kann eine
  fremde Abhakung wieder öffnen, selbst abhaken und den Punkt bekommen (steht im Protokoll).
  Das Skript lädt `index.html` nur, wenn `my_staff_role()` eine Rolle meldet; geschützt wird allein in der Datenbank.
  Verschoben (laut Übergabe erlaubt): Konto sperren. Neuer Status oder neue Fotospalte: Moderation und
  `purge_old_data` mitdenken.
* Fotos vergrößern (Übergabe Version 5, C1, 18.12.2026, Branch `foto-gross`): Tipp auf ein Foto (Pin-Fenster, Route,
  Moderation) zeigt es über den ganzen Bildschirm (`#phView`), erneuter Tipp, Esc oder X schließt. Neue Fotostellen: `zoomable(img)`.
* Motivation und Aktiv-Regel (Entscheidung Simon, 18.12.2026, Branch `motivation-aktive`, Übergabe Version 5, C2–C7):
  Die Regel „Aktiv“ steht nur in `active_users(von, bis)` (Migration `20261218_20`); Zähler und Aktive je Veedel nutzen sie.
  „Eigenes Foto“ = Datei im Storage gehört dem meldenden Konto (nicht über „Meldung erweitern“ von anderen).
  `get_stats()` liefert dazu `new_active` (jetzt aktiv, vor den letzten 7 Tagen noch nie; grüne Zahl am Knopf „Aktive“ und
  Satz in der Rangliste, nie 0 oder Minus) und `goal_party` (Feier 14 Tage ab dem ersten Erreichen von 200, einmalig, Tabelle
  `milestones`, Zeitplan `active-goal` alle 15 Minuten). Feier: Karte unten, schließbar nur für den Seitenaufruf, am Handy erst
  nach Willkommens-, Event- und Depot-Kasten. Über uns: je Ziel ein „i“ (Texte wörtlich von Simon), „🍪 Keine Cookies“ nur in der
  Fußzeile neben „Datenschutz“.
  E-Mail bestätigen: Link aus der Mail (`type=signup`) lässt erst das Passwort festlegen und meldet dann an
  (`newpass` mit `fromSignup`): Supabase behält bei doppelter Registrierung das erste Passwort, also evtl. ein fremdes.
  Anzeigename nie in die Mail (frei wählbar, sonst Werbung an fremde Adressen; Prüfung 18.12.2026). Vorlagen `docs/mails/` (zweisprachig, eine Mail), Schritte für Simon
  `docs/anleitung-bestaetigungsmail.md`; „Confirm email“ ist an (Simon, 18.12.2026, mit echter Mail getestet).
* Tägliches Aufräumen (Entscheidung Simon, 18.12.2026, Branch `taegliches-aufraeumen`, Migration `20261218_22`): verwaiste Fotos
  (zu keinem Eintrag gehörig) frühestens 3 Tage nach dem Hochladen (nicht 24 h: `route.js` verwendet Uploads bis ca. 36 h
  später noch einmal), über pg_cron → pg_net → Edge Function `cleanup-photos` (Verify JWT aus, ohne Schlüssel, weil ohne
  Eingaben und höchstens ein Lauf in 20 h). Nie bestätigte Konten 30 Tage nach der letzten Bestätigungsmail.
  Neue Spalte mit Fotopfad: `orphan_photos()` ergänzen, sonst bricht das Aufräumen ab (Absicht; erkannt am Spaltennamen
  mit photo/foto/image/img/bild/picture, also so benennen). Tabellen mit Bezug auf Konten immer mit `on delete`.
  Nachbesserung nach unabhängiger Prüfung (Branch `aufraeumen-nachbesserung`, `_23`): Ergebnis in `housekeeping`
  (`last_ok`), Anzeige für den Admin unter Moderation → Team, rot nach 3 Tagen ohne Erfolg; Sperre nach Fehler 1 h.
  `purge_old_data()`: 12-Monats-Grenze auch für wieder geöffnete Stellen mit gezählter Abhakung.
  `route.js` lädt Fotos nach 48 h neu hoch. Offen für Simon: feste Frist (Vorschlag 12 Monate) für Fotos sauberer Stellen.
  Belassen: Wettlauf „altes verwaistes Foto genau beim Löschen eingetragen“ (Sekunden, nur eigener Beleg betroffen).
* Benachrichtigung „Deine Stelle ist sauber“ (Wunsch Simon, 18.12.2026, Branch `benachrichtigung-sauber`, Migration `_24`): nur in der
  Anwendung, keine Mail (Resend-Grenze). Rote Zahl am Profil-Knopf und „Profil (n)“ im Menü, Liste mit Datum und Uhrzeit im
  Profil, 30 Tage, nur Meldungen mit Konto, nur fremde Abhakungen (auch ohne Foto, nie Fake oder nur markiert), nie wer es
  war. Aus `cleanups` berechnet (`my_cleaned_reports()`), gespeichert nur `profiles.news_seen_at`.
  Nachbesserung nach unabhängiger Prüfung (Branch `pruefung-nachbesserung-2`, Migration `_25`): abgeholte Depots zählen ab dem
  Abholen („Depot abgeholt am“), ausgeblendete und dann archivierte Stellen tauchen nicht auf.
  Anmeldung (`cv.js`): Vor dem Erneuern gilt der Stand aus dem Speicher (anderer Tab), Serverstörungen melden nicht ab,
  Abmelden löscht die Sitzung auch beim Server (abgelaufener Schlüssel wird dafür erneuert).
  Fotos aus Supabase immer mit `crossOrigin = "anonymous"` laden: Supabase schickt ein Cloudflare-Cookie (`__cf_bm`) mit.
  Gemessen in Chrome am 18.12.2026: Es wird nie gespeichert (auch ohne crossOrigin abgelehnt), „Keine Cookies“ stimmt.
  Offen für Simon: Was passiert nach Widerruf mit schon veröffentlichten Nennungen der Jahres-Ehrung? Widerspruch gegen die
  Zählung der Aktiven geht nur von Hand.
* Usability-Test 2 (Übergabe Version 6, Teil A, Branch `usability-test-2`): „?“ rot statt grau, Legende mit „!“/„?“ in den
  Kreisen. Filter unter „offene Stellen“ (`#oFilter`): Alle · ! Müll · Gefahr · ? Bitte prüfen (Simon, 24.12.2026; Müll = offen ohne
  Gefahr, Gefahr = jede Gefahr auch mit „?“, Bitte prüfen = jedes „?“), mit Zahlen aus den geladenen Stellen, nur im Arbeitsspeicher, geöffnete Stelle bleibt sichtbar; aus und zurück auf „Alle“ bei Route, Team-Route, Demo,
  Willkommens-, Event- und Depot-Kasten (`syncFilter()`). Demo heißt „Demo“, am Ende Einblendung „Demo beendet. Ab jetzt ist
  alles echt.“, danach erst die Event-Box. „Ist weggeräumt“ ohne Konto: ein Tipp, nach bestandenem Turnstile wird genau einmal
  automatisch gesendet (`markPending`, `tsHook.mark`); Fenster schließen oder andere Stelle öffnen sendet nichts.
  `color-scheme: only light` auf allen fünf Seiten (manche Browser färben trotzdem um). Gewählter Reiter Anmelden/Registrieren
  mit Haken und fett.
* Profil, Event-Anmeldung, Über uns (Übergabe Version 7, Teil A, Branch `event-anmeldung`): Kontaktformular hat das Thema
  `event` (Knopf „Event“, erster Knopf, nur solange `evActive()`), „Kurze Nachricht …“ in der Event-Box wählt es vor, Hinweis
  „Wie viele Personen kommen, davon Kinder? Namen und Alter brauchen wir nicht.“; Mail an uns mit Betreff „Event-Anmeldung über
  cleanveedel.de“. Thema „Verbesserung“ heißt auf der Seite „Ideen“ (Wert bleibt `verbesserung`). Drei Listen müssen gleich sein:
  `messages_topics_check` (Migration `_27`), `TOPICS` in `submit-report`, `TOPICS` in `index.html`; Ausrollen Migration → Edge
  Function → Seite. Anmeldungen gehen nicht an Dritte (Simon, 24.12.2026), Datenschutz Abschnitt 6 ergänzt.
  Profil: E-Mail-Adresse unter „Profil ändern“ (nur aus der Sitzung), „Clean Veedel weitersagen“ vor „Organisationen“,
  Kamera-Symbol am Avatar entfernt bis es ein echtes Profilbild gibt (nach dem Pilot). Über uns: about3 „jeder Helfer steckt
  andere an“, hinter about2 ein „i“ mit der Studie Sagebiel u. a. 2020 (Berlin 2018, Table 1: 1,019 / 1,651 Kippen je 2 h).
* Deine Meldungen und Meine Orte (Übergabe Version 7, Teil B, Branch `meine-meldungen`, Migration `_28`): Profil-Karte
  „Deine Meldungen“ (Müll / Gefahr / Lebensgefahr × mit/ohne Foto, eingeklappt „Was daraus wurde“) nur aus
  `my_report_stats()`; Knopf „Meine Orte ansehen“ → `index.html#orte` (Anker wird sofort entfernt). Ansicht „Meine Orte“
  nur aus `my_places()`: eigene Meldungen und selbst abgehakte Stellen, auch archivierte, ohne Text/Foto/IDs; fremde Punkte,
  Heatmap, Status-Knöpfe, Route, Kalender aus, kein Melden; Auswahl Alle · Gemeldet · Weggeräumt; nicht während Route,
  Team-Route, Demo; Abmelden oder Kontowechsel leert sofort; nichts im Browser gespeichert. Ausgeblendet = `cv_report_hidden()`
  (Status hidden oder archiviert nach Moderation „hide“); archivierte Stellen ohne gültige Abhakung fehlen in „Meine Orte“.
  „Mit Foto“ = Meldefoto gehört im Storage dem meldenden Konto; „angezweifelt“ = nur Fake-Hinweise. Route, Team-Link,
  „Gefahr melden“ und Abmelden in anderem Tab beenden die Ansicht. „Von mir angezweifelt“ (B3) bewusst nicht gebaut.
  Ein selbst angelegtes Depot zählt als „gesammelt“, aber nicht als „von anderen weggeräumt“ (Simon, 24.12.2026).
  Datenschutz Abschnitt 5 ergänzt (lit. b). Unabhängig geprüft 24.12.2026. Bekannte Grenzen (belassen): Nach 12 Monaten
  ist das Moderationsprotokoll weg, eine ausgeblendete archivierte Stelle mit Abhakung erscheint dann wieder; nach 12 Monaten
  archivierte Depots zeigen sauber; Abfrage liest alle Meldungen
  (später `union` und Index auf `cleanups(user_id)`).
* Passwort vergessen (Entscheidung Simon, 06.12.2026): Link per Mail über Supabase Auth, zugestellt über Resend
  (Custom SMTP im Dashboard, eigener Resend-Schlüssel, nicht der der Edge Function). Die Sitzung aus dem Link wird sofort
  erneuert und erst nach gespeichertem Passwort übernommen (Schutz vor untergeschobenen Links).
  Turnstile für Supabase Auth (08.12.2026, Branch `auth-turnstile`): Anmelden, Registrieren und „Passwort vergessen“ schicken das Token
  als `gotrue_meta_security.captcha_token` (Widget `#ts4`); Captcha im Dashboard (Authentication → Attack Protection,
  Anbieter Turnstile, derselbe Secret Key wie `TURNSTILE_SECRET`) ist an, live geprüft. Neues Passwort über den
  Mail-Link (`PUT /auth/v1/user`) und Sitzung erneuern brauchen kein Token. Wer Auth-Aufrufe ändert: ohne Token
  lehnt Supabase mit `captcha_failed` ab.
  Mail-Grenzen (Branch `mail-grenze`, 24.12.2026): eigene Hinweise für Wartezeit, Stunden- und Tagesgrenze. Der
  Wartezeit-Hinweis kommt nur bei schon registrierten Adressen (Verhalten von Supabase, verrät minimal, ob es ein Konto
  gibt; Simon: so lassen).
* Punkte rechnet nur die Datenbank, nie der Browser.
* Pilotziel: 200 aktive Aufräumer drei Monate nach dem offiziellen Launch (Datum offen, nicht öffentlich nennen).
Aktiv (geändert Simon, 18.12.2026, Migration `_20`) = in 30 Tagen mindestens eine Beseitigung mit Foto (auch Team-Route) oder
mindestens zwei Stellen mit eigenem Foto gemeldet; ausgeblendete zählen nicht.

### Wörterbuch für Texte (Entscheidung Simon, 14.12.2026, Branch `texte-woerterbuch`)

Gilt für alle sichtbaren Texte (DE; EN entsprechend, britisches Englisch: litter, neighbourhood).

| Sache | Wort auf der Seite | Nicht mehr verwenden |
| --- | --- | --- |
| Ort auf der Karte | Stelle (EN spot) | Ecke, Meldung als Ort; „Punkt“ nur für den Kartenpunkt selbst |
| Müll entdecken und eintragen | melden (report) | |
| Müll entfernen | wegräumen (clean up) | beseitigen |
| mit Konto und Foto eintragen | abhaken (check off) | bestätigen (confirm) |
| ohne Konto eintragen | als weggeräumt markieren (mark) | |
| Zustand danach | sauber (clean) | beseitigt, erledigt (done) |
| graue Stelle vor Ort prüfen | kontrollieren (check) | |
| Leute, die mitmachen | Aktive (active members) | Aufräumer, aktive Aufräumer (active cleaners) |

* „Zoom rein“ statt „Zoome heran“ (EN „Zoom in“). „Zurückgestuft“ nie sichtbar: „Wieder offen seit {d}“, „Deine
  Abhakung hier gilt nicht mehr“. Nomen „Beseitigung“ → „abgehakte Stelle“ (EN checked-off spot).
* Englisch: „Veedel“ beim ersten Vorkommen erklärt (Willkommens-Box: „Veedel (Cologne for neighbourhood)“).
* Ausnahmen: Slogan „Zusammen für saubere Veedel.“, Rechtstexte (datenschutz/privacy/impressum), Code und
  Datenbankfelder (z. B. `ecken`, `confirmBtn`), Bestätigung per E-Mail (tmReopen).
* Abgestimmte Sonderfälle: Depot „ist jetzt abgeholt“ (nicht „sauber“), Fake „sobald ein zweites Konto das auch
  meldet“, Spamschutz „Bitte löse zuerst den Spamschutz“, Routenknopf „Weggeräumt“, heroText „…und hak die Stelle ab,
  wenn sie wieder sauber ist“.
* Willkommens-Box Titel: „Schön, dat do do bes!“ / „Good to have you here!“, auf 360 px in einer Zeile.

## Öffentliche Konfiguration (darf ins Repo)

* Supabase Project URL: https://ifnouiasuwgcgjztgcrb.supabase.co
* Supabase Publishable Key: sb\_publishable\_DvQyYZBhYNmFQ4N99mSPpg\_WU5LL071
* Turnstile Site Key: 0x4AAAAAAGV2JV4cDfDnco4k
* Website: https://cleanveedel.de

## NIE ins Repo

service\_role/secret key von Supabase, Turnstile Secret Key, `.env`-Dateien.
Der Turnstile Secret Key liegt nur als Edge-Function-Secret `TURNSTILE\_SECRET` in Supabase.
Ebenso der Resend-Schlüssel für Kontaktmails: nur als Secret `RESEND\_API\_KEY` in Supabase.
Wird ein Schlüssel versehentlich committet: sofort bei Supabase/Cloudflare neu erzeugen.

## Dateien

* `index.html` – Startseite Version 2: Navigation, Status-Knöpfe, Karte (Leaflet 1.9.4 + leaflet.heat 0.2.0, OSM),
  Melden per Tipp ab Zoom 16 mit Turnstile, So geht's, Rangliste, Fragen, Über uns, Kontakt (mailto), DE/EN.
* `impressum.html`, `datenschutz.html` – Rechtstexte. `privacy.html` ist die englische Übersetzung der Datenschutzerklärung
(deutsche Fassung verbindlich). Jede Änderung an `datenschutz.html` auch in `privacy.html` nachziehen und unabhängig prüfen lassen.
* `docs/entwurf/` – Entwürfe und Übergabe (Vorlage, nicht ausgeliefert verlinkt).
* `supabase/migrations/` – `20261130_1` bis `_5` sind in Supabase ausgeführt (30.11.2026). `20261202_6_wortfilter` (Wortfilter für Meldungstexte) und `_7_wortfilter_ganzwort` (Korrektur: „Minute“ wurde als Beleidigung erkannt) sind ausgeführt (02.12.2026). Tests: `supabase/tests/wortfilter_test.sql`.
  `20261202_8_abhaken_varianten` und `20261202_9_reservierungen` (Reservierungen für Routen) sind ausgeführt (02.12.2026),
  Tests `supabase/tests/abhaken_test.sql` und `reservierung_test.sql` bestanden. Tests enden mit einer Zeile „… test ok“.
  `20261203_10_sauber_7_tage` (beseitigt 7 Tage sichtbar, Depots ohne 30-Tage-Regel, nach 12 Monaten archiviert) und
  `20261203_11_rangliste_aktive` (Tabelle `veedel_aktive`, täglich per pg_cron, `veedel_ranking()` mit Spalte `aktive`)
  sind ausgeführt (03.12.2026), Tests `speicherfristen_test.sql` und `rangliste_test.sql` bestanden.
  `20261203_12_abholen_limit` (höchstens 10 Depots pro Konto und Tag als abgeholt, `cleanups.picked_up_by` wird
  nachts von `purge_old_data()` wieder gelöscht) ist ausgeführt (03.12.2026), Test `abholen_test.sql` bestanden.
  `20261203_13_team_routen` (Team-Routen, s. o.; `reserve_reports` nur noch über `create_team_route`,
  Zeitplan `team-routes` alle 15 Minuten) ist ausgeführt (04.12.2026), Test `team_routen_test.sql` bestanden.
  Fake-Meldung wiederherstellen in der Moderation („Einblenden“) oder mit `select public.restore_report('<id>');` (nicht Status direkt ändern; löscht auch Fake-Hinweise). Neue Änderungen immer als neue Datei.
  `20261205_14_kategorien_abstand`, `_15_ergaenzungen_fake`, `_16_zurueckstufen` (PR #8) sind
  ausgeführt (06.12.2026), Tests `kategorien_test.sql`, `ergaenzungen_fake_test.sql`, `zurueckstufen_test.sql` bestanden. Edge Function `submit-report` Version 9 deployt (06.12.2026).
  `20261212_17_routenpunkte_eigene_gefahr` (Punkte-Vorschau, eigene Gefahr-Meldungen, nur lesende Funktionen) ist
  ausgeführt (live geprüft 18.12.2026); Test `routenpunkte_test.sql`.
  `20261216_18_konto_loeschen` (Konto löschen) ausgeführt, Edge Function `delete-account` Version 1 deployt
  (live geprüft 18.12.2026, Verify JWT aus); Test `konto_loeschen_test.sql`.
  `20261218_19_moderation` (Rollen, Moderation, Protokoll) ist ausgeführt (18.12.2026), Test `moderation_test.sql` live
  bestanden; Edge Function `moderate` Version 1 deployt (Verify JWT aus). Admin eingetragen,
  Foto entfernen und endgültig löschen live geprüft (18.12.2026).
  `20261218_20_aktiv_regel` (Regel „Aktiv“, neue Aktive, Feier) ist ausgeführt (18.12.2026), Test `aktiv_regel_test.sql` live bestanden.
  `20261218_21_neue_aktive_korrektur` (neue Aktive: „früher aktiv“ nur bei zwei Fotomeldungen innerhalb von 30 Tagen) ist ausgeführt (18.12.2026).
  `20261218_22_aufraeumen` (tägliches Aufräumen) und Edge Function `cleanup-photos` sind live (18.12.2026),
  Test `aufraeumen_test.sql` live bestanden.
  `20261218_23_aufraeumen_nachbesserung` und `cleanup-photos` Version 2 sind live (18.12.2026, Funktionen per Prüfsumme
  mit dem Repo verglichen).
  `20261218_24_neuigkeiten` ist ausgeführt (18.12.2026), Test `neuigkeiten_test.sql` live bestanden.
  `20261218_25_neuigkeiten_depot` ist ausgeführt (18.12.2026), derselbe Test live bestanden.
  Unabhängige Prüfung der Migrationen 13–17 gegen die Live-DB (22.12.2026): alles wie im Repo.
  `20261222_26_grundrechte` (neue Objekte in public verschlossen, Restrechte auf `flags` und `moderation_log_id_seq` weg)
  ist ausgeführt (23.12.2026, PR #41), Test `grundrechte_test.sql` live bestanden. Ab dieser Migration gilt:
  Jede neue Funktion, Tabelle oder Sequenz, die der Browser braucht, bekommt ein ausdrückliches `grant` an
  anon/authenticated, auch Funktionen, die in RLS-Regeln oder security-invoker-Funktionen aufgerufen werden.
  `create or replace function` behält die Rechte, `drop` + `create` setzt sie zurück: dann neu freigeben.
  Gilt nur für Objekte von `postgres`; legt Supabase selbst (`supabase_admin`) etwas in public an, ist es offen.
  `20261224_27_event_anmeldung` (Thema `event` im Kontaktformular) ist ausgeführt (24.12.2026), Edge Function `submit-report`
  Version 10 deployt (24.12.2026, Verify JWT aus).
  `20261224_28_meine_meldungen` (nur lesend: `my_report_stats`, `my_places`, `cv_report_hidden`) als Probelauf gegen die Live-DB
  ist ausgeführt (24.12.2026), Test `meine_meldungen_test.sql` live bestanden.
  `20261224_29_fotopfade` (Fotos ohne Ordner, Verschieben alter Fotos, Bucket nur noch JPEG) ist ausgeführt (25.12.2026),
  Test `fotopfade_test.sql` vorher im Probelauf bestanden. Edge Function `move-photos` Version 1 deployt (Verify JWT aus)
  und aufgerufen: 33 verschoben, 0 fehlgeschlagen, Live-DB geprüft. `20261231_30_fotopfade_abschluss` erst eine Woche später.
  Bekannt: 2 Einträge in `cleanup_disputes` gelöschter Konten verweisen auf Fotos, die es nicht mehr gibt (ohne Folgen).
* Skripte `assets/cv.js`, `assets/route.js` und `assets/moderation.js` (Nummer in `loadStaff()`) werden mit `?v=<Datum><Buchstabe>` eingebunden (index.html, profil.html).
  Bei jeder Änderung an einem Skript die Nummer überall erhöhen: GitHub Pages lässt Browser 10 Minuten zwischenspeichern,
  neue Seite + altes Skript hat am 06.12.2026 die ganze Seite lahmgelegt (PR #10).
* `supabase/schema.sql` – Tabellen `profiles`, `reports`, `cleanups`, `flags`, View `leaderboard`, RLS, Storage-Bucket `photos`.
Bereits in Supabase ausgeführt (27.11.2026). Änderungen ab jetzt als neue Migrationsdatei, nie das alte Skript erneut ausführen.
* `supabase/functions/submit-report/index.ts` – Edge Function, deployt, „Verify JWT“ aus. Verschickt bei Kontaktnachrichten
  Mails über Resend (Benachrichtigung an kontakt@, Bestätigung an Absender, max. 1/Adresse/Stunde). Das Repo ist
  maßgeblich: Vor jedem Deploy die live laufende Fassung mit dem Repo vergleichen (06.12.2026 fehlte der Mailversand
  im Repo, war nur im Dashboard). Änderungen im Dashboard immer ins Repo nachziehen.

## Stand (28.11.2026)

* Domain cleanveedel.de ist aktiv (netcup, Cloudflare-DNS, GitHub Pages mit HTTPS).
* kontakt@cleanveedel.de leitet an das Projektpostfach weiter (getestet).
* Melden ohne Konto funktioniert auf dem Handy.



1. Meldefluss auf dem Desktop prüfen, Fehler beheben.
2. Punkte-Logik nach Simons Entscheidung umbauen (ersetzt die manuelle Bestätigung `verified`):

   * Punkte nur für das Beseitigen von Meldungen anderer Personen.
   * Dieselbe Kombination aus Melder und Beseitiger bringt nach dem ersten Mal keine weiteren Punkte,
bis ausgeschlossen ist, dass es eine Fake-Kombination ist.
   * Die Prüfung läuft automatisch, ohne KI (Entscheidung 28.11.2026). Vorschlag mit Simon abstimmen, bevor gebaut wird.
   * Beseitigte Meldungen werden sofort grün, 7 Tage sichtbar, dann archiviert (geändert 03.12.2026, siehe Punkt 6). Gezählte Punkte verschwinden nie wieder,
     außer die Beseitigung wird zurückgestuft (Entscheidung 04.12.2026, siehe „Zurückstufen“).
   * Wird an derselben Stelle kurz nach der Beseitigung erneut gemeldet, wird die Beseitigung angezweifelt (Regel in Abstimmung).
3. Konten (Supabase Auth), Abhaken mit Vorher-Nachher-Foto, Profil mit Punkten.
4. (Erledigt 18.12.2026; offen für Simon: Gilt die Lizenz auch für Name und Logo?) `LICENSE` (AGPL-3.0) anlegen und Simon kurz erklären, was AGPL bedeutet.
5. (Erledigt 03.12.2026) Smartphone, Fenster „Müll melden“ (Wunsch Simon, 03.12.2026): Das geöffnete Fenster lässt sich nur an der oberen Kante
   (Griff `.grab` und der Streifen darum, ca. 32 px hoch) nach unten wegwischen und schließt dann wie `closePanel()`.
   Wischen oder Scrollen im übrigen Fenster (Kategorien, Textfeld, Turnstile, Knöpfe) schließt es nie.
   Kurzes Ziehen unter der Schwelle (ca. 25 % der Fensterhöhe) federt zurück. Gilt auch für die anderen unteren Fenster.
   Schließen bleibt außerdem möglich über den Knopf „Abbrechen“ unten und über ein kleines X oben rechts im Fenster
   (Trefferfläche mind. 44 × 44 px, `aria-label` „Schließen“, im Desktop-Fenster ebenso).
   Auf dem Handy testen: Formular ausfüllen und darin scrollen, ohne dass das Fenster zugeht.
6. (Erledigt 03.12.2026) Grüner Status-Knopf „sauber“ (Wunsch Simon, 03.12.2026): Er wird ein Schalter wie „offene Stellen“ (`#pillOpen`)
   statt eines Sprungs zur Karte (`data-go="karte"` entfällt). Ein Tipp blendet die beseitigten Stellen (`status = cleaned`)
   auf der Karte ein, der nächste wieder aus. Grundzustand aus, wie bei „offen“.
   Eingeschaltet, herausgezoomt (unter `ZOOM_PINS`): beseitigte Stellen als grüne Punkte in einer eigenen Ebene,
   unabhängig von den roten Punkten des Knopfs „offen“ und zusammen mit ihnen nutzbar.
   Hineingezoomt bleiben die grünen ✓-Pins wie bisher sichtbar.
   Knopf zeigt den Zustand wie „offen“: `aria-pressed`, im eingeschalteten Zustand Rahmen in Grün.
   Sprung zur Karte siehe Punkt 7. Die Zahl im Knopf (Ecken diese Woche) bleibt.
   Sichtdauer (Entscheidung Simon, 03.12.2026): Beseitigte Stellen bleiben 7 Tage auf der Karte statt 30, dann archiviert.
   Neue Migration ersetzt in `purge_old_data()` die 30 Tage für `cleaned → archived` durch 7 Tage (Depot-Regel und
   12-Monats-Löschung bleiben). Vorher prüfen, dass Rangliste (30 Tage), Punkte und Pilotziel an `cleanups` hängen und nicht
   an `reports.status = cleaned`, sonst würden sie mit der Archivierung schrumpfen. Texte anpassen: `lClean`, `cleanText`
   (DE/EN: „bleibt eine Woche“), `datenschutz.html` Zeile ~77 und `privacy.html` Zeile ~80 (30 → 7 Tage);
   Rechtstexte unabhängig prüfen lassen.
   Testen: beide Knöpfe in allen vier Kombinationen, herausgezoomt und hineingezoomt, Handy und Desktop.
7. (Erledigt 03.12.2026) Status-Knöpfe oben springen zur Karte (Wunsch Simon, 03.12.2026), auf Handy und Desktop:
   Ist man weiter unten auf der Seite, scrollt jeder der drei Knöpfe zurück zur Karte.
   „sauber“ und „offen“ schalten danach zusätzlich ihre Ebene um (Punkt 6 und `#pillOpen`), sodass man das Ergebnis sieht.
   „aktiv“ springt zur Rangliste (geändert 03.12.2026: weich scrollen, ohne Animation bei `prefers-reduced-motion`,
   Fokus auf `#rankHead`; darüber Erklärung „aktiv“ und Fortschritt „X von 200 aktiven Aufräumern“, ohne Datum).
   Ist die Karte schon sichtbar, wird nur umgeschaltet, ohne zu springen. Testen: von „Fragen“ und „Kontakt“ aus jeden Knopf.
8. (Erledigt 03.12.2026) Veedel-Rangliste (Wunsch Simon, 03.12.2026): Neben jedem Veedel steht zusätzlich, wie viele aktive Aufräumer dieses
   Veedel dauerhaft als eigenes gewählt haben (`profiles.stadtteil`). Aktiv = mindestens eine bestätigte Beseitigung
   in den letzten 30 Tagen (wie beim Pilotziel). Nur die Zahl je Veedel ausliefern, nie Namen oder IDs:
   als View oder `security definer`-Funktion mit Aggregation, RLS von `profiles` bleibt unverändert. Neue Migrationsdatei.
   Anzeige z. B. „Ehrenfeld · 12 Ecken · 4 Aktive“ (DE/EN). Sicherheitsregel unabhängig prüfen lassen.
   Ergänzung Simon (03.12.2026): Sortiert nach beseitigten Meldungen (letzte 30 Tage). Sichtbar sind nur die ersten
   3 Veedel, darunter ein Knopf „Alle Veedel zeigen“ / „Show all Veedel“ (`aria-expanded`), der die übrigen aufklappt
   und wieder zuklappt. Die Zahl der Aktiven steht auch bei 1 (keine Mindestzahl, Entscheidung Simon).
9. (Erledigt 03.12.2026) Kategorien im Fenster „Müll melden“ auf dem Handy (Wunsch Simon, 03.12.2026): zu gequetscht. Mehr Abstand zwischen
   den Kategorie-Knöpfen (mind. 10 px) und größere Knöpfe (Trefferfläche mind. 44 px hoch). Passen sie nicht in eine
   Zeile, umbrechen (`flex-wrap: wrap`) statt zusammenzudrücken (heute `#p-new .cats { gap: 6px; flex-wrap: nowrap; }`).
   Testen auf 360 px Breite.
10. (Erledigt 03.12.2026, Hinweistexte noch von Simon freizugeben) Vierter Status-Knopf „Depots“ (Wunsch Simon, 03.12.2026, ergänzt am selben Tag): neben „sauber“, „offen“, „aktiv“,
   Farbe Orange wie die Depot-Pins (Punkt orange, Zahl = Depots, die gerade auf Abholung warten, `status = depot`).
   * Karte: Depots sind im Grundzustand ausgeblendet, auch hineingezoomt (die „D“-Pins erscheinen nur, wenn der Knopf an ist).
     Verhalten wie „offen“ und Punkt 7: springt zur Karte, schaltet die Depot-Ebene ein und aus (herausgezoomt orange
     Punkte, hineingezoomt „D“-Pins), `aria-pressed`, Rahmen in Orange wenn an. Wer gerade selbst ein Depot angelegt hat
     (`doneDepot`), bekommt die Ebene automatisch eingeschaltet, damit das neue „D“ sichtbar ist.
   * Erklärung: Beim Einschalten erscheint über der Karte ein kleiner Kasten „Depots richtig anlegen“ mit X (44 × 44 px),
     bei jedem Einschalten (geändert 03.12.2026, vorher einmal pro Seitenaufruf). Inhalt kurz, darunter „Mehr dazu“ → springt zu „Fragen“
     und klappt q2/a2 auf. Dieselben Hinweise erscheinen beim Abhaken, sobald „Depot zum Abholen“ gewählt ist, und
     werden in a2 ergänzt. Im Fenster eines Depot-Pins Link „Was ist ein Depot?“ zu q2/a2. Alles DE/EN.
     Textvorschlag (von Simon freigeben lassen):
     - Säcke fest zuknoten. Essensreste extra gut einpacken, sonst reißen Ratten, Krähen oder Füchse sie auf.
     - Gut sichtbar abstellen, z. B. neben einem öffentlichen Mülleimer, nicht im Gebüsch.
       Gehweg, Radweg, Einfahrten und Hauseingänge frei lassen.
     - Alle Säcke an einer Stelle sammeln, nicht verteilen.
     - Kein Sperrmüll, keine Spritzen oder Chemikalien ins Depot: liegen lassen und der Stadt melden.
     - Den Pin genau dort setzen, wo die Säcke stehen.
     Offen (Simon klärt mit der AWB vor dem Launch): Die Stadt Köln bittet Einzelsammler, der AWB zu melden, wo
     Säcke zur Abholung stehen. Ob und wie das in den Hinweis gehört, erst nach Antwort der AWB einbauen.
   Handy: vier Knöpfe passen auf 360 px nur mit kurzen Texten (z. B. „3 Depots“). Passt es nicht, wird die Knopfreihe
   waagerecht wischbar statt gequetscht. Testen auf 360 px und Desktop, zusammen mit Punkt 6 und 7.
11. (Erledigt 03.12.2026) Route planen, Umkreis (Wunsch Simon, 03.12.2026, `assets/route.js`):
   * Feste Stufen 100 m, 250 m, 500 m statt heute `RADII = [500, 1000, 2000]`. Start bei 250 m.
   * Der Kreis lässt sich frei anpassen: Er bleibt in der Bildschirmmitte gleich groß, Hinein- und Herauszoomen
     verkleinert bzw. vergrößert damit den echten Umkreis, Verschieben der Karte verschiebt den Mittelpunkt.
     Nach `moveend`/`zoomend` (kurz verzögert) Umkreis und Vorschläge neu berechnen, Meterangabe im Fenster mitführen
     (z. B. „Umkreis ca. 320 m“). Die Stufen-Knöpfe setzen den Zoom so, dass der Kreis genau ihren Wert zeigt.
     Grenzen: mind. 50 m, höchstens 2 km. Max. 20 Stellen (`ROUTE_MAX`) bleibt.
     `suggest()` darf dann kein `fitBounds` mehr auslösen, das würde die Bewegung der Person überschreiben.
   * Fehler: Der Kreis verschwindet beim Antippen einer Meterangabe oder des Routensymbols. Nachstellen, Ursache finden,
     beheben. Der Kreis bleibt sichtbar, solange die Planung offen ist.
   * Bereits angetippte Stellen bleiben ausgewählt, wenn der Kreis bewegt wird, solange sie noch drin liegen.
   Testen auf dem Handy: Stufen wechseln, zoomen, verschieben, Routensymbol antippen; Kreis und Auswahl bleiben stimmig.
12. (Erledigt 03.12.2026, enger gesetzt zwischen 900 und 1023 px) Kopfzeile bei mittlerer Breite (gefunden 03.12.2026): Zwischen 900 px und ca. 950 px rutscht „Kontakt“ (EN: „Contact“)
   in eine zweite Zeile unter die anderen Menüpunkte. Gemessen lokal mit Chromium (900 px: zwei Zeilen, ab 960 px: eine).
   Vorschlag: Burger-Menü bis 1023 px (`@media (max-width: 1023px)` nur für Kopfzeile/Menü, nicht für das übrige
   Handy-Layout) oder `.nav .links` mit `flex-wrap: nowrap` und kleinerem Abstand. Testen bei 900, 960, 1024, 1280 px, DE und EN.
13. Depots und AWB (Entscheidung Simon, 03.12.2026). 30-Tage-Regel ist gestrichen (Migration `_10`).
   Rest geplant in `docs/plan-awb.md`, Texte und Tagesgrenze für „Abgeholt“ warten auf Simon:
   * Depots gibt es auf jeden Fall, auch ohne Zusage der AWB. Gesammelte Säcke sind leichter zu beseitigen als verstreuter Müll.
   * Ein Depot bleibt offen, bis es beseitigt ist. Die Regel in `purge_old_data()` „Depot nach 30 Tagen automatisch
     erledigt“ entfällt (neue Migration, Teil von Punkt 6 oder eigene Datei). JETZT BAUEN.
   * Beseitigen darf jedes Konto (auch andere Umweltorganisationen), nicht nur die AWB. Das Fenster zum Beseitigen eines
     Depots zeigt dabei kurz, wie und wo man richtig entsorgt (Restmüll, Wertstoffhof, kein Sperrmüll, nichts Gefährliches;
     Text von Simon freigeben lassen). JETZT BAUEN.
   * Später mit der AWB (erst nach Zusage, NICHT BAUEN): Neue Depots mit Foto werden der AWB automatisch gemeldet. Die AWB
     markiert ein Depot als „Abholung kommt“ (Pin blau, Fenster mit blauem Rahmen). Blau markierte Depots kann niemand
     außer der AWB beseitigen oder ändern (in der Datenbank erzwingen, nicht nur im Browser). Neuer Status, eigene Rolle
     für AWB-Konten mit eigener RLS (geändert 17.12.2026: kein AWB-Konto, sondern geheimer Link je Depot). Plan in `docs/plan-awb.md`, Sicherheitsregeln unabhängig prüfen lassen.
     Anfrage an die AWB ist als Gmail-Entwurf vorbereitet (03.12.2026), Antwort abwarten.
14. Supabase wach halten (Entscheidung Simon, 03.12.2026): Kostenlose Supabase-Projekte pausieren nach 7 Tagen ohne
   Aktivität. GitHub Actions Workflow `.github/workflows/keep-alive.yml`, alle 5 Tage (`cron: "17 6 */5 * *"`) und per
   Hand startbar (`workflow_dispatch`): eine Leseabfrage auf `/rest/v1/reports?select=id&limit=1` mit dem Publishable Key
   (öffentlich, kein Secret nötig). Schlägt der Aufruf fehl, schlägt der Workflow fehl (GitHub schickt dann eine Mail).
   Geändert (Übergabe Version 5, 18.12.2026): gebaut mit `*/3` (alle 3 Tage), rot auch bei leerer Antwort.
   Achtung: GitHub schaltet geplante Läufe in öffentlichen Repos nach 60 Tagen ohne Aktivität ab. Dann unter „Actions“
   wieder einschalten.
   Testen: einmal per Hand starten, grünen Lauf zeigen.
15. Nutzungsauswertung ohne Personenbezug (Entscheidung Simon, 03.12.2026) – erst Plan in `docs/plan-auswertung.md`,
   mit Simon abstimmen, dann bauen:
   * Tabelle `events` (Schritt, Ergebnis, Zeitpunkt, Sprache, Handy/Desktop). Keine Nutzer-ID, keine IP, keine Cookies,
     kein localStorage. Schreiben nur über eine `security definer`-Funktion mit festen erlaubten Werten und Ratenbegrenzung;
     Lesen nur für Simon. Löschen nach 90 Tagen (pg_cron).
   * Erfasst wird z. B.: Melden geöffnet / abgeschickt / abgebrochen bei welchem Schritt, Turnstile-Fehler, Anmelden
     fehlgeschlagen, Abhaken abgebrochen, Route geplant / abgebrochen.
   * Auswertungen als Views aus vorhandenen Daten: Zeit bis zur Beseitigung je Kategorie, Brennpunkte je Veedel,
     Meldungen nach Tageszeit. Routen: nur Anzahl je Rasterfeld, ohne Person (neue Entscheidung, da Routen heute im Browser bleiben).
   * Datenschutzerklärung DE/EN ergänzen und unabhängig prüfen lassen.
16. (Erledigt 03.12.2026, Kalendertag Berliner Zeit) Tagesgrenze „Abgeholt“ für Depots (Entscheidung Simon, 03.12.2026): Ein Konto darf höchstens 10 Depots pro Tag
   als abgeholt markieren (`mark_picked_up`, heute ohne Grenze). Neue Migration: Spalte `cleanups.picked_up_by`,
   Zählung pro Konto und Berliner Kalendertag, Fehler `limit` → verständlicher Hinweis im Fenster (DE/EN).
   Test `supabase/tests/abholen_test.sql` (11. Abholung scheitert, anderes Konto geht). Sicherheitsregel unabhängig prüfen lassen.
17. Fotopfade ohne festes Pseudonym (Fund 03.12.2026, Simon einverstanden): Heute liegen alle Fotos eines Kontos im
   Ordner `photos/<photo_key>/…`, und `photo_key` ändert sich nie. Weil Fotopfade öffentlich lesbar sind, lassen sich
   alle Meldungen und Beseitigungen einer Person zusammenführen (Bewegungsprofil: Orte, Uhrzeiten). Ziel: zufälliger
   Ordner pro Foto. Die Prüfung „eigenes Foto“ läuft dann nur über `storage.objects.owner_id` (gibt es schon im
   Trigger), nicht mehr über den Ordnernamen; Upload-Policy entsprechend anpassen. Bestehende Fotos: verschieben oder
   bis zur 12-Monats-Löschung lassen (mit Simon klären). Neue Migration, Upload-Code in `assets/cv.js`, `index.html`,
   `assets/route.js`. Sicherheitsregeln und Datenschutzerklärung unabhängig prüfen lassen. Erst Plan, dann bauen.
   Umsetzung (Plan `docs/plan-fotopfade.md`, Entscheidung Simon 24.12.2026, Branch `plan-fotopfade`): Fotos heißen
   `<uuid>.jpg` ohne Ordner, „eigenes Foto“ nur über `owner_id` (`photo_ok`, Migration `_29`). Alte Fotos verschiebt die
   einmalige Edge Function `move-photos` (Verify JWT aus, ohne Eingaben, danach löschen). Etwa eine Stunde nach dem Merge
   der Seite `move-photos` noch einmal aufrufen; frühestens eine Woche danach Migration `_30` (alter Ordner beim
   Hochladen verboten, bricht ab, solange benutzte Fotos im Ordner liegen), dann `move-photos` löschen.
