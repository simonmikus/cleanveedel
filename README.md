# Clean Veedel

🇩🇪 [Deutsch](#deutsch) · 🇬🇧 [English](#english)

---

## Deutsch

**Clean Veedel ist eine Karte, auf der Kölnerinnen und Kölner Müll melden und selbst beseitigen können.**

Eine Heatmap zeigt auf einen Blick, wo in der Stadt am meisten Müll liegt. Wer etwas aufräumt, hakt die Meldung ab und sammelt Punkte. So sollen möglichst viele Menschen mit anpacken und Köln sauberer wird.

> Status: Pilotprojekt in Entwicklung. Start in Köln, später weitere Städte.

### Geplante Funktionen

- **Müll melden ohne Konto**, mit Konto auch mit Foto
- **Heatmap** der gemeldeten Stellen
- **Als beseitigt abhaken**, mit Vorher-Nachher-Foto und Angabe, wie entsorgt wurde (mitgenommen, mit dem Auto weggebracht, Aufwand)
- **Profil mit Punkten** für alle, die Müll beseitigen
- **Schutz vor Fake-Meldungen** (Spamschutz, Prüfung der Fotos, Regeln auf dem Server)
- Deutsch und Englisch, Fokus auf Smartphone-Nutzung, keine Cookies und keine Banner

### Ziel des Pilots

200 aktive Aufräumer in den ersten drei Monaten.

### Technik

Statische Website über GitHub Pages, Datenbank und Konten über Supabase, Spamschutz über Cloudflare Turnstile. Die Prüfung der Meldungen und die Punktevergabe laufen auf dem Server, nie im Browser.

### Lizenz

Der Quellcode steht unter der [GNU AGPL 3.0](LICENSE). Fremde Bestandteile (Schriften, Bibliotheken, Kartendaten) behalten ihre eigene Lizenz.

---

## English

**Clean Veedel is a map where people in Cologne report litter and clean it up themselves.** (“Veedel” is Cologne for neighbourhood.)

A heatmap shows at a glance where most litter lies. Whoever cleans a spot checks it off and collects points. The aim: as many people as possible lend a hand and Cologne gets cleaner.

> Status: pilot project in development. Starting in Cologne, more cities later.

### Planned features

- **Report litter without an account**, with an account also with a photo
- **Heatmap** of the reported spots
- **Check spots off**, with before and after photos and how the litter was disposed of
- **Profile with points** for everyone who cleans up
- **Protection against fake reports** (spam protection, photo checks, rules on the server)
- German and English, mobile first, no cookies and no banners

### Pilot goal

200 active members in the first three months.

### Technology

Static website on GitHub Pages, database and accounts on Supabase, spam protection by Cloudflare Turnstile. Reports are checked and points awarded on the server, never in the browser.

### Licence

The source code is licensed under the [GNU AGPL 3.0](LICENSE). Third-party parts (fonts, libraries, map data) keep their own licences.
