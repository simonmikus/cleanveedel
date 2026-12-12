# Ideen und Platzhalter

Gesammelte Wünsche, die noch nicht gebaut sind. Platzhalter auf der Seite sind mit „bald“ markiert.

## Profil (Stand 30.11.2026)

| Idee | Platzhalter | Was es dafür braucht |
|---|---|---|
| Profilbild | Kamera-Symbol am Avatar | Eigener Ordner im Storage, Bild verkleinern wie bei Meldungen, Datenschutz ergänzen. Nur für die Person selbst sichtbar, solange es keine öffentlichen Profile gibt. |
| Abzeichen (Badges) | Vier gestrichelte Kreise: Erste Ecke, 10 Ecken, Veedel-Held, Jahres-Ehrung | Regeln festlegen; vergeben nur in der Datenbank (wie Punkte), nie im Browser. |
| Organisationen mit URL | Deaktiviertes Feld „https://…“ | Tabelle für Organisationen (Verein, Schule, Initiative) mit geprüfter URL. Klären: Wer legt sie an? Freigabe durch Simon? Links nur `https://`. |
| Gestalterische Aufwertung | Roter Profilkopf, Icons bei „Was du weggeräumt hast“ | Endgültiges Design zusammen mit dem Logo. |
| Teilen | Fertig: Knopf „Teilen“ (Handy-Teilen-Menü, sonst Link kopieren) | – |

## Punkte

- Punkte nach Aufwand: Beim Melden angeben, wie aufwendig das Entfernen ist, und entsprechend mehr Punkte vergeben.
  Erst einführen, wenn sich im Pilot zeigt, dass viele den Punkten hinterherlaufen. (Notiert 04.12.2026, nicht bauen.)

## Konten

- Bestätigungs-Mail und „Passwort vergessen“: brauchen einen eigenen Mail-Versand (SMTP, z. B. Brevo) vor der Freigabe der Konten zu Weihnachten.
- Turnstile bei der Registrierung.

## Datenschutz

- Automatische Löschung von Fotos (Vorschlag: 30 Tage nach Archivierung der Meldung). Bis dahin steht in der
  Datenschutzerklärung: Fotos bleiben, bis das Konto gelöscht wird. Nach dem Bau den Text anpassen.

## Gemeinschaft und Statistik (notiert 12.12.2026, nicht bauen)

- **„Liegt noch da“ statt Up-/Downvotes:** Wer an einer offenen Stelle vorbeikommt, bestätigt mit einem Tipp, dass
  der Müll noch liegt. Ersetzt Abstimmungen, sagt mehr über den Zustand. Entscheidung offen (Simon). Zu klären:
  mit oder ohne Konto (ohne Konto: Turnstile wie beim Markieren), Grenze pro Tag, ob es die Reihenfolge in der
  Route oder die Heatmap beeinflusst, und ob es Fake-Meldungen schützt (dann wie Ergänzungsfoto behandeln).
- **Persönliche Statistik im Profil** mit Aufklappmenüs: Routen, Gruppensammeln (Team-Routen), Markierungen,
  Beseitigungen, aktive Tage, Events. Nur für die Person selbst, Zahlen aus der Datenbank (`my_profile` erweitern),
  nie als Rangliste von Personen. Zu klären: welche Zahlen sich aus heute gespeicherten Daten ergeben (Routen und
  Teilnahmen werden nach 31 Tagen gelöscht, dauerhaft nur `team_totals`), „aktive Tage“ braucht evtl. eine neue
  Zählung ohne Bewegungsprofil.
- **Events mit Teilnahme** (z. B. Aufräumtag im Veedel): Offene Fragen: Wer legt Events an (jedes Konto, nur
  Vereine/Organisationen, Freigabe durch Simon)? Wie wird Teilnahme bestätigt (Code vor Ort, Bestätigung durch
  Veranstalter, Team-Route als Grundlage)? Zählt Teilnahme als „aktiv“ (Grundsatz: wer physisch mitsammelt, zählt)?
  Datenschutz: Teilnehmerlisten nur für Veranstalter, Löschfrist.
