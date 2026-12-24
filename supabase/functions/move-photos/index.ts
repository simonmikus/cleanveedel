// Clean Veedel – Supabase Edge Function "move-photos" (einmalig, Migration 20261224_29, danach löschen)
// Verschiebt alte Fotos aus dem Ordner <photo_key>/ auf einen eigenen Zufallsnamen <uuid>.jpg und lässt die
// Datenbank Eigentümer und Pfade nachtragen (photo_move_start / photo_move_done, nur service_role).
//
// Kein Schlüssel nötig ("Verify JWT" aus): Die Funktion nimmt keine Eingaben an, was verschoben wird, bestimmt
// allein die Datenbank. Ein zweiter Aufruf findet nichts mehr (oder nur Fotos, die inzwischen dazugekommen sind).
// Die Antwort nennt nur Zahlen, keine Dateinamen.

import { createClient } from "npm:@supabase/supabase-js@2";

const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply(405, { error: "method" });
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: list, error } = await db.rpc("photo_move_start");
  if (error || !Array.isArray(list)) {
    console.error("photo_move_start", error?.message);
    return reply(500, { error: "db" });
  }
  let moved = 0, failed = 0;
  for (const m of list as { old: string; new: string }[]) {
    // Scheiterte ein früherer Lauf nach dem Verschieben, fehlt die alte Datei schon: dann nur nachtragen
    const { error: mvErr } = await db.storage.from("photos").move(m.old, m.new);
    if (mvErr) console.error("move", mvErr.message);
    const { data: ok, error: doneErr } = await db.rpc("photo_move_done", { p_old: m.old, p_new: m.new });
    if (doneErr) console.error("photo_move_done", doneErr.message);
    if (ok === true) moved++; else failed++;
  }
  console.log("Fotos verschoben:", moved, "fehlgeschlagen:", failed);
  return reply(failed ? 500 : 200, { moved, failed });
});
