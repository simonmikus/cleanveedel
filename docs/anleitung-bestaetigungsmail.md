# Bestätigungsmail einschalten (für Simon)

Reihenfolge wichtig: **Erst** muss die neue Seite live sein (auch der PR mit den Nachbesserungen aus der Prüfung gemergt), **dann** umschalten.
Sonst sehen neue Leute nach dem Registrieren nur „Fehler“. Bestehende Konten bleiben gültig.
Keine Passwörter oder Schlüssel in dieses Repo oder in den Chat kopieren.

## 1. Mailversand prüfen (ist seit „Passwort vergessen“ eingerichtet)

Supabase → Authentication → Emails → SMTP Settings:

- „Enable custom SMTP“ ist an, Host `smtp.resend.com`, Nutzer `resend`.
- Sender email: `noreply@cleanveedel.de`, Sender name: `Clean Veedel`.
- Das Passwortfeld nicht anfassen. Es enthält den Resend-Schlüssel.

In Resend ist nichts zu tun: Die Domain ist freigeschaltet, Zählpixel und Klick-Zählung sind aus (geprüft 18.12.2026).
Ein Feld „Antwort an“ gibt es in Supabase nicht. Darum steht `kontakt@cleanveedel.de` unten in jeder Mail.

## 2. Rücksprung-Adresse prüfen

Supabase → Authentication → URL Configuration: Site URL `https://cleanveedel.de`, unter Redirect URLs steht
`https://cleanveedel.de/**` (oder mindestens `https://cleanveedel.de/` und `https://cleanveedel.de/index.html`).

## 3. Vorlagen einfügen

Supabase → Authentication → Emails → Templates. Den alten Text vorher in eine Datei kopieren.

| Vorlage | Betreff | Inhalt |
| --- | --- | --- |
| Confirm signup | Willkommen bei Clean Veedel – bitte bestätige deine E-Mail | alles aus `docs/mails/bestaetigung.html` |
| Reset password | Neues Passwort für Clean Veedel | alles aus `docs/mails/passwort.html` |

## 4. Einschalten

Supabase → Authentication → Sign In / Providers → Email → **Confirm email** an → Save.

Authentication → Rate Limits: „emails per hour“ ansehen. Für den 10.01.2027 (Aktion) mindestens 50 einstellen.
Resend erlaubt im kostenlosen Tarif 100 Mails pro Tag und 3.000 pro Monat, Kontaktmails und „Passwort vergessen“ mitgezählt.
Ist das Tageslimit erreicht, klappt Registrieren bis zum nächsten Tag nicht. Rechnest du am 10.01. mit mehr als etwa
80 neuen Konten: vorher den größeren Tarif prüfen oder „Confirm email“ erst danach einschalten.

## 5. Testen

1. Mit einer Gmail- und einer web.de-Adresse registrieren. Die Seite sagt „Fast geschafft!“.
2. Vor dem Bestätigen anmelden: muss abgelehnt werden („Bitte bestätige zuerst deine E-Mail“).
3. Mail ansehen: Posteingang oder Spam? Am Handy und im dunklen Modus lesbar?
4. Knopf antippen: cleanveedel.de öffnet sich mit „E-Mail bestätigt! Leg jetzt dein Passwort fest“. Dasselbe Passwort wie
   bei der Registrierung und ein anderes ausprobieren, beides muss anmelden.
5. „Passwort vergessen“ einmal testen.

Klappt etwas nicht: „Confirm email“ wieder aus. Unbestätigte Konten danach unter Authentication → Users löschen, sonst
können sie beim nächsten Registrieren stören. Alles andere läuft wie vorher.
