// Clean Veedel – Benachrichtigung über neue Kontaktnachrichten per E-Mail (Resend)
// Die Nachricht ist zu diesem Zeitpunkt schon in der Tabelle messages gespeichert.
// Schlägt der Versand fehl, geht nichts verloren; der Fehler landet nur im Log.
//
// Secrets (Edge Functions → Secrets):
//   RESEND_API_KEY  – API-Schlüssel von Resend (nie ins Repo)
//   CONTACT_TO      – Empfängeradresse (Projektpostfach)
//   CONTACT_FROM    – Absender auf einer bei Resend bestätigten Domain,
//                     z. B. "Clean Veedel <formular@cleanveedel.de>"
// Fehlt eines davon, wird keine Mail verschickt.

export type ContactMessage = {
  topics: string[] | null;
  name: string | null;
  email: string;
  body: string;
};

const TOPIC_LABELS: Record<string, string> = {
  verbesserung: "Verbesserung",
  feedback: "Feedback",
  vernetzen: "Vernetzen",
  sonstiges: "Sonstiges",
};

// Einfache Prüfung, damit Resend nicht wegen einer ungültigen Reply-To-Adresse ablehnt
const EMAIL = /^[^\s@<>"(),;:\\]+@[^\s@<>"(),;:\\]+\.[^\s@<>"(),;:\\]+$/;

const oneLine = (s: string) => s.replace(/[\r\n\t]+/g, " ").trim();

export function buildContactMail(msg: ContactMessage, from: string, to: string) {
  const topics = (msg.topics ?? []).map((t) => TOPIC_LABELS[t] ?? t);
  const name = msg.name ? oneLine(msg.name) : "";
  const subject = "Kontaktformular" + (topics.length ? ": " + topics.join(", ") : "");
  const text = [
    "Neue Nachricht über das Kontaktformular auf cleanveedel.de",
    "Achtung: Die Absenderadresse ist nicht bestätigt. Vor dem Antworten prüfen, keine Links blind öffnen.",
    "",
    "Name: " + (name || "(nicht angegeben)"),
    "E-Mail: " + oneLine(msg.email),
    "Themen: " + (topics.length ? topics.join(", ") : "(keine)"),
    "",
    msg.body,
    "",
    "--",
    "Auch gespeichert in Supabase, Tabelle messages (Löschung nach 12 Monaten).",
  ].join("\n");

  const mail: Record<string, unknown> = { from, to: [to], subject, text };
  if (EMAIL.test(msg.email)) mail.reply_to = msg.email;
  return mail;
}

export async function sendContactMail(
  msg: ContactMessage,
  env: (key: string) => string | undefined = (k) => Deno.env.get(k),
  doFetch: typeof fetch = fetch,
): Promise<"sent" | "skipped" | "failed"> {
  const key = env("RESEND_API_KEY");
  const to = env("CONTACT_TO");
  const from = env("CONTACT_FROM");
  if (!key || !to || !from) {
    console.warn("contact mail skipped: RESEND_API_KEY, CONTACT_TO or CONTACT_FROM missing");
    return "skipped";
  }
  try {
    const res = await doFetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { "Authorization": "Bearer " + key, "Content-Type": "application/json" },
      body: JSON.stringify(buildContactMail(msg, from, to)),
      signal: AbortSignal.timeout(8000),
    });
    if (!res.ok) {
      // Nur Status und Fehlername loggen; der Fehlertext kann Adressen enthalten
      let name = "";
      try { name = String((await res.json())?.name ?? ""); } catch { /* kein JSON */ }
      console.error("contact mail failed:", res.status, name.slice(0, 60));
      return "failed";
    }
    return "sent";
  } catch (err) {
    console.error("contact mail failed:", err instanceof Error ? err.name : "error");
    return "failed";
  }
}
