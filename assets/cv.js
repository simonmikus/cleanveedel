// Clean Veedel – gemeinsamer Code für Startseite und Profil.
// Spricht Supabase direkt per fetch an (keine weitere Bibliothek, kein weiterer Server).
// Öffentliche Werte. Geheime Schlüssel gehören NIE in diese Datei.
"use strict";

const CV = (() => {
  const CFG = {
    url: "https://ifnouiasuwgcgjztgcrb.supabase.co",
    key: "sb_publishable_DvQyYZBhYNmFQ4N99mSPpg_WU5LL071",
    turnstileSiteKey: "0x4AAAAAAGV2JV4cDfDnco4k"
  };
  // Die Anmeldung muss einen Neustart des Browsers überstehen. Gespeichert wird nur
  // die Sitzung selbst (kein Tracking), gelöscht beim Abmelden.
  const SESSION_KEY = "cv-session";

  let session = null;
  try { session = JSON.parse(localStorage.getItem(SESSION_KEY) || "null"); } catch (e) { session = null; }

  // Stand aus dem Speicher: Ein anderer Tab kann die Anmeldung inzwischen erneuert oder beendet haben
  function stored() {
    try { return JSON.parse(localStorage.getItem(SESSION_KEY) || "null"); } catch (e) { return session; }
  }

  // explicit: Abmelden durch die Person selbst (nicht nur abgelaufene Sitzung)
  function saveSession(s, explicit) {
    session = s && s.access_token
      ? { access_token: s.access_token, refresh_token: s.refresh_token,
          expires_at: s.expires_at || Math.floor(Date.now() / 1000) + (s.expires_in || 3600),
          user: { id: s.user.id, email: s.user.email } }
      : null;
    if (session) localStorage.setItem(SESSION_KEY, JSON.stringify(session));
    else localStorage.removeItem(SESSION_KEY);
    window.dispatchEvent(new CustomEvent("cv-auth", { detail: { explicit: !!explicit } }));
  }

  async function authCall(path, body) {
    const res = await fetch(CFG.url + "/auth/v1/" + path, {
      method: "POST",
      headers: { apikey: CFG.key, "Content-Type": "application/json" },
      body: JSON.stringify(body)
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      const code = data.error_code || data.code || data.error || "";
      const err = new Error(data.msg || data.message || data.error_description || "auth");
      err.code = String(code);
      err.status = res.status;
      throw err;
    }
    return data;
  }

  // Turnstile für Supabase Auth (Anmelden, Registrieren, Passwort vergessen): Supabase prüft das
  // Token selbst bei Cloudflare. Jedes Token gilt nur einmal.
  const captcha = (tok) => ({ gotrue_meta_security: { captcha_token: tok || "" } });

  async function signUp(email, password, name, tsToken) {
    // redirect_to: Ziel des Links in der Bestätigungsmail (wie bei „Passwort vergessen“)
    const data = await authCall("signup?redirect_to=" + encodeURIComponent(location.origin + location.pathname), { email, password, data: { display_name: name }, ...captcha(tsToken) });
    if (!data.access_token) { const e = new Error("confirm"); e.code = "confirm"; throw e; }
    saveSession(data);
  }

  async function signIn(email, password, tsToken) {
    saveSession(await authCall("token?grant_type=password", { email, password, ...captcha(tsToken) }));
  }

  // Passwort vergessen: Supabase schickt eine Mail mit Link zurück auf diese Seite.
  // Antwortet immer gleich, egal ob es ein Konto gibt (verrät keine Adressen).
  async function recover(email, tsToken) {
    const back = location.origin + location.pathname;
    const res = await fetch(CFG.url + "/auth/v1/recover?redirect_to=" + encodeURIComponent(back), {
      method: "POST",
      headers: { apikey: CFG.key, "Content-Type": "application/json" },
      body: JSON.stringify({ email, ...captcha(tsToken) })
    });
    if (!res.ok) {
      const data = await res.json().catch(() => ({}));
      const err = new Error(data.msg || data.message || "recover");
      err.code = String(data.error_code || data.code || res.status);
      err.status = res.status;
      throw err;
    }
  }

  // Link aus der Mail: #access_token=…&type=recovery bzw. type=signup (E-Mail bestätigt) (oder #error=…, z. B. Link abgelaufen).
  // Liefert "recovery", "signup", "error" oder null. Jeder Anmelde-Schlüssel verschwindet sofort aus der Adresszeile.
  // Die Sitzung aus dem Link bleibt nur im Arbeitsspeicher, bis das Passwort gespeichert ist
  // (acceptLink: nach der Bestätigungsmail auch, wenn es dasselbe ist wie bei der Registrierung):
  // Ein untergeschobener Link (fremdes Konto) meldet niemanden still um.
  let pending = null;
  async function consumeAuthLink() {
    const h = new URLSearchParams(location.hash.slice(1));
    if (!h.has("access_token") && !h.has("refresh_token") && !h.has("error") && !h.has("error_code")) return null;
    history.replaceState(null, "", location.pathname + location.search);
    if (h.has("error") || h.has("error_code")) return "error";
    const type = h.get("type");
    if ((type !== "recovery" && type !== "signup") || !h.get("refresh_token")) return null;
    try {
      // Sofort erneuern: Der Schlüssel aus dem Link (bleibt im Browserverlauf) wird damit wertlos
      pending = await authCall("token?grant_type=refresh_token", { refresh_token: h.get("refresh_token") });
      return pending.access_token && pending.user ? type : (pending = null, "error");
    } catch (e) {
      pending = null;
      return "error";
    }
  }
  function discardRecovery() { pending = null; }
  function acceptLink() { if (pending) { saveSession(pending); pending = null; } }

  // Neues Passwort festlegen: nach dem Link aus der Mail (pending) oder für das angemeldete Konto
  async function setPassword(password) {
    const tok = pending ? pending.access_token : await token();
    const res = await fetch(CFG.url + "/auth/v1/user", {
      method: "PUT",
      headers: { apikey: CFG.key, Authorization: "Bearer " + tok, "Content-Type": "application/json" },
      body: JSON.stringify({ password })
    });
    if (!res.ok) {
      const data = await res.json().catch(() => ({}));
      const err = new Error(data.msg || data.message || "password");
      err.code = String(data.error_code || data.code || res.status);
      throw err;
    }
    if (pending) { saveSession(pending); pending = null; }
  }

  async function signOut() {
    const last = stored(), old = session && last && last.user.id === session.user.id ? last : session;
    // Zwischengespeicherte Route samt Fotos auf diesem Gerät löschen (assets/route.js)
    try { indexedDB.deleteDatabase("cleanveedel"); } catch (e) { /* kein IndexedDB */ }
    saveSession(null, true);
    if (!old) return;
    // Auch beim Server abmelden (löscht dort IP-Adresse und Browserkennung); ein abgelaufener Schlüssel wird dafür
    // erneuert. Höchstens 5 Sekunden warten, im Browser ist man schon abgemeldet.
    const atServer = async () => {
      const tok = fresh(old) ? old.access_token : (await authCall("token?grant_type=refresh_token", { refresh_token: old.refresh_token })).access_token;
      await fetch(CFG.url + "/auth/v1/logout", { method: "POST", keepalive: true, headers: { apikey: CFG.key, Authorization: "Bearer " + tok } });
    };
    await Promise.race([atServer().catch(() => {}), new Promise((ok) => setTimeout(ok, 5000))]);
  }

  // Gültigen Zugangsschlüssel liefern, bei Bedarf erneuern
  const fresh = (s) => s.expires_at - 60 > Date.now() / 1000;
  let renewing = null;   // mehrere Aufrufe zugleich teilen sich eine Erneuerung (jeder Schlüssel dafür gilt nur einmal)
  async function token() {
    if (!session) return null;
    if (fresh(session)) return session.access_token;
    if (!renewing) renewing = renew().finally(() => { renewing = null; });
    return renewing;
  }
  // Hat ein anderer Tab die Anmeldung geändert, dessen Stand übernehmen statt den alten Schlüssel zu verbrauchen.
  // Anderes Konto: übernehmen, aber den laufenden Aufruf nicht unter diesem Konto ausführen.
  async function renew() {
    const mine = session, adopt = () => {
      const s = stored();
      if (s && s.refresh_token === mine.refresh_token) return false;
      saveSession(s);
      return true;
    };
    const usable = () => (session && session.user.id === mine.user.id ? session.access_token : null);
    if (adopt() && (!session || session.user.id !== mine.user.id || fresh(session))) return usable();
    const used = session;
    try {
      const s = await authCall("token?grant_type=refresh_token", { refresh_token: used.refresh_token });
      if (session !== used) return usable();   // inzwischen abgemeldet
      saveSession(s);
      return session.access_token;
    } catch (e) {
      // Netzfehler (fetch wirft TypeError) oder Störung beim Server: angemeldet bleiben, nur dieser Aufruf scheitert
      if (e instanceof TypeError || e.status >= 500 || e.status === 429) throw e;
      if (session !== used) return usable();
      const s = stored();
      if (s && s.refresh_token !== used.refresh_token) { saveSession(s); return usable(); }
      saveSession(null);
      return null;
    }
  }

  // REST/RPC-Aufruf, mit Anmeldung, wenn vorhanden
  async function api(path, opt = {}) {
    const tok = await token();
    const headers = { apikey: CFG.key, "Content-Type": "application/json", ...(opt.headers || {}) };
    if (tok) headers.Authorization = "Bearer " + tok;
    const res = await fetch(CFG.url + path, { ...opt, headers });
    const text = await res.text();
    let data = null;
    try { data = text ? JSON.parse(text) : null; } catch (e) { data = text; }
    if (!res.ok) {
      const err = new Error((data && (data.message || data.error)) || ("HTTP " + res.status));
      err.status = res.status;
      err.details = data && typeof data === "object" ? data.details || null : null;   // z. B. ID bei 'duplicate'
      throw err;
    }
    return data;
  }
  const rpc = (fn, args = {}) => api("/rest/v1/rpc/" + fn, { method: "POST", body: JSON.stringify(args) });

  // Foto verkleinern (max. 1600 px, JPEG). Das neu gezeichnete Bild enthält keine
  // EXIF-Daten mehr – GPS-Position und Gerät gehen nie an den Server.
  async function shrinkPhoto(file, max = 1600) {
    const bmp = await createImageBitmap(file, { imageOrientation: "from-image" });
    const scale = Math.min(1, max / Math.max(bmp.width, bmp.height));
    const c = document.createElement("canvas");
    c.width = Math.round(bmp.width * scale);
    c.height = Math.round(bmp.height * scale);
    c.getContext("2d").drawImage(bmp, 0, 0, c.width, c.height);
    bmp.close && bmp.close();
    return new Promise((ok, fail) => c.toBlob((b) => (b ? ok(b) : fail(new Error("photo"))), "image/jpeg", 0.8));
  }

  // Foto unter einem eigenen Zufallsnamen hochladen (kein Ordner pro Konto, Migration _29), Pfad zurückgeben.
  // Wem es gehört, weiß nur die Datenbank (storage.objects.owner_id).
  async function uploadPhoto(file) {
    return uploadBlob(await shrinkPhoto(file));
  }
  // Schon verkleinertes Foto hochladen (Route: Fotos werden gleich nach der Aufnahme verkleinert)
  async function uploadBlob(blob) {
    const path = crypto.randomUUID() + ".jpg";
    const tok = await token();
    const res = await fetch(CFG.url + "/storage/v1/object/photos/" + path, {
      method: "POST",
      headers: { apikey: CFG.key, Authorization: "Bearer " + tok, "Content-Type": "image/jpeg" },
      body: blob
    });
    if (!res.ok) { const e = new Error("upload"); e.status = res.status; throw e; }
    return path;
  }
  // Bilder immer mit crossOrigin = "anonymous" laden (vor src setzen): Dann nimmt der Browser keine Cookies an
  const photoUrl = (path) => CFG.url + "/storage/v1/object/public/photos/" + path;

  return {
    CFG, signUp, signIn, signOut, recover, consumeAuthLink, discardRecovery, acceptLink, setPassword, token, api, rpc, shrinkPhoto, uploadPhoto, uploadBlob, photoUrl,
    get user() { return session ? session.user : null; },
    get recoveryEmail() { return pending ? pending.user.email : null; }
  };
})();
