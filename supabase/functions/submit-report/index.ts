// Clean Veedel – Supabase Edge Function "submit-report"
// Nimmt Meldungen ohne Konto an. Speichert nur, wenn
//   1. Cloudflare Turnstile den Menschen bestätigt,
//   2. die Stelle in Köln liegt,
//   3. dort in den letzten 24 Stunden noch nichts gemeldet wurde.
//
// Nötiges Secret (Edge Functions → Secrets): TURNSTILE_SECRET
// SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY stellt Supabase selbst bereit.

import { createClient } from "npm:@supabase/supabase-js@2";

const ALLOWED_ORIGINS = [
  "https://cleanveedel.de",
  "https://www.cleanveedel.de",
  "https://simonmikus.github.io",
];
const ALLOWED_HOSTS = ["cleanveedel.de", "www.cleanveedel.de", "simonmikus.github.io"];
const CATEGORIES = ["kleinmuell", "sperrmuell", "glas", "sonstiges"];
const KOELN = { minLat: 50.83, maxLat: 51.09, minLng: 6.77, maxLng: 7.17 };
// ca. 25 m im Umkreis gelten als "dieselbe Stelle"
const NEAR_LAT = 0.00025;
const NEAR_LNG = 0.0004;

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

  const lat = Number(body.lat);
  const lng = Number(body.lng);
  const category = String(body.category ?? "");
  const description =
    typeof body.description === "string" && body.description.trim()
      ? body.description.trim().slice(0, 500)
      : null;
  const token = typeof body.token === "string" ? body.token : "";

  if (!Number.isFinite(lat) || !Number.isFinite(lng) || !CATEGORIES.includes(category) || !token) {
    return reply(422, { error: "invalid" });
  }
  if (lat < KOELN.minLat || lat > KOELN.maxLat || lng < KOELN.minLng || lng > KOELN.maxLng) {
    return reply(422, { error: "outside" });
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

  // 3. Doppelte Meldung an derselben Stelle in den letzten 24 Stunden?
  const since = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
  const { count, error: dupError } = await db
    .from("reports")
    .select("id", { count: "exact", head: true })
    .eq("status", "open")
    .gte("created_at", since)
    .gte("lat", lat - NEAR_LAT).lte("lat", lat + NEAR_LAT)
    .gte("lng", lng - NEAR_LNG).lte("lng", lng + NEAR_LNG);
  if (dupError) return reply(500, { error: "db" });
  if ((count ?? 0) > 0) return reply(409, { error: "duplicate" });

  const { data, error } = await db
    .from("reports")
    .insert({ lat, lng, category, description })
    .select("id, lat, lng, category, created_at")
    .single();
  if (error) return reply(500, { error: "db" });

  return reply(201, { report: data });
});
