// Tests für supabase/functions/submit-report/mail.ts (ohne echten Versand)
// Ausführen: deno test supabase/functions/tests/mail_test.ts
import { buildContactMail, sendContactMail } from "../submit-report/mail.ts";

const eq = (a: unknown, b: unknown, what: string) => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${what}: ${JSON.stringify(a)} != ${JSON.stringify(b)}`);
};
const msg = { topics: ["feedback", "vernetzen"], name: "Anna\r\nBcc: x@y.de", email: "anna@example.org", body: "Hallo\nzweite Zeile" };
const env = (vals: Record<string, string>) => (k: string) => vals[k];
const full = env({ RESEND_API_KEY: "re_test", CONTACT_TO: "to@example.org", CONTACT_FROM: "CV <f@cleanveedel.de>" });

Deno.test("Mail: Betreff, Reply-To, Zeilenumbrüche im Namen entfernt", () => {
  const m = buildContactMail(msg, "CV <f@cleanveedel.de>", "to@example.org");
  eq(m.subject, "Kontaktformular: Feedback, Vernetzen", "subject");
  eq(m.reply_to, "anna@example.org", "reply_to");
  eq(m.to, ["to@example.org"], "to");
  const text = String(m.text);
  if (!text.includes("Name: Anna Bcc: x@y.de\n")) throw new Error("Name nicht einzeilig: " + text);
  if (!text.includes("Hallo\nzweite Zeile")) throw new Error("Text fehlt");
});

Deno.test("Mail: ungültige Absenderadresse → kein Reply-To, keine Themen", () => {
  const m = buildContactMail({ topics: null, name: null, email: "kein mail", body: "x" }, "f", "t");
  eq("reply_to" in m, false, "reply_to");
  eq(m.subject, "Kontaktformular", "subject");
});

Deno.test("Versand: fehlendes Secret → skipped, kein Aufruf", async () => {
  let called = false;
  const r = await sendContactMail(msg, env({ RESEND_API_KEY: "k" }), (() => { called = true; }) as unknown as typeof fetch);
  eq(r, "skipped", "result"); eq(called, false, "called");
});

Deno.test("Versand: richtiger Aufruf an Resend → sent", async () => {
  let url = "", init: RequestInit = {};
  const r = await sendContactMail(msg, full, (async (u: string, i: RequestInit) => {
    url = u; init = i; return new Response("{}", { status: 200 });
  }) as unknown as typeof fetch);
  eq(r, "sent", "result");
  eq(url, "https://api.resend.com/emails", "url");
  eq((init.headers as Record<string, string>).Authorization, "Bearer re_test", "auth");
  eq(JSON.parse(String(init.body)).from, "CV <f@cleanveedel.de>", "from");
});

Deno.test("Versand: Fehlerantwort und Netzwerkfehler → failed, keine Ausnahme", async () => {
  eq(await sendContactMail(msg, full, (async () => new Response("bad", { status: 422 })) as unknown as typeof fetch), "failed", "422");
  eq(await sendContactMail(msg, full, (async () => { throw new Error("net"); }) as unknown as typeof fetch), "failed", "net");
});
