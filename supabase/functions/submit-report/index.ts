// Clean Veedel – Supabase Edge Function "submit-report"
// Alles, was ohne Konto passiert, läuft hier durch und braucht Cloudflare Turnstile:
//   type "report"  (Standard) – Müll melden: Stadtgrenze, Duplikate (10 m / 24 h) und Wortfilter prüft die Datenbank.
//                              Mehrere Kategorien als Liste "categories"; "category" (eine) bleibt für ältere Seitenstände.
//   type "mark"              – als weggeräumt markieren (rotes „?“, Prüfung mit Konto nötig)
//   type "message"           – Kontaktnachricht (landet in der Tabelle messages)
//
// Nötiges Secret (Edge Functions → Secrets): TURNSTILE_SECRET
// Optional für Kontaktmails: RESEND_API_KEY (nur Versandrecht, Domain cleanveedel.de). Fehlt es, wird nur gespeichert.
// Optional: CONTACT_NOTIFY_TO (Standard: kontakt@cleanveedel.de, leitet Cloudflare an Simon weiter)
// SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY stellt Supabase selbst bereit.

import { createClient } from "npm:@supabase/supabase-js@2";

const ALLOWED_ORIGINS = [
  "https://cleanveedel.de",
  "https://www.cleanveedel.de",
  "https://simonmikus.github.io",
];
const ALLOWED_HOSTS = ["cleanveedel.de", "www.cleanveedel.de", "simonmikus.github.io"];
// Feste Liste wie public.cv_categories() (Migration 20261205_14). Müll, dann Gefahr.
const CATEGORIES = [
  "kippen", "plastik", "papier", "flaschen", "glas", "sperrmuell", "sonstiges",
  "scherben", "gefahr", "lebensgefahr",
];
// Nur für ältere Seitenstände, die noch eine einzelne alte Kategorie schicken
const LEGACY = ["kleinmuell"];
// Gleiche Liste wie messages_topics_check (Migration 20261224_27) und TOPICS in index.html.
// "event" = Event-Anmeldung (Übergabe Version 7, A4). Unbekannte Themen werden still weggelassen.
const TOPICS = ["event", "verbesserung", "feedback", "vernetzen", "sonstiges"];
// Grobes Rechteck als Vorfilter; die echte Stadtgrenze prüft die Datenbank
const KOELN = { minLat: 50.83, maxLat: 51.09, minLng: 6.77, maxLng: 7.17 };
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Einfache Prüfung der Adresse (keine Leerzeichen, Zeilenumbrüche oder zweites @)
const EMAIL = /^[^\s@<>",;]+@[^\s@<>",;]+\.[^\s@<>",;]{2,}$/;
const FROM = "Clean Veedel <noreply@cleanveedel.de>";
const REPLY_TO = "kontakt@cleanveedel.de";
// Schutz der Absenderdomain: höchstens 1 Bestätigung je Adresse und Stunde, insgesamt höchstens 30 je Stunde
const CONFIRM_PER_ADDRESS_PER_HOUR = 1;
const CONFIRM_TOTAL_PER_HOUR = 30;

// Links im Text der Besuchenden entfernen, damit die Bestätigung nicht als Spam-/Phishing-Träger taugt
const stripLinks = (s: string) =>
  s.replace(/(https?:\/\/|www\.)\S+/gi, "[Link entfernt]").replace(/\S+@\S+\.\S+/g, "[E-Mail entfernt]");

async function sendMail(payload: Record<string, unknown>, key: string, idempotencyKey: string) {
  try {
    const res = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${key}`,
        "Content-Type": "application/json",
        "Idempotency-Key": idempotencyKey,
      },
      body: JSON.stringify(payload),
      signal: AbortSignal.timeout(5000),
    });
    if (!res.ok) console.error("resend status", res.status);
    return res.ok;
  } catch {
    console.error("resend unreachable");
    return false;
  }
}

function corsHeaders(origin: string) {
  return {
    "Access-Control-Allow-Origin": ALLOWED_ORIGINS.includes(origin) ? origin : ALLOWED_ORIGINS[0],
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers": "content-type, apikey, authorization, x-client-info",
    "Vary": "Origin",
  };
}

const str = (v: unknown, max: number) =>
  typeof v === "string" && v.trim() ? v.trim().slice(0, max) : null;

Deno.serve(async (req) => {
  const cors = corsHeaders(req.headers.get("Origin") ?? "");
  const reply = (status: number, body: unknown) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { ...cors, "Content-Type": "application/json" },
    });

  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "POST") return reply(405, { error: "method" });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return reply(400, { error: "json" });
  }

  const type = body.type ?? "report";
  const token = typeof body.token === "string" ? body.token : "";
  if (!token) return reply(422, { error: "invalid" });

  // Eingaben prüfen, bevor Turnstile verbraucht wird
  let report: { lat: number; lng: number; categories: string[]; description: string | null } | null = null;
  let reportId = "";
  let message: { topics: string[] | null; name: string | null; email: string; body: string } | null = null;
  let lang = "de";

  if (type === "report") {
    const lat = Number(body.lat);
    const lng = Number(body.lng);
    // Liste: jeder Wert muss erlaubt sein (sonst ablehnen, nicht still weglassen), ohne doppelte
    let categories: string[] = [];
    if (Array.isArray(body.categories)) {
      if (body.categories.length > CATEGORIES.length) return reply(422, { error: "invalid" });
      if (!body.categories.every((c) => typeof c === "string" && CATEGORIES.includes(c))) {
        return reply(422, { error: "invalid" });
      }
      categories = CATEGORIES.filter((c) => (body.categories as string[]).includes(c));
    } else if (typeof body.category === "string" && [...CATEGORIES, ...LEGACY].includes(body.category)) {
      categories = [body.category];
    }
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || categories.length === 0) {
      return reply(422, { error: "invalid" });
    }
    if (lat < KOELN.minLat || lat > KOELN.maxLat || lng < KOELN.minLng || lng > KOELN.maxLng) {
      return reply(422, { error: "outside" });
    }
    report = { lat, lng, categories, description: str(body.description, 500) };
  } else if (type === "mark") {
    reportId = String(body.report_id ?? "");
    if (!UUID.test(reportId)) return reply(422, { error: "invalid" });
  } else if (type === "message") {
    const email = str(body.email, 200)?.toLowerCase() ?? null;
    const text = str(body.body, 3000);
    lang = body.lang === "en" ? "en" : "de";
    // Mehrere Themen möglich; "topic" (ein Thema) bleibt für ältere Seitenstände erlaubt
    const raw = Array.isArray(body.topics) ? body.topics : [body.topic];
    if (raw.length > 10) return reply(422, { error: "invalid" });
    const topics = TOPICS.filter((t) => raw.includes(t));
    if (!email || !EMAIL.test(email) || !text) return reply(422, { error: "invalid" });
    message = { topics: topics.length ? topics : null, name: str(body.name, 80), email, body: text };
  } else {
    return reply(422, { error: "invalid" });
  }

  // 1. Turnstile beim Server von Cloudflare prüfen
  const secret = Deno.env.get("TURNSTILE_SECRET");
  if (!secret) return reply(500, { error: "config" });

  const form = new FormData();
  form.append("secret", secret);
  form.append("response", token);
  const ip = req.headers.get("cf-connecting-ip") ?? req.headers.get("x-forwarded-for")?.split(",")[0]?.trim();
  if (ip) form.append("remoteip", ip);

  let check: { success?: boolean; hostname?: string };
  try {
    const res = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method: "POST",
      body: form,
    });
    check = await res.json();
  } catch {
    return reply(502, { error: "turnstile_unreachable" });
  }
  if (!check.success || !ALLOWED_HOSTS.includes(check.hostname ?? "")) {
    return reply(403, { error: "captcha" });
  }

  // 2. Datenbank mit Server-Rechten (nur hier, nie im Browser)
  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );

  if (report) {
    // Stadtgrenze, Duplikate (10 m / 24 h), Kategorien und Stadtteil prüft der Trigger on_report_insert.
    // Ältere Seitenstände (nur "category"): der Trigger macht daraus die Liste.
    const row = report.categories.length === 1 && LEGACY.includes(report.categories[0])
      ? { lat: report.lat, lng: report.lng, category: report.categories[0], description: report.description }
      : report;
    const { data, error } = await db
      .from("reports")
      .insert(row)
      .select("id, lat, lng, category, categories, danger, deadly, description, photo_path, status, mark_count, stadtteil, created_at, cleaned_at")
      .single();
    if (error) {
      if (error.message.includes("duplicate")) {
        // Die vorhandene Meldung (öffentlich sichtbar), damit die Seite „Meldung erweitern“ anbieten kann
        const id = typeof error.details === "string" && UUID.test(error.details) ? error.details : null;
        return reply(409, { error: "duplicate", report_id: id });
      }
      if (error.message.includes("outside")) return reply(422, { error: "outside" });
      if (error.message.includes("wording")) return reply(422, { error: "wording" });
      return reply(500, { error: "db" });
    }
    return reply(201, { report: data });
  }

  if (reportId) {
    const { data, error } = await db.rpc("mark_report", { p_report: reportId });
    if (error) return reply(500, { error: "db" });
    if (!data) return reply(409, { error: "not_open" });
    return reply(200, { ok: true });
  }

  // Bestätigung nur, wenn die Grenzen nicht erreicht sind (vor dem Speichern prüfen, sonst zählt die neue Nachricht mit)
  const resendKey = Deno.env.get("RESEND_API_KEY");
  let confirm = false;
  if (resendKey) {
    const since = new Date(Date.now() - 60 * 60 * 1000).toISOString();
    const [{ count: sameAddress }, { count: total }] = await Promise.all([
      db.from("messages").select("id", { count: "exact", head: true }).eq("email", message!.email).gte("created_at", since),
      db.from("messages").select("id", { count: "exact", head: true }).gte("created_at", since),
    ]);
    confirm = (sameAddress ?? 1) < CONFIRM_PER_ADDRESS_PER_HOUR && (total ?? CONFIRM_TOTAL_PER_HOUR) < CONFIRM_TOTAL_PER_HOUR;
  }

  const { data: saved, error } = await db.from("messages").insert(message!).select("id").single();
  if (error) return reply(500, { error: "db" });

  // Mails sind Zugabe: Fehler hier verhindern das Speichern nie
  if (resendKey && saved) {
    const m = message!;
    const notifyTo = Deno.env.get("CONTACT_NOTIFY_TO") ?? REPLY_TO;
    const topics = m.topics?.join(", ") ?? "–";
    const jobs = [
      sendMail({
        from: FROM, to: [notifyTo], reply_to: m.email,
        // Eigener Betreff für Event-Anmeldungen, damit Gmail sie einsortieren kann
        subject: m.topics?.includes("event") ? "Event-Anmeldung über cleanveedel.de" : "Neue Kontaktnachricht über cleanveedel.de",
        text: `Von: ${m.name ?? "–"} <${m.email}>\nThemen: ${topics}\n\n${m.body}\n`,
      }, resendKey, `notify-${saved.id}`),
    ];
    if (confirm) {
      const quote = stripLinks(m.body).slice(0, 1000);
      const greetName = m.name ? " " + stripLinks(m.name) : "";
      const de = {
        subject: "Deine Nachricht an Clean Veedel ist angekommen",
        text: `Hallo${greetName},\n\ndanke für deine Nachricht. Wir haben sie erhalten und melden uns, so bald wir können.\n\nDas hast du uns geschrieben:\n\n${quote}\n\n--\nClean Veedel · Zusammen für saubere Veedel.\nDu bekommst diese Mail, weil jemand das Kontaktformular auf cleanveedel.de mit dieser Adresse ausgefüllt hat. Warst du das nicht, kannst du sie ignorieren. Wir schicken dir keine weiteren Mails.\nAntworten gehen an ${REPLY_TO}.\n`,
      };
      const en = {
        subject: "We received your message to Clean Veedel",
        text: `Hello${greetName},\n\nthanks for your message. We have received it and will get back to you as soon as we can.\n\nThis is what you wrote:\n\n${quote}\n\n--\nClean Veedel · Together for clean neighbourhoods.\nYou are receiving this because someone filled in the contact form on cleanveedel.de with this address. If that was not you, you can ignore it. We will not send you further e-mails.\nReplies go to ${REPLY_TO}.\n`,
      };
      const c = lang === "en" ? en : de;
      jobs.push(sendMail({ from: FROM, to: [m.email], reply_to: REPLY_TO, subject: c.subject, text: c.text }, resendKey, `confirm-${saved.id}`));
    }
    await Promise.allSettled(jobs);
  }
  return reply(201, { ok: true });
});
