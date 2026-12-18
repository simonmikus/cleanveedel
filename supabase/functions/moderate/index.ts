// Clean Veedel – Supabase Edge Function "moderate"
// Moderation, die Fotodateien löscht (Übergabe Version 5, B3). Alles andere läuft direkt über die mod_*-Funktionen
// der Datenbank (Migration 20261218_19).
//
// Aufruf: POST mit Authorization: Bearer <Zugangsschlüssel der Person> und
//   { "action": "photo",  "report": "<id>", "reason": "person", "photo": "<ordner>/<datei>.jpg" }   Admin, Moderatoren
//   { "action": "delete", "report": "<id>", "reason": "test" }                                      nur Admin
//
// Ablauf: Person aus dem geprüften Zugangsschlüssel bestimmen (nie aus dem Body) → Datenbank prüft Rolle, Grund und
// „nichts Eigenes“ → Datei(en) über die Storage-API löschen (direktes Löschen per SQL lässt Supabase nicht zu) →
// Datenbank löst den Verweis bzw. löscht die Stelle und schreibt das Protokoll. Scheitert das Löschen der Datei,
// bleibt der Verweis stehen und man kann es einfach noch einmal versuchen.
// Endgültig löschen verlangt eine Anmeldung, die höchstens REAUTH_MIN Minuten her ist (wie delete-account).
//
// Fehlercodes: auth, reauth, invalid, photos, sowie die der Datenbank: forbidden, own, reason, not_found, photo.
// "Verify JWT" aus (wie delete-account, sonst scheitert die CORS-Vorabfrage); die Funktion prüft die Anmeldung selbst.
// Keine eigenen Secrets: SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY stellt Supabase bereit.

import { createClient } from "npm:@supabase/supabase-js@2";

const ALLOWED_ORIGINS = [
  "https://cleanveedel.de",
  "https://www.cleanveedel.de",
  "https://simonmikus.github.io",
];
const BUCKET = "photos";
const REAUTH_MIN = 15;
// Wie in delete-account: nur Anmeldearten, die Passwort oder Zugriff aufs Postfach verlangen (nicht „totp“)
const FRESH_METHODS = ["password", "recovery", "otp", "magiclink", "email/signup"];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DB_ERRORS: Record<string, number> = {
  login: 401, forbidden: 403, own: 403, reason: 422, photo: 422, not_found: 404,
};

// Zeitpunkt der Anmeldung dieser Sitzung (Sekunden) aus dem Claim „amr“ des schon geprüften Schlüssels
function authTime(jwt: string): number {
  try {
    let b = jwt.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    b += "=".repeat((4 - (b.length % 4)) % 4);
    const amr = JSON.parse(atob(b)).amr;
    if (!Array.isArray(amr)) return 0;
    return Math.max(0, ...amr
      .filter((a: { method?: unknown }) => FRESH_METHODS.includes(String(a?.method)))
      .map((a: { timestamp?: unknown }) => Number(a?.timestamp) || 0));
  } catch {
    return 0;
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

Deno.serve(async (req) => {
  const cors = corsHeaders(req.headers.get("Origin") ?? "");
  const reply = (status: number, body: unknown) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "POST") return reply(405, { error: "method" });

  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "").trim();
  if (!jwt) return reply(401, { error: "auth" });

  let body: Record<string, unknown> = {};
  try { body = await req.json(); } catch { return reply(422, { error: "invalid" }); }
  const action = body?.action, report = body?.report, reason = body?.reason, photo = body?.photo;
  if ((action !== "photo" && action !== "delete") || typeof report !== "string" || !UUID.test(report)
    || typeof reason !== "string" || (action === "photo" && typeof photo !== "string")) {
    return reply(422, { error: "invalid" });
  }

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Wer ruft auf? Nur aus dem geprüften Zugangsschlüssel.
  const { data: who, error: whoErr } = await db.auth.getUser(jwt);
  const uid = who?.user?.id;
  if (whoErr || !uid) return reply(401, { error: "auth" });

  const dbError = (step: string, message: string) => {
    if (message in DB_ERRORS) return reply(DB_ERRORS[message], { error: message });
    console.error(step, message);
    return reply(500, { error: "db" });
  };
  const args = { p_actor: uid, p_report: report, p_reason: reason };

  if (action === "photo") {
    const { error } = await db.rpc("mod_photo_check", { ...args, p_photo: photo });
    if (error) return dbError("photo_check", error.message);
    const { error: rmErr } = await db.storage.from(BUCKET).remove([photo as string]);
    if (rmErr) {
      console.error("storage remove failed", rmErr.message);
      return reply(500, { error: "photos" });
    }
    const { error: doneErr } = await db.rpc("mod_photo_done", { ...args, p_photo: photo });
    if (doneErr) return dbError("photo_done", doneErr.message);
    return reply(200, { ok: true });
  }

  // Endgültig löschen: erst die Rolle (nur Admins erfahren überhaupt etwas von „reauth“), dann die frische Anmeldung
  const { data: files, error } = await db.rpc("mod_delete_check", args);
  if (error) return dbError("delete_check", error.message);
  if (Date.now() / 1000 - authTime(jwt) > REAUTH_MIN * 60) return reply(403, { error: "reauth" });
  if (Array.isArray(files) && files.length) {
    const { error: rmErr } = await db.storage.from(BUCKET).remove(files);
    if (rmErr) {
      console.error("storage remove failed", rmErr.message);
      return reply(500, { error: "photos" });
    }
  }
  const { data: counts, error: doneErr } = await db.rpc("mod_delete_done", args);
  if (doneErr) return dbError("delete_done", doneErr.message);
  // Zweiter Durchgang: ein Foto, das zwischen Prüfung und Löschen dazukam, hat jetzt keinen Verweis mehr
  const { files: left, ...rest } = (counts ?? {}) as { files?: string[] };
  const extra = (left ?? []).filter((f) => !(files ?? []).includes(f));
  if (extra.length) {
    const { error: rmErr } = await db.storage.from(BUCKET).remove(extra);
    if (rmErr) console.error("storage remove failed (second pass)", rmErr.message);
  }
  return reply(200, { ok: true, ...rest });
});
