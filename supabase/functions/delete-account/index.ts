// Clean Veedel – Supabase Edge Function "delete-account"
// Eine angemeldete Person löscht ihr eigenes Konto (Entscheidung Simon, 16.12.2026).
//
// Aufruf: POST mit Authorization: Bearer <Zugangsschlüssel der Person> und { "confirm": "LÖSCHEN" } (EN "DELETE").
// Das Wort tippt die Person im Profil ein; hier wird es noch einmal geprüft, damit kein Aufruf aus Versehen löscht.
//
// Ablauf:
//   1. Person aus dem Zugangsschlüssel bestimmen (nie aus dem Body). Die Anmeldung dieser Sitzung darf höchstens
//      REAUTH_MIN Minuten her sein (Claim „amr“, bleibt beim Erneuern des Schlüssels gleich), sonst 403 „reauth“:
//      ein gestohlener, älterer Zugangsschlüssel reicht nicht (Entscheidung Simon, 16.12.2026).
//   2. public.account_delete_prepare(uid): Liste aller Fotos, Verweise auf sie lösen (Migration 20261216_18).
//   3. Fotos über die Storage-API löschen. Schlägt das fehl, bleibt das Konto bestehen (erneut versuchen möglich).
//      Danach Schritt 2 und 3 noch einmal: fängt Fotos ab, die in der Zwischenzeit hochgeladen wurden
//      (Supabase lehnt das Löschen eines Kontos ab, das noch Dateien besitzt).
//   4. Konto löschen (auth.admin.deleteUser, endgültig); die Datenbank räumt über die Fremdschlüssel auf.
// Fehlercodes: auth, reauth, confirm, prepare, photos, delete (Fotos schon gelöscht, Konto noch da).
//
// "Verify JWT" aus (wie submit-report), weil sonst die CORS-Vorabfrage (OPTIONS, ohne Anmeldung) scheitert.
// Die Anmeldung prüft die Funktion selbst (auth.getUser). Keine eigenen Secrets nötig:
// SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY stellt Supabase selbst bereit.

import { createClient } from "npm:@supabase/supabase-js@2";

const ALLOWED_ORIGINS = [
  "https://cleanveedel.de",
  "https://www.cleanveedel.de",
  "https://simonmikus.github.io",
];
const CONFIRM_WORDS = ["LÖSCHEN", "DELETE"];
const BUCKET = "photos";
const CHUNK = 100;   // Dateien je Löschaufruf
const REAUTH_MIN = 15;
// Nur Anmeldearten, die Passwort oder Zugriff aufs Postfach verlangen. Nicht „totp“: einen zweiten Faktor könnte
// sich ein Angreifer mit gestohlenem Schlüssel selbst anlegen und so eine frische Zeit bekommen (Prüfung 16.12.2026).
const FRESH_METHODS = ["password", "recovery", "otp", "magiclink", "email/signup"];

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
  const word = typeof body.confirm === "string" ? body.confirm.trim().toUpperCase() : "";
  if (!CONFIRM_WORDS.includes(word)) return reply(422, { error: "confirm" });

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // 1. Wer ruft auf? Nur aus dem geprüften Zugangsschlüssel.
  const { data: who, error: whoErr } = await db.auth.getUser(jwt);
  const uid = who?.user?.id;
  if (whoErr || !uid) return reply(401, { error: "auth" });
  if (Date.now() / 1000 - authTime(jwt) > REAUTH_MIN * 60) return reply(403, { error: "reauth" });

  // 2. + 3. Fotos bestimmen, Verweise lösen, Dateien löschen; zweiter Durchgang für Uploads in der Zwischenzeit
  let total = 0;
  for (let pass = 0; pass < 2; pass++) {
    const { data: files, error: prepErr } = await db.rpc("account_delete_prepare", { p_user: uid });
    if (prepErr || !Array.isArray(files)) {
      console.error("prepare failed", prepErr?.message);
      return reply(500, { error: "prepare" });
    }
    for (let i = 0; i < files.length; i += CHUNK) {
      const { error: rmErr } = await db.storage.from(BUCKET).remove(files.slice(i, i + CHUNK));
      if (rmErr) {
        console.error("storage remove failed", rmErr.message);
        return reply(500, { error: "photos" });
      }
    }
    total += files.length;
    if (files.length === 0) break;
  }

  // 4. Konto löschen (false = endgültig, nicht nur als gelöscht markieren)
  const { error: delErr } = await db.auth.admin.deleteUser(uid, false);
  if (delErr) {
    console.error("delete user failed", delErr.message);
    return reply(500, { error: "delete" });
  }

  return reply(200, { ok: true, photos: total });
});
