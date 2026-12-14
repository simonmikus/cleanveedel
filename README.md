# Clean Veedel

🇩🇪 [Deutsch](#deutsch) · 🇬🇧 [English](#english)

---

## Deutsch

**Clean Veedel ist eine Karte, auf der Kölnerinnen und Kölner Müll melden und selbst beseitigen können.**

Eine Heatmap zeigt auf einen Blick, wo in der Stadt am meisten Müll liegt. Wer etwas aufräumt, hakt die Meldung ab und sammelt Punkte. So sollen möglichst viele Menschen mit anpacken und Köln sauberer wird.

> Status: Pilotprojekt in Entwicklung. Start in Köln, später weitere Städte.

### Geplante Funktionen

- **Müll melden ohne Konto**, mit Foto und Standort
- **Heatmap** der gemeldeten Stellen
- **Als beseitigt abhaken**, mit Vorher-Nachher-Foto und Angabe, wie entsorgt wurde (mitgenommen, mit dem Auto weggebracht, Aufwand)
- **Profil mit Punkten** für alle, die Müll beseitigen
- **Schutz vor Fake-Meldungen** (Spamschutz, Prüfung der Fotos, Regeln auf dem Server)
- Deutsch und Englisch, Fokus auf Smartphone-Nutzung, keine Cookies und keine Banner

### Ziel des Pilots

200 aktive Aufräumer in den ersten drei Monaten.

### Technik

Statische Website über GitHub Pages, Datenbank und Konten über Supabase, Spamschutz über Cloudflare Turnstile. Die Prüfung der Meldungen und die Punktevergabe laufen in der Datenbank, nicht im Browser.

### Lizenz

Der Code steht unter der [GNU Affero General Public License v3.0](LICENSE) (AGPL-3.0).
