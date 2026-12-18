// Clean Veedel – Supabase Edge Function "cleanup-photos"
// Löscht einmal am Tag verwaiste Fotos (Migration 20261218_22). Aufruf durch pg_cron über pg_net, POST ohne Inhalt.
//
// Kein Schlüssel nötig ("Verify JWT" aus): Die Funktion nimmt keine Eingaben an. Was gelöscht wird, bestimmt allein die
// Datenbank (photo_cleanup_start), höchstens ein Lauf in 20 Stunden. Die Antwort verrät nichts über Dateien.
// Keine eigenen Secrets: SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY stellt Supabase bereit.

import { createClient } from "npm:@supabase/supabase-js@2";

const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply(405, { error: "method" });
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: files, error } = await db.rpc("photo_cleanup_start");
  if (error || !Array.isArray(files)) {
    console.error("photo_cleanup_start", error?.message);
    return reply(500, { error: "db" });
  }
  if (files.length) {
    const { error: rmErr } = await db.storage.from("photos").remove(files);
    if (rmErr) {
      console.error("storage remove failed", rmErr.message);   // nächster Lauf versucht es erneut
      return reply(500, { error: "photos" });
    }
    console.log("verwaiste Fotos gelöscht:", files.length);
  }
  return reply(200, { ok: true });
});
