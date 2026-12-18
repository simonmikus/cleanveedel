// Clean Veedel – Supabase Edge Function "cleanup-photos"
// Löscht einmal am Tag verwaiste Fotos (Migrationen 20261218_22 und _23). Aufruf durch pg_cron über pg_net, POST ohne Inhalt.
//
// Kein Schlüssel nötig ("Verify JWT" aus): Die Funktion nimmt keine Eingaben an. Was gelöscht wird, bestimmt allein die
// Datenbank (photo_cleanup_start), höchstens ein Lauf in 20 Stunden
// (nach einem Fehler in einer Stunde). Das Ergebnis steht in der Tabelle housekeeping. Die Antwort verrät nichts über Dateien.
// Keine eigenen Secrets: SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY stellt Supabase bereit.

import { createClient } from "npm:@supabase/supabase-js@2";

const CHUNK = 100;
const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply(405, { error: "method" });
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: files, error } = await db.rpc("photo_cleanup_start");
  if (error) {
    console.error("photo_cleanup_start", error.message);
    return reply(500, { error: "db" });
  }
  if (!Array.isArray(files)) return reply(200, { ok: true });   // gesperrt: heute schon gelaufen

  // In Blöcken: scheitert einer, kommen die anderen trotzdem dran. Gezählt wird, was wirklich gelöscht ist.
  let deleted = 0, failed = 0;
  for (let i = 0; i < files.length; i += CHUNK) {
    const part = files.slice(i, i + CHUNK);
    const { data, error: rmErr } = await db.storage.from("photos").remove(part);
    if (rmErr) console.error("storage remove failed", rmErr.message);
    const n = rmErr ? 0 : (data?.length ?? 0);
    deleted += n;
    failed += part.length - n;
  }
  const { error: doneErr } = await db.rpc("photo_cleanup_done", { p_deleted: deleted, p_failed: failed });
  if (doneErr) console.error("photo_cleanup_done", doneErr.message);
  if (files.length) console.log("verwaiste Fotos gelöscht:", deleted, "fehlgeschlagen:", failed);
  return failed || doneErr ? reply(500, { error: "photos" }) : reply(200, { ok: true });
});
