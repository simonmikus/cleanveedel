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
      throw err;
    }
    return data;
  }

  async function signUp(email, password, name) {
    const data = await authCall("signup", { email, password, data: { display_name: name } });
    if (!data.access_token) { const e = new Error("confirm"); e.code = "confirm"; throw e; }
    saveSession(data);
  }

  async function signIn(email, password) {
    saveSession(await authCall("token?grant_type=password", { email, password }));
  }

  // Passwort vergessen: Supabase schickt eine Mail mit Link zurück auf diese Seite.
  // Antwortet immer gleich, egal ob es ein Konto gibt (verrät keine Adressen).
  async function recover(email) {
    const back = location.origin + location.pathname;
    const res = await fetch(CFG.url + "/auth/v1/recover?redirect_to=" + encodeURIComponent(back), {
      method: "POST",
      headers: { apikey: CFG.key, "Content-Type": "application/json" },
      body: JSON.stringify({ email })
    });
    if (!res.ok) {
      const data = await res.json().catch(() => ({}));
      const err = new Error(data.msg || data.message || "recover");
      err.code = String(data.error_code || data.code || res.status);
      throw err;
    }
  }

  // Link aus der Mail: #access_token=…&type=recovery (oder #error=…, z. B. Link abgelaufen).
  // Liefert "recovery", "error" oder null. Der Schlüssel verschwindet sofort aus der Adresszeile.
  async function consumeAuthLink() {
    const h = new URLSearchParams(location.hash.slice(1));
    const type = h.get("type"), at = h.get("access_token"), err = h.get("error") || h.get("error_code");
    if (!(at && type === "recovery") && !err) return null;
    history.replaceState(null, "", location.pathname + location.search);
    if (err) return "error";
    try {
      const res = await fetch(CFG.url + "/auth/v1/user", { headers: { apikey: CFG.key, Authorization: "Bearer " + at } });
      if (!res.ok) return "error";
      const user = await res.json();
      saveSession({ access_token: at, refresh_token: h.get("refresh_token"), expires_in: Number(h.get("expires_in")) || 3600, user });
      return "recovery";
    } catch (e) {
      return "error";
    }
  }

  // Neues Passwort für das angemeldete Konto (nach dem Link aus der Mail)
  async function setPassword(password) {
    const tok = await token();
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
  }

  async function signOut() {
    const tok = session && session.access_token;
    // Zwischengespeicherte Route samt Fotos auf diesem Gerät löschen (assets/route.js)
    try { indexedDB.deleteDatabase("cleanveedel"); } catch (e) { /* kein IndexedDB */ }
    saveSession(null, true);
    if (tok) {
      fetch(CFG.url + "/auth/v1/logout", { method: "POST", headers: { apikey: CFG.key, Authorization: "Bearer " + tok } })
        .catch(() => {});
    }
  }

  // Gültigen Zugangsschlüssel liefern, bei Bedarf erneuern
  async function token() {
    if (!session) return null;
    if (session.expires_at - 60 > Date.now() / 1000) return session.access_token;
    try {
      saveSession(await authCall("token?grant_type=refresh_token", { refresh_token: session.refresh_token }));
      return session.access_token;
    } catch (e) {
      // Netzfehler (fetch wirft TypeError): angemeldet bleiben, der Aufruf scheitert als Netzfehler
      if (e instanceof TypeError) throw e;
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

  // Foto in den eigenen (zufällig benannten) Ordner hochladen, Pfad zurückgeben
  async function uploadPhoto(file, photoKey) {
    return uploadBlob(await shrinkPhoto(file), photoKey);
  }
  // Schon verkleinertes Foto hochladen (Route: Fotos werden gleich nach der Aufnahme verkleinert)
  async function uploadBlob(blob, photoKey) {
    const path = photoKey + "/" + crypto.randomUUID() + ".jpg";
    const tok = await token();
    const res = await fetch(CFG.url + "/storage/v1/object/photos/" + path, {
      method: "POST",
      headers: { apikey: CFG.key, Authorization: "Bearer " + tok, "Content-Type": "image/jpeg" },
      body: blob
    });
    if (!res.ok) { const e = new Error("upload"); e.status = res.status; throw e; }
    return path;
  }
  const photoUrl = (path) => CFG.url + "/storage/v1/object/public/photos/" + path;

  return {
    CFG, signUp, signIn, signOut, recover, consumeAuthLink, setPassword, token, api, rpc, shrinkPhoto, uploadPhoto, uploadBlob, photoUrl,
    get user() { return session ? session.user : null; }
  };
})();
