# Checkliste: Prüfung Impressum und Datenschutz – Clean Veedel

Stand: 06.12.2026. Für Prüfer (Anwalt, Datenschutzberatung) oder ein zweites KI-Modell.
Dateien: `impressum.html`, `datenschutz.html` (verbindlich), `privacy.html` (Übersetzung).
Prüfer soll je Punkt antworten: OK / Mangel / unklar, mit Fundstelle und Änderungsvorschlag.

## 1. Impressum (DDG § 5)
- [ ] Name und ladungsfähige Anschrift des Betreibers (Pilot: Simon als Person; später Verein)
- [ ] Schnelle elektronische Kontaktaufnahme (kontakt@cleanveedel.de) und zweiter Kommunikationsweg (Kontaktformular reicht?)
- [ ] Bei Verein: Name mit „e. V.", Vertretungsberechtigte, Registergericht, Registernummer
- [ ] Verantwortlicher für Inhalte (§ 18 MStV), falls redaktionelle Inhalte
- [ ] Impressum von jeder Seite mit höchstens zwei Klicks erreichbar

## 2. Verantwortlicher und Pflichtangaben (DSGVO Art. 13)
- [ ] Verantwortlicher mit Kontaktdaten genannt
- [ ] Für jede Verarbeitung: Zweck, Rechtsgrundlage, Speicherdauer
- [ ] Empfänger und Auftragsverarbeiter benannt
- [ ] Drittlandübermittlung mit Grundlage (Art. 44 ff.) benannt
- [ ] Betroffenenrechte (Auskunft, Löschung, Widerspruch, Beschwerde bei Aufsichtsbehörde NRW)
- [ ] Texte stimmen mit dem tatsächlichen Verhalten der Seite überein (siehe Abschnitt 4)

## 3. Dienste und Auftragsverarbeitung (Art. 28, Art. 44 ff.)
Für jeden Dienst: Vertrag (AVV) abgeschlossen? Serverstandort? USA-Bezug? Grundlage?
- [ ] GitHub Pages (Hosting, IP-Adressen, Logs) – USA, Microsoft
- [ ] Supabase (Datenbank, Auth, Storage, Edge Functions) – Region prüfen
- [ ] Cloudflare (DNS, E-Mail-Weiterleitung, Turnstile) – USA
- [ ] Resend (Versand Kontaktformular) – USA, Versand über EU-Server; AVV im Dashboard annehmen
- [ ] OpenStreetMap-Kartenkacheln (IP-Übertragung an OSM-Server)
- [ ] Bibliotheken per CDN (Leaflet, leaflet.heat): Abruf überträgt IP; ist das benannt?
- [ ] Gmail (Postfach Betreiber, Weiterleitung von kontakt@)
- [ ] Verzeichnis von Verarbeitungstätigkeiten (Art. 30) angelegt?

## 4. Abgleich Text und Technik (zeigt Fehler am häufigsten)
- [ ] Keine Cookies, kein localStorage zum Tracking: stimmt? (Browser-Entwicklerwerkzeuge prüfen)
- [ ] Welche Anfragen gehen beim Seitenaufruf an Dritte? (Netzwerk-Tab)
- [ ] Standort: wird er nur lokal genutzt oder gesendet?
- [ ] Meldungen ohne Konto: welche Daten werden gespeichert (Koordinaten, Zeit, Text, IP)?
- [ ] Konto: E-Mail, Profil, Stadtteil, Punkte, Fotos; Speicherfristen (7 Tage sichtbar, 12 Monate, 30/31 Tage)
- [ ] Fotos: Metadaten (EXIF, Ort) werden entfernt? Fotopfade (Pseudonym `photo_key`, offener Punkt 17)
- [ ] Kontaktformular: Speicherung in `messages`, Benachrichtigungs- und Bestätigungsmail, Limits, Linkentfernung
- [ ] Löschkonzept: Konto löschen, Daten löschen, Fristen automatisch (`purge_old_data()`)
- [ ] Jahres-Ehrung nur mit Einwilligung (Haken, Standard aus): Wortlaut, Widerruf
- [ ] Team-Routen: Anzeige anderer Teilnehmender, was ist für wen sichtbar?
- [ ] Ratenbegrenzung und IP: wird IP gespeichert oder nur gehasht? Dauer?

## 5. Sprache und Form
- [ ] Deutsche Fassung verbindlich; `privacy.html` inhaltlich gleich
- [ ] Verständlich, aktuell, Datum der letzten Änderung
- [ ] Hinweis auf Einwilligung nur dort, wo wirklich eingeholt wird (kein Cookie-Banner nötig, falls nichts Einwilligungspflichtiges)

## 6. Bei jeder neuen Funktion (Kurzprüfung)
1. Werden neue Daten erhoben? Wenn ja: Zweck, Grundlage, Frist.
2. Kommt ein neuer Dienst oder Anbieter dazu? Wenn ja: AVV, Standort, USA?
3. Fließen Daten an Dritte (auch IP über CDN, Schrift, Karte, Analyse)?
4. Texte in `datenschutz.html` und `privacy.html` angepasst?
5. Verzeichnis (Art. 30) ergänzt?
Nur bei neuen Daten oder neuem Dienst ist eine erneute Prüfung nötig, nicht bei reinen Designänderungen.
