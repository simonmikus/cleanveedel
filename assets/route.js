// Clean Veedel – Routen mit Team-Link (Plan: docs/plan-route.md)
// Baut auf der Startseite auf (globale Namen aus index.html: map, reports, T, t, $, draw, CV, me, loadMe,
// toast, showPanel, canClean, CAM_SVG, DISPOSALS, reservedUntil, routeMode, routeLang, cleanupErrorText,
// routeOnClose, showDepot, setDepots).
// Weg, Standort und Fotos bleiben im Browser (IndexedDB). In die Datenbank kommen Reservierungen, die Stellen
// der Route mit Einladungslink (nur Hash des Tokens) und am Ende die Beseitigungen. Punkte verteilt die Datenbank.
// Der Token steht nur im Link hinter „#“ (geht nie an einen Server), im Speicher und beim Host in IndexedDB.
"use strict";

Object.assign(T.de, {
  rtBtn: "Route", rtPlanT: "Route planen", rtWalkT: "Route",
  rtAround: "Umkreis um deinen Standort", rtAroundMap: "Umkreis um die Kartenmitte (Standort nicht verfügbar)",
  rtAroundMoved: "Umkreis um die Kartenmitte", rtRadius: "Umkreis ca. {m}",
  rtMoveHint: "Karte verschieben oder zoomen, um den Umkreis anzupassen (50 m bis 2 km).",
  rtAskT: "Möchtest du eine Route planen?", rtAskP: "Du wählst bis zu 20 Stellen in deiner Nähe und räumst sie nacheinander weg.",
  rtAskYes: "Ja, Route planen", rtAskNo: "Nein, danke", rtRangeL: "Umkreis", rtWalk: "ca. {min} Min. zu Fuß bis zum Rand",
  rtMore: "Mehr dazu",
  rtSum: "Stellen: {n} · mit Foto: {k} · ca. {km} km Luftlinie",
  rtPick: "Tippe auf Punkte in der Karte, um Stellen hinzuzufügen oder zu entfernen. Höchstens 20.",
  rtMax: "Höchstens 20 Stellen pro Route.", rtTakenOne: "Diese Stelle ist schon für eine andere Route reserviert.",
  rtNoPhotoWarn: "Mehr als 10 Stellen ohne Meldefoto: Ohne eigene Fotos kannst du davon höchstens 10 pro Tag abhaken.",
  rtSave: "Route speichern und reservieren", rtUntil: "Die Stellen sind bis {time} Uhr für dich reserviert. Andere können sie so lange nicht abhaken.",
  rtEmpty: "Bitte wähle mindestens eine Stelle.", rtTooMany: "Zu viele Stellen. Höchstens 20.", rtTooManyDay: "Du hast heute schon sehr viele Stellen reserviert. Bitte versuch es morgen wieder.",
  rtTaken: "Schon von anderen reserviert, nicht in deiner Route: {n}", rtNone: "Keine dieser Stellen ist mehr frei.",
  rtStatus: "{d} von {n} sauber", rtResUntil: "reserviert bis {time} Uhr", rtResGone: "Reservierung abgelaufen",
  rtSpot: "Stelle {i} von {n}", rtDist: "noch ca. {m}", rtPhotoSpot: "mit Foto gemeldet",
  rtAfterHint: "Fotografiere die Stelle, an der der Müll lag, wenn sie sauber ist. Am besten aus demselben Blickwinkel wie auf dem Meldefoto.",
  rtOwnPhotos: "Mit eigenem Vorher- und Nachher-Foto gibt es Punkte. Ohne Fotos: keine Punkte.",
  rtBoth: "Bitte mach beide Fotos oder keins.",
  rtDone: "Weggeräumt", rtFake: "Nichts da", rtSkip: "Überspringen", rtChange: "Ändern",
  rtStDone: "✓ sauber", rtStFake: "✕ nichts da", rtStSkip: "übersprungen",
  rtPrev: "‹ Zurück", rtNext: "Weiter ›", rtAll: "Alle Stellen", rtMap: "Karte zeigen",
  rtFinish: "Route abschließen ({n})", rtCancel: "Route abbrechen",
  rtCancelQ: "Route abbrechen? Reservierungen und gespeicherte Fotos werden gelöscht.",
  rtFinishNone: "Noch keine Stelle sauber. Route trotzdem beenden? Die Reservierungen werden freigegeben.",
  rtSending: "Wird abgehakt … {i} von {n}", rtResultT: "Route abgeschlossen",
  rtPoints: "Neue Punkte: {p}", rtOk: "✓ abgehakt", rtRetry: "Nicht alles hat geklappt (Netz?). Die Route bleibt gespeichert.",
  rtRetryBtn: "Erneut versuchen", rtClose: "Fertig", rtRestored: "Deine Route ist wieder da.",
  rtLogin: "Für eine Route brauchst du ein Konto.",
  tmLinkT: "Gemeinsam sammeln", tmLinkP: "Mit diesem Link können andere mitmachen, solange die Route läuft (bis {time} Uhr). Wer den Link hat, sieht die Route.",
  tmCopy: "Link kopieren", tmShare: "Link teilen", tmCopied: "Link kopiert.", tmCopyErr: "Kopieren ging nicht. Bitte den Link markieren und kopieren.",
  tmMembers: "Dabei mit Konto: {n}", tmRefresh: "Aktualisieren", tmLinkLabel: "Einladungslink",
  tmIntro: "Gemeinsam sammeln: Der Routenhost macht die Fotos und hakt die Stellen ab. Punkte gibt es für alle Teilnehmenden mit Konto.",
  tmT: "Team-Route", tmJoin: "Mitmachen", tmLoginJoin: "Anmelden und mitmachen", tmReopen: "Neu registriert? Öffne den Link nach der Bestätigung per E-Mail noch einmal.", tmView: "Nur ansehen (ohne Konto)",
  tmNoAcc: "Ohne Konto wird nichts gespeichert. Du siehst nur die Route.",
  tmYouHost: "Das ist deine Route. Abhaken kannst du im Routenfenster.",
  tmYouIn: "Du bist dabei. Punkte gibt es, wenn der Host die Route abschließt.",
  tmViewOnly: "Du siehst die Route ohne Konto. Für Punkte melde dich an und mach mit.",
  tmUntil: "läuft bis {time} Uhr", tmSpotDone: "✓ sauber", tmSpotOpen: "offen",
  tmBad: "Dieser Link ist ungültig oder abgelaufen.", tmFull: "Diese Route ist voll (höchstens 20 Personen).",
  tmPointsNote: "Bei mehreren Personen teilt die Datenbank die Punkte beim Abschluss auf alle mit Konto auf.",
  tmHide: "Route ausblenden", tmKept: "Die Team-Route bleibt auf der Karte. Mit dem Routensymbol öffnest du sie wieder.",
  rtPts: "Diese Route bringt bis zu {x} Punkte.", rtPts1: "Diese Route bringt bis zu 1 Punkt.",
  rtPtsNote: "Rechnet die Datenbank. Stellen ohne Meldefoto zählen hier 0 (dort gibt es Punkte nur mit eigenem Vorher-Nachher-Foto), eigene Meldungen auch. Weniger kann es durch die Paar-Regel werden; bei Team-Routen wird geteilt.",
  rtStart: "Start: {s}", rtStartLoc: "die Stelle am nächsten an deinem Standort", rtStartMid: "die Stelle am nächsten an der Kreismitte",
  rtHereStart: "Hier starten", rtReordered: "Neuer Start. Die Reihenfolge ist neu berechnet.",
  rtBarN: "{n} Stellen",
  rtShown: "Route wieder auf der Karte.", rtHidden: "Route ausgeblendet. Mit dem Routensymbol blendest du sie wieder ein.",
  tmOrderNote: "Teilnehmende sehen die Reihenfolge, mit der die Route gespeichert wurde."
});
Object.assign(T.en, {
  rtBtn: "Route", rtPlanT: "Plan a route", rtWalkT: "Route",
  rtAround: "Radius around your location", rtAroundMap: "Radius around the map centre (location not available)",
  rtAroundMoved: "Radius around the map centre", rtRadius: "Radius approx. {m}",
  rtMoveHint: "Move or zoom the map to adjust the radius (50 m to 2 km).",
  rtAskT: "Would you like to plan a route?", rtAskP: "You pick up to 20 spots near you and clean them up one after another.",
  rtAskYes: "Yes, plan a route", rtAskNo: "No, thanks", rtRangeL: "Radius", rtWalk: "approx. {min} min walk to the edge",
  rtMore: "More info",
  rtSum: "Spots: {n} · with photo: {k} · approx. {km} km as the crow flies",
  rtPick: "Tap dots on the map to add or remove spots. 20 at most.",
  rtMax: "20 spots per route at most.", rtTakenOne: "This spot is already reserved for another route.",
  rtNoPhotoWarn: "More than 10 spots without a report photo: without your own photos you can check off at most 10 of them per day.",
  rtSave: "Save and reserve route", rtUntil: "The spots are reserved for you until {time}. Others cannot check them off until then.",
  rtEmpty: "Please choose at least one spot.", rtTooMany: "Too many spots. 20 at most.", rtTooManyDay: "You have already reserved a lot of spots today. Please try again tomorrow.",
  rtTaken: "Already reserved by others, not in your route: {n}", rtNone: "None of these spots is still free.",
  rtStatus: "{d} of {n} clean", rtResUntil: "reserved until {time}", rtResGone: "reservation expired",
  rtSpot: "Spot {i} of {n}", rtDist: "approx. {m} to go", rtPhotoSpot: "reported with photo",
  rtAfterHint: "Once it is clean, photograph the place where the litter was. Ideally from the same angle as in the report photo.",
  rtOwnPhotos: "With your own before and after photo you get points. Without photos: no points.",
  rtBoth: "Please take both photos or none.",
  rtDone: "Cleaned up", rtFake: "Nothing there", rtSkip: "Skip", rtChange: "Change",
  rtStDone: "✓ clean", rtStFake: "✕ nothing there", rtStSkip: "skipped",
  rtPrev: "‹ Back", rtNext: "Next ›", rtAll: "All spots", rtMap: "Show map",
  rtFinish: "Finish route ({n})", rtCancel: "Cancel route",
  rtCancelQ: "Cancel the route? Reservations and saved photos will be deleted.",
  rtFinishNone: "No spot clean yet. End the route anyway? The reservations will be released.",
  rtSending: "Checking off … {i} of {n}", rtResultT: "Route finished",
  rtPoints: "New points: {p}", rtOk: "✓ checked off", rtRetry: "Not everything worked (network?). The route stays saved.",
  rtRetryBtn: "Try again", rtClose: "Done", rtRestored: "Your route is back.",
  rtLogin: "You need an account for a route.",
  tmLinkT: "Collect together", tmLinkP: "With this link others can join while the route is running (until {time}). Anyone with the link can see the route.",
  tmCopy: "Copy link", tmShare: "Share link", tmCopied: "Link copied.", tmCopyErr: "Copying did not work. Please select the link and copy it.",
  tmMembers: "Taking part with an account: {n}", tmRefresh: "Refresh", tmLinkLabel: "Invitation link",
  tmIntro: "Collecting together: The route host takes the photos and checks off the spots. Everyone taking part with an account gets points.",
  tmT: "Team route", tmJoin: "Join", tmLoginJoin: "Sign in and join", tmReopen: "New account? Open the link again after confirming your email.", tmView: "Just look (without an account)",
  tmNoAcc: "Without an account nothing is stored. You only see the route.",
  tmYouHost: "This is your route. You can check off spots in the route window.",
  tmYouIn: "You are in. Everyone gets points when the host finishes the route.",
  tmViewOnly: "You are viewing the route without an account. Sign in and join to get points.",
  tmUntil: "running until {time}", tmSpotDone: "✓ clean", tmSpotOpen: "open",
  tmBad: "This link is invalid or has expired.", tmFull: "This route is full (20 people at most).",
  tmPointsNote: "With several people, the database splits the points among everyone with an account when the route is finished.",
  tmHide: "Hide route", tmKept: "The team route stays on the map. Tap the route icon to open it again.",
  rtPts: "This route can bring up to {x} points.", rtPts1: "This route can bring up to 1 point.",
  rtPtsNote: "Calculated by the database. Spots without a report photo count as 0 here (there you only get points with your own before and after photo), and so do your own reports. It can be fewer because of the pair rule; team routes are shared.",
  rtStart: "Start: {s}", rtStartLoc: "the spot closest to your location", rtStartMid: "the spot closest to the centre of the circle",
  rtHereStart: "Start here", rtReordered: "New start. The order has been recalculated.",
  rtBarN: "{n} spots",
  rtShown: "Route back on the map.", rtHidden: "Route hidden. Tap the route icon to show it again.",
  tmOrderNote: "Participants see the order in which the route was saved."
});

const ROUTE_MAX = 20, NOPHOTO_MAX = 10;
// Umkreis: feste Stufen; dazwischen frei per Zoomen (Kreis bleibt gleich groß auf dem Bildschirm)
const RADII = [100, 250, 500], RADIUS_START = 250, RADIUS_MIN = 50, RADIUS_MAX = 2000;
// Stufen des Schiebereglers (Usability-Test 14.12.2026, B6); Gehzeit bis zum Rand mit 80 m pro Minute (4,8 km/h)
const RANGE_STEPS = [50, 100, 150, 200, 250, 300, 400, 500, 750, 1000, 1500, 2000];
const nearestStep = (m) => RANGE_STEPS.reduce((b, x, i) => (Math.abs(x - m) < Math.abs(RANGE_STEPS[b] - m) ? i : b), 0);
const walkMin = (m) => Math.max(1, Math.round(m / 80));
let planAsk = false;          // Starterfrage „Möchtest du eine Route planen?“ ist offen

// ---------- Zwischenspeicher im Browser (IndexedDB), nur für die laufende Route ----------
const routeDb = {
  p: null,
  open() {
    if (!this.p) {
      this.p = new Promise((ok, fail) => {
        const q = indexedDB.open("cleanveedel", 1);
        q.onupgradeneeded = () => q.result.createObjectStore("route");
        q.onsuccess = () => {
          // Beim Abmelden löscht cv.js die Datenbank: Verbindung dafür freigeben
          q.result.onversionchange = () => { q.result.close(); this.p = null; };
          ok(q.result);
        };
        q.onerror = () => fail(q.error);
      });
    }
    return this.p;
  },
  async run(mode, fn) {
    const db = await this.open();
    return new Promise((ok, fail) => {
      const tx = db.transaction("route", mode);
      const q = fn(tx.objectStore("route"));
      tx.oncomplete = () => ok(q && q.result);
      tx.onerror = () => fail(tx.error);
    });
  },
  // Lesen legt keine Datenbank an (ohne Konto wird im Browser nichts gespeichert)
  async exists() {
    if (this.p) return true;
    if (typeof indexedDB.databases !== "function") return !!CV.user;   // ältere Browser: ohne Konto nie öffnen
    try { return (await indexedDB.databases()).some((d) => d.name === "cleanveedel"); } catch (e) { return !!CV.user; }
  },
  async get() { return (await this.exists()) ? this.run("readonly", (s) => s.get("current")).catch(() => null) : null; },
  put(v) { return this.run("readwrite", (s) => s.put(v, "current")).catch(() => null); },
  del() { return this.run("readwrite", (s) => s.delete("current")).catch(() => null); }
};

let route = null;    // laufende Route (wird zwischengespeichert)
let plan = null;     // Planung: { center, radius, loc (Standort oder null), sel: Set, removed: Set }
let planCircle = null, planTimer = null;
let results = null;  // nach dem Abschluss
const routeLayer = L.layerGroup().addTo(map);
let watchId = null, meLL = null;
let rtUrls = [];     // Vorschaubilder (Object-URLs) zum Freigeben
let myReserved = new Set();   // eigene Reservierungen (auch von einem anderen Gerät)
let finishing = false;        // Abschluss läuft (gegen doppeltes Antippen)
let routeShown = true;        // Routensymbol als Schalter: Route (auch Team-Route) auf der Karte an/aus
let planMin = false;          // Handy: Planung als schmale Leiste unten, Karte frei
let pts = { key: null, val: null, timer: null };   // „bis zu X Punkte“ (rechnet die Datenbank)

// ---------- Rechnen ----------
// Abstand in Metern (für ein paar Kilometer genau genug)
function dist(a, b) {
  const k = Math.PI / 180;
  const x = (b.lng - a.lng) * k * Math.cos(((a.lat + b.lat) / 2) * k);
  const y = (b.lat - a.lat) * k;
  return Math.hypot(x, y) * 6371000;
}
// Reihenfolge ab dem Start: immer zur nächsten Stelle, dann sich kreuzende Wegstücke tauschen (2-opt)
function orderRoute(start, list) {
  const rest = [...list], path = [start];
  while (rest.length) {
    const cur = path[path.length - 1];
    let bi = 0;
    rest.forEach((p, i) => { if (dist(cur, p) < dist(cur, rest[bi])) bi = i; });
    path.push(rest.splice(bi, 1)[0]);
  }
  for (let round = 0, better = true; better && round < 50; round++) {
    better = false;
    for (let i = 1; i < path.length - 1; i++) {
      for (let k = i + 1; k < path.length; k++) {
        const a = path[i - 1], b = path[i], c = path[k], d = path[k + 1];
        const now = dist(a, b) + (d ? dist(c, d) : 0);
        const alt = dist(a, c) + (d ? dist(b, d) : 0);
        if (alt + 0.5 < now) {
          path.splice(i, k - i + 1, ...path.slice(i, k + 1).reverse());
          better = true;
        }
      }
    }
  }
  return path.slice(1);
}
function pathLength(start, list) {
  let m = 0, cur = start;
  for (const p of list) { m += dist(cur, p); cur = p; }
  return m;
}
// Startpunkt: die Stelle am nächsten am eigenen Standort, ohne Standort die am nächsten an der Kreismitte
function pickStart(list, ref) {
  let best = null;
  for (const r of list) if (!best || dist(ref, r) < dist(ref, best)) best = r;
  return best;
}
// Reihenfolge ab einer Stelle: sie zuerst, dann wie bisher (Luftlinie, nächste Stelle, 2-opt)
function orderFrom(start, list) {
  return start ? [start, ...orderRoute(start, list.filter((r) => r !== start))] : [];
}
function planStart(sel) {
  const loc = plan.loc || (meLL && inKoeln(meLL) ? meLL : null);
  return { spot: pickStart(sel, loc || plan.center), byLoc: !!loc };
}
const km = (m) => (m / 1000).toLocaleString(lang === "de" ? "de-DE" : "en-GB", { maximumFractionDigits: 1 });
const fmtM = (m) => (m < 1000 ? Math.round(m / 10) * 10 + " m" : km(m) + " km");
const fmtTime = (iso) => new Date(iso).toLocaleTimeString(lang === "de" ? "de-DE" : "en-GB", { hour: "2-digit", minute: "2-digit" });
const tr = (k, vars) => Object.entries(vars || {}).reduce((s, [a, b]) => s.replace("{" + a + "}", b), t(k));
// Ablauf der Reservierung, wie ihn die Datenbank rechnet: Tagesende, höchstens 12 Stunden, volle Stunde
function expectedUntil() {
  const mid = new Date(); mid.setHours(24, 0, 0, 0);
  const h12 = new Date(Date.now() + 12 * 3600e3); h12.setMinutes(0, 0, 0);
  return new Date(Math.min(mid.getTime(), h12.getTime())).toISOString();
}

// ---------- Reservierungen anderer ----------
function reservedByOther(id) {
  const until = reservedUntil.get(id);
  return !!until && new Date(until) > new Date() && !myReserved.has(id) && !(route && route.spots[id]);
}
async function loadReservations() {
  try {
    const rows = await CV.api("/rest/v1/reservations?select=report_id,expires_at");
    reservedUntil = new Map(rows.map((r) => [r.report_id, r.expires_at]));
  } catch (e) {
    reservedUntil = new Map();
  }
  try {
    myReserved = CV.user ? new Set((await CV.rpc("my_reservations")).map((r) => r.rid)) : new Set();
  } catch (e) {
    myReserved = new Set();
  }
  draw();
}

// ---------- kleine DOM-Hilfe (Texte immer als textContent) ----------
function el(tag, props, ...kids) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {})) {
    if (v == null || v === false) continue;
    if (k === "on") for (const [ev, fn] of Object.entries(v)) e.addEventListener(ev, fn);
    else if (k === "text") e.textContent = v;
    else if (k === "html") e.innerHTML = v;   // nur für feste Symbole (SVG)
    else if (k in e && k !== "style") e[k] = v;
    else e.setAttribute(k, v);
  }
  for (const c of kids.flat()) if (c != null && c !== false) e.append(c);
  return e;
}
function objUrl(blob) { const u = URL.createObjectURL(blob); rtUrls.push(u); return u; }

// ---------- Karte ----------
function drawRoute() {
  routeLayer.clearLayers();
  planCircle = null;
  syncRouteUi();
  map.options.zoomSnap = plan ? 0 : 1;   // beim Planen stufenlos zoomen (genaue Meterstufen)
  if (plan) {
    planCircle = L.circle(plan.center, { radius: plan.radius, color: "#C8102E", weight: 1.5, fillOpacity: 0.04, interactive: false });
    routeLayer.addLayer(planCircle);
    const st = planStart([...plan.sel].map((id) => reports.find((r) => r.id === id)).filter(Boolean)).spot;
    for (const r of reports) {
      if (!canClean(r) || dist(plan.center, r) > plan.radius * 1.6) continue;
      const on = plan.sel.has(r.id), taken = reservedByOther(r.id), first = st && st.id === r.id;
      routeLayer.addLayer(L.marker([r.lat, r.lng], {
        keyboard: false, zIndexOffset: on ? 900 : 800,
        icon: L.divIcon({ className: "", iconSize: [24, 24], iconAnchor: [12, 12],
          html: '<span class="rmk ' + (on ? "on" : taken ? "taken" : "off") + (first ? " cur" : "") + '">' + (first ? "1" : on ? "✓" : taken ? "🔒" : "+") + "</span>" })
      }).on("click", () => routePick(r)));
    }
  } else if (route) {
    const ll = [route.start, ...route.ids.map((id) => route.spots[id])].map((p) => [p.lat, p.lng]);
    routeLayer.addLayer(L.polyline(ll, { color: "#1A1A1A", weight: 3, opacity: 0.6, dashArray: "6 6", interactive: false }));
    route.ids.forEach((id, i) => {
      const s = route.spots[id];
      const cls = s.st === "todo" ? "num" : s.st;
      routeLayer.addLayer(L.marker([s.lat, s.lng], {
        keyboard: false, zIndexOffset: i === route.cur ? 1000 : 900,
        icon: L.divIcon({ className: "", iconSize: [26, 26], iconAnchor: [13, 13],
          html: '<span class="rmk ' + cls + (i === route.cur ? " cur" : "") + '">' +
            (s.st === "done" ? "✓" : s.st === "fake" ? "✕" : i + 1) + (s.photo ? '<i class="pcam">' + CAM_SVG + "</i>" : "") + "</span>" })
      }).on("click", () => { route.cur = i; persist(); drawRoute(); renderRoute(); openRoute(); }));
    });
  }
  if (meLL && route) {
    routeLayer.addLayer(L.circleMarker(meLL, { radius: 8, weight: 3, color: "#fff", fillColor: "#2563EB", fillOpacity: 1, interactive: false }));
  }
  draw();
}

// Klick auf einen Kartenpunkt, solange eine Route läuft. true = erledigt, sonst normale Meldung öffnen
function routePick(r) {
  if (plan) {
    if (plan.sel.has(r.id)) { plan.sel.delete(r.id); plan.removed.add(r.id); }   // bleibt abgewählt, auch beim Verschieben
    else if (!canClean(r)) return true;
    else if (reservedByOther(r.id)) toast(t("rtTakenOne"));
    else if (plan.sel.size >= ROUTE_MAX) toast(t("rtMax"));
    else { plan.sel.add(r.id); plan.removed.delete(r.id); }
    drawRoute(); renderRoute();
    return true;
  }
  if (route && routeShown && route.spots[r.id]) {
    route.cur = route.ids.indexOf(r.id);
    persist(); drawRoute(); openRoute();
    return true;
  }
  return false;
}

// ---------- Standort ----------
function locateOnce() {
  return new Promise((ok) => {
    if (!navigator.geolocation) return ok(null);
    navigator.geolocation.getCurrentPosition(
      (g) => ok(L.latLng(g.coords.latitude, g.coords.longitude)), () => ok(null),
      { enableHighAccuracy: true, timeout: 8000 });
  });
}
function startWatch() {
  if (watchId !== null || !navigator.geolocation) return;
  watchId = navigator.geolocation.watchPosition((g) => {
    meLL = L.latLng(g.coords.latitude, g.coords.longitude);
    drawRoute();
    if (!$("p-route").hidden) renderRoute();
  }, () => {}, { enableHighAccuracy: true, maximumAge: 10000 });
}
function stopWatch() {
  if (watchId !== null) navigator.geolocation.clearWatch(watchId);
  watchId = null; meLL = null;
}

// ---------- Ablauf ----------
// Erst fragen, dann planen (Usability-Test 14.12.2026, B6)
function askPlan() {
  if (planAsk && !$("p-route").hidden) { planAsk = false; closePanel(); return; }   // zweiter Tipp auf den Knopf: zu
  planAsk = true;
  openRoute();
}
async function startPlan() {
  planAsk = false;
  if (!CV.user) { toast(t("rtLogin")); openAuth(); return; }
  if (route) { openRoute(); return; }
  if (!me) await loadMe();
  results = null;
  plan = { center: map.getCenter(), loc: null, radius: RADIUS_START, sel: new Set(), removed: new Set() };
  routeMode = "plan";
  routeShown = true;
  planMin = isMobile();             // Handy: gleich als Leiste, die ganze Karte ist frei für den Umkreis
  openRoute();                      // erst das Fenster: am Handy bestimmt es den sichtbaren Kartenteil
  drawRoute();
  zoomToRadius(RADIUS_START);
  const ll = await locateOnce();
  if (plan && ll && inKoeln(ll)) { plan.loc = ll; zoomToRadius(plan.radius, ll); }
}

// ---------- Umkreis: Kreis in der Mitte des sichtbaren Kartenteils, feste Größe auf dem Bildschirm ----------
// Am Handy deckt das Fenster den unteren Teil der Karte ab: Mitte und Größe beziehen sich auf den Teil darüber.
function planView() {
  const size = map.getSize();
  // Lage und Größe des Kreises (in Kartenpixeln) bleiben während der Planung fest. Am Handy klappt sonst
  // die Kopfzeile ab Zoom 15 weg und wieder auf, und der Umkreis spränge ohne Zutun. Neu gemessen nur beim
  // Start, wenn die Karte ihre Größe ändert (map „resize“) und wenn sich die Fenstergröße deutlich ändert.
  if (plan && plan.pt) return { pt: plan.pt, px: plan.px, size };
  let free = size.y;
  if (isMobile() && !$("p-route").hidden) {
    const top = map.getContainer().getBoundingClientRect().top;
    free = Math.min(size.y, Math.max(120, $("panel").getBoundingClientRect().top - top));
  }
  const pt = L.point(size.x / 2, free / 2);
  const px = plan && plan.px ? plan.px : Math.max(40, 0.4 * Math.min(size.x, free));
  if (plan) { plan.pt = pt; plan.px = px; }
  return { pt, px, size };
}
// Meter pro Bildschirmpixel (Web-Mercator) bei Breite lat und Zoom z
const mPerPx = (lat, z) => 40075016.686 * Math.cos(lat * Math.PI / 180) / (256 * Math.pow(2, z));
function planGeometry() {
  const v = planView();
  const center = map.containerPointToLatLng(v.pt);
  const r = v.px * mPerPx(center.lat, map.getZoom());
  return { center, radius: Math.min(RADIUS_MAX, Math.max(RADIUS_MIN, r)) };
}
// Zoom so setzen, dass der Kreis genau m Meter zeigt; optional mit ll in der Mitte des sichtbaren Teils
function zoomToRadius(m, ll) {
  const v = planView();
  const at = ll || map.containerPointToLatLng(v.pt);
  const z = Math.log2(40075016.686 * Math.cos(at.lat * Math.PI / 180) * v.px / (256 * m));
  map.setView(at, z, { animate: false });
  map.panBy([0, v.size.y / 2 - v.pt.y], { animate: false });
  planChanged(true);
}
// Während des Bewegens nur den Kreis mitführen, danach (kurz verzögert) Umkreis und Vorschläge neu rechnen
function planMove() {
  if (!plan || !planCircle) return;
  const g = planGeometry();
  planCircle.setLatLng(g.center).setRadius(g.radius);
}
function planChanged(now) {
  if (!plan) return;
  clearTimeout(planTimer);
  const run = () => {
    if (!plan) return;
    const g = planGeometry();
    plan.center = g.center; plan.radius = g.radius;
    suggest();
  };
  if (now === true) run(); else planTimer = setTimeout(run, 200);
}
// „+“/„−“ zoomen sonst um die Mitte der ganzen Karte. Am Handy liegt die unter dem Fenster, der Kreis
// würde bei jedem Schritt weit wegrutschen. Während der Planung daher um die Kreismitte zoomen.
["zoomIn", "zoomOut"].forEach((fn) => {
  const orig = map[fn];
  map[fn] = function (delta, opts) {
    if (!plan) return orig.call(this, delta, opts);
    const d = (delta || this.options.zoomDelta) * (fn === "zoomIn" ? 1 : -1);
    return this.setZoomAround(planView().pt, this.getZoom() + d, opts);
  };
});
// Am Handy klappt ab Zoom 15 die Kopfzeile weg (und wieder auf): die Karte ändert ihre Größe, der sichtbare
// Teil verschiebt sich. Die Karte so nachschieben, dass der Kreis an derselben Stelle der Stadt bleibt.
map.on("resize", () => {
  if (!plan) return;
  plan.pt = null;
  const off = map.latLngToContainerPoint(plan.center).subtract(planView().pt);
  if (Math.abs(off.x) + Math.abs(off.y) > 1) map.panBy(off, { animate: false });
});
map.on("move zoom", planMove);
map.on("moveend zoomend", () => planChanged());
let planW = innerWidth, planH = innerHeight;
addEventListener("resize", () => {
  // Nur eine echte Größenänderung des Fensters (Drehen, Fenster ziehen) passt die Kreisgröße an
  if (plan && (innerWidth !== planW || Math.abs(innerHeight - planH) > 150)) plan.px = plan.pt = null;
  planW = innerWidth; planH = innerHeight;
  planChanged();
});

// Vorschläge: alle freien Stellen im Umkreis, außer selbst abgewählten. Schon gewählte zuerst, dann die nächsten.
// Kein fitBounds: die Karte bleibt, wie die Person sie eingestellt hat.
function suggest() {
  const c = plan.center;
  const inside = reports
    .filter((r) => canClean(r) && !reservedByOther(r.id) && !plan.removed.has(r.id))
    .map((r) => [r, dist(c, r)]).filter(([, d]) => d <= plan.radius);
  inside.sort((a, b) => (plan.sel.has(b[0].id) - plan.sel.has(a[0].id)) || a[1] - b[1]);
  plan.sel = new Set(inside.slice(0, ROUTE_MAX).map(([r]) => r.id));
  drawRoute(); renderRoute();
}
async function saveRoute(btn) {
  const objs = [...plan.sel].map((id) => reports.find((r) => r.id === id)).filter(Boolean);
  if (!objs.length) { setMsg("rtMsg", t("rtEmpty"), "err"); return; }
  const ordered = orderFrom(planStart(objs).spot, objs);
  btn.disabled = true;
  let rows, team;
  try {
    // Reserviert wie bisher und legt die Route mit Einladungslink an (in der Datenbank nur der Hash des Tokens)
    team = await CV.rpc("create_team_route", { p_ids: ordered.map((r) => r.id) });
    rows = team.ids || [];
  } catch (e) {
    btn.disabled = false;
    setMsg("rtMsg", /too_many_day/.test(e.message) ? t("rtTooManyDay") : /too_many/.test(e.message) ? t("rtTooMany") : t("error"), "err");
    return;
  }
  const got = new Map(rows.map((x) => [x.rid, x.until_at]));
  const keep = ordered.filter((r) => got.has(r.id));
  if (!keep.length) { btn.disabled = false; await loadReservations(); suggest(); setMsg("rtMsg", t("rtNone"), "err"); return; }
  if (keep.length < ordered.length) toast(tr("rtTaken", { n: ordered.length - keep.length }));
  const start = { lat: keep[0].lat, lng: keep[0].lng };   // Linie beginnt an Stelle 1
  route = {
    v: 1, user: CV.user.id, start, cur: 0, lastDisp: null,
    teamId: team.route_id || null, token: team.token || null, members: 1,
    until: [...got.values()].sort().pop(),
    ids: keep.map((r) => r.id),
    spots: Object.fromEntries(keep.map((r) => [r.id, {
      lat: r.lat, lng: r.lng, category: r.category, stadtteil: r.stadtteil, description: r.description,
      photo: r.photo_path || null, st: "todo", disp: null, before: null, after: null, res: null
    }]))
  };
  plan = null; planMin = false;
  routeMode = "walk";
  routeShown = true;
  await persist();
  await loadReservations();
  startWatch();
  drawRoute(); renderRoute();
  map.fitBounds(L.latLngBounds([[start.lat, start.lng], ...keep.map((r) => [r.lat, r.lng])]), { padding: [24, 24] });
}
function persist() { return route ? routeDb.put(route) : Promise.resolve(); }
async function endRoute(release) {
  if (release) {
    if (route && route.teamId) { try { await CV.rpc("finish_team_route", { p_route: route.teamId }); } catch (e) { /* der Zeitplan schließt sie ab */ } }
    try { await CV.rpc("release_reservations"); } catch (e) { /* läuft ohnehin ab */ }
  }
  await routeDb.del();
  route = null; plan = null; planMin = false; routeMode = null;
  routeShown = true;
  stopWatch();
  await loadReservations();
  drawRoute();
}
function cancelRoute() {
  if (plan) { plan = null; planMin = false; routeMode = null; drawRoute(); closePanel(); return; }
  if (!confirm(t("rtCancelQ"))) return;
  endRoute(true).then(closePanel);
}
function openRoute() { showPanel("p-route"); renderRoute(); if (route && route.token) refreshMembers(); }

// Nächste offene Stelle nach der aktuellen
function nextTodo() {
  const n = route.ids.length;
  for (let k = 1; k <= n; k++) {
    const i = (route.cur + k) % n;
    if (route.spots[route.ids[i]].st === "todo") return i;
  }
  return route.cur;
}
function setSpot(st) {
  const id = route.ids[route.cur], s = route.spots[id];
  if (st === "done") {
    if (!s.disp) { setMsg("rtMsg", t("needDisp"), "err"); return; }
    if (s.photo && !s.after) { setMsg("rtMsg", t("needAfter"), "err"); return; }
    if (!s.photo && !!s.before !== !!s.after) { setMsg("rtMsg", t("rtBoth"), "err"); return; }
  }
  s.st = st;
  if (st !== "todo") route.cur = nextTodo();
  persist(); drawRoute(); renderRoute();
}
async function takePhoto(which, file) {
  if (!file) return;
  const s = route.spots[route.ids[route.cur]];
  try { s[which] = await CV.shrinkPhoto(file); } catch (e) { setMsg("rtMsg", t("photoErr"), "err"); return; }
  await persist();
  renderRoute();
}

// Am Ende: alles nacheinander abhaken. Fehler der Datenbank sind endgültig, Netzfehler bleiben für einen neuen Versuch.
async function finishRoute() {
  if (finishing || !route) return;
  finishing = true;
  try { await finishSteps(); } finally { finishing = false; }
}
// Endgültig sind nur Antworten, bei denen ein neuer Versuch nichts ändert (z. B. Stelle nicht mehr offen)
const FINAL = [400, 403, 404, 409, 413, 422];
async function finishSteps() {
  const rt = route;   // lokale Kopie: Abmelden unterwegs darf die Schleife nicht abbrechen
  const todo = rt.ids.filter((id) => ["done", "fake"].includes(rt.spots[id].st) && !rt.spots[id].res);
  if (!todo.length) {
    if (!confirm(t("rtFinishNone"))) return;
    await endRoute(true); closePanel(); return;
  }
  if (!me) await loadMe();
  // Punktestand vor dem ersten Versuch merken, damit ein neuer Versuch die ganze Route zählt
  if (rt.p0 == null) rt.p0 = me ? Number(me.punkte) : 0;
  const before = rt.p0;
  let retry = false, i = 0;
  for (const id of todo) {
    i++;
    renderSending(i, todo.length);
    const s = rt.spots[id];
    const kind = s.st === "fake" ? "fake" : s.photo ? "nachher" : s.before && s.after ? "fotos" : "ohne_foto";
    try {
      const body = { report_id: id, user_id: CV.user.id, kind };
      if (kind !== "fake") body.disposal = s.disp;
      // Hochgeladene Pfade merken: ein neuer Versuch lädt nicht doppelt hoch
      if (kind === "fotos" && !s.beforePath) { s.beforePath = await CV.uploadBlob(s.before, me.photo_key); await persist(); }
      if ((kind === "fotos" || kind === "nachher") && !s.afterPath) { s.afterPath = await CV.uploadBlob(s.after, me.photo_key); await persist(); }
      if (kind === "fotos") body.before_photo_path = s.beforePath;
      if (kind === "fotos" || kind === "nachher") body.after_photo_path = s.afterPath;
      await CV.api("/rest/v1/cleanups", { method: "POST", headers: { Prefer: "return=minimal" }, body: JSON.stringify(body) });
      s.res = "ok";
      s.before = null; s.after = null;   // hochgeladen: Speicher freigeben
      const r = reports.find((x) => x.id === id);
      if (r) {
        if (kind === "fake") reports = reports.filter((x) => x.id !== id);
        else r.status = s.disp === "depot" ? "depot" : "cleaned";
      }
    } catch (err) {
      if (FINAL.includes(err.status)) s.res = cleanupErrorText(err);   // endgültig
      else retry = true;                                               // Netz, Anmeldung, Server: später nochmal
    }
    await persist();
  }
  // Alles abgehakt (kein neuer Versuch nötig): Route abschließen, erst dann verteilt die Datenbank die Punkte
  if (!retry && rt.teamId) {
    try { await CV.rpc("finish_team_route", { p_route: rt.teamId }); rt.finished = true; await persist(); }
    catch (e) { if (!FINAL.includes(e.status)) retry = true; }
  }
  await loadMe();
  loadStats(); loadRanking();
  // Neue Depots gleich sichtbar machen (Depot-Ebene ist sonst aus)
  if (!showDepot && todo.some((id) => rt.spots[id].res === "ok" && rt.spots[id].st === "done" && rt.spots[id].disp === "depot")) setDepots(true);
  results = { points: Math.round(((me ? Number(me.punkte) : before) - before) * 10) / 10, retry };
  if (!retry) {
    const keep = rt;
    await endRoute(true);
    results.spots = keep.ids.map((id, n) => ({ n: n + 1, s: keep.spots[id] }));
  } else {
    results.spots = rt.ids.map((id, n) => ({ n: n + 1, s: rt.spots[id] }));
    drawRoute();
  }
  routeMode = "done";
  openRoute();
}

// ---------- Fenster ----------
function renderSending(i, n) {
  const box = $("p-route");
  box.replaceChildren(el("h2", { text: t("rtWalkT") }),
    el("p", { className: "strong", text: tr("rtSending", { i, n }) }));
}
function photoBox(which, label, blob) {
  const inp = el("input", { type: "file", accept: "image/*", capture: "environment",
    on: { change: (e) => takePhoto(which, e.target.files[0]) } });
  return el("label", { className: "phbox" + (blob ? " on" : "") }, inp,
    blob ? el("img", { src: objUrl(blob), alt: "" }) : null,
    blob ? null : el("span", { html: CAM_SVG, "aria-hidden": "true" }),
    el("span", { text: label }));
}
// Schieberegler für den Umkreis: beim Ziehen nur die Anzeige, beim Loslassen den Zoom setzen
// (der setzt Umkreis und Vorschläge neu und zeichnet das Fenster neu).
function rangeBox() {
  const i = nearestStep(plan.radius);
  const val = el("span", { className: "rtrv", text: tr("rtRadius", { m: fmtM(plan.radius) }) });
  const ex = el("span", { className: "rtrx", text: tr("rtWalk", { min: walkMin(plan.radius) }) });
  const input = el("input", { type: "range", id: "rtRange", min: "0", max: String(RANGE_STEPS.length - 1), step: "1", value: String(i),
    "aria-label": t("rtRangeL"), "aria-valuetext": fmtM(RANGE_STEPS[i]),
    on: {
      input: (e) => { const m = RANGE_STEPS[+e.currentTarget.value]; val.textContent = tr("rtRadius", { m: fmtM(m) });
        ex.textContent = tr("rtWalk", { min: walkMin(m) }); e.currentTarget.setAttribute("aria-valuetext", fmtM(m)); },
      change: (e) => { zoomToRadius(RANGE_STEPS[+e.currentTarget.value]); if (e.currentTarget !== document.activeElement || isMobile()) collapsePlan(); }
    } });
  return el("div", { className: "rtrange" }, el("label", { htmlFor: "rtRange", className: "strong" }, val), input, ex);
}
// kleines „i“, klappt den Absatz mit der id auf und zu (Stil .ibtn aus index.html)
function infoBtn(id) {
  return el("button", { type: "button", className: "ibtn", "aria-expanded": "false", "aria-controls": id, "aria-label": t("rtMore"), text: "i",
    on: { click: (e) => { const b = e.currentTarget, open = b.getAttribute("aria-expanded") !== "true";
      b.setAttribute("aria-expanded", String(open)); $(id).hidden = !open; } } });
}
function renderRoute() {
  const box = $("p-route");
  const focusId = document.activeElement && box.contains(document.activeElement) ? document.activeElement.id : "";
  rtUrls.forEach((u) => URL.revokeObjectURL(u)); rtUrls = [];
  const kids = [];
  const msg = el("p", { className: "msg", id: "rtMsg", role: "status" });

  if (routeMode === "done" && results) {
    kids.push(el("h2", { text: t("rtResultT") }),
      el("p", { className: "strong", text: tr("rtPoints", { p: String(results.points).replace(".", lang === "de" ? "," : ".") }) }));
    if (results.retry) kids.push(el("p", { className: "msg err", text: t("rtRetry") }));
    kids.push(el("ul", { className: "rtlist plain" }, results.spots.filter((x) => x.s.st === "done" || x.s.st === "fake").map((x) =>
      el("li", {}, el("span", { text: x.n + ". " + t("cat_" + x.s.category) + (x.s.stadtteil ? " · " + x.s.stadtteil : "") }),
        el("span", { className: x.s.res === "ok" ? "ok" : "err", text: x.s.res === "ok" ? t("rtOk") : x.s.res || "…" })))));
    kids.push(results.retry
      ? el("button", { type: "button", className: "btn red", text: t("rtRetryBtn"), on: { click: () => { results = null; routeMode = "walk"; finishRoute(); } } })
      : el("button", { type: "button", className: "btn green", text: t("rtClose"), on: { click: () => { results = null; routeMode = null; closePanel(); } } }));
    box.replaceChildren(...kids);
    return;
  }

  if (planAsk && !plan && !route) {
    box.replaceChildren(el("h2", { text: t("rtAskT") }),
      el("p", { text: t("rtAskP") }),
      el("button", { type: "button", className: "btn red", id: "rtAskYes", text: t("rtAskYes"), on: { click: () => startPlan() } }),
      el("button", { type: "button", className: "linkbtn", text: t("rtAskNo"), on: { click: () => { planAsk = false; closePanel(); } } }));
    if (focusId === "rtAskYes" || !focusId) requestAnimationFrame(() => { const b = $("rtAskYes"); if (b && !isMobile()) b.focus({ preventScroll: true }); });
    return;
  }

  if (plan) {
    const sel = [...plan.sel].map((id) => reports.find((r) => r.id === id)).filter(Boolean);
    const withPhoto = sel.filter((r) => r.photo_path).length;
    const ps = planStart(sel);
    const ord = orderFrom(ps.spot, sel);
    const len = ord.length ? pathLength(ord[0], ord.slice(1)) : 0;
    // Um den Standort, solange der Kreis noch dort liegt (10 m Spielraum); nach dem Verschieben um die Kartenmitte
    const atLoc = plan.loc && dist(plan.loc, plan.center) < 10;
    kids.push(el("button", { type: "button", className: "rtbar", "aria-expanded": "false",
        on: { click: () => { planMin = false; drawRoute(); renderRoute(); } } },
        el("span", { className: "rtbar-t" }, el("b", { text: t("rtPlanT") }),
          el("span", { text: tr("rtRadius", { m: fmtM(plan.radius) }) + " · " + tr("rtBarN", { n: sel.length }) })),
        el("span", { className: "rtbar-go", text: t("rtNext") })),
      el("h2", { text: t("rtPlanT") }),
      el("p", { className: "dq", text: t(atLoc ? "rtAround" : plan.loc ? "rtAroundMoved" : "rtAroundMap") }),
      rangeBox(),
      el("p", { className: "strong", text: tr("rtSum", { n: sel.length, k: withPhoto, km: km(len) }),
        }, " ", infoBtn("rtInfo")),
      el("p", { className: "winfo", id: "rtInfo", hidden: true,
        text: t("rtMoveHint") + " " + t("rtPick") + " " + tr("rtUntil", { time: fmtTime(expectedUntil()) }) }),
      ps.spot ? el("p", { className: "rtstart", text: tr("rtStart", { s: spotName(ps.spot) }) + " (" + t(ps.byLoc ? "rtStartLoc" : "rtStartMid") + ")" }) : null,
      ptsBox(sel.map((r) => r.id)));
    if (sel.length - withPhoto > NOPHOTO_MAX) kids.push(el("p", { className: "note warn", text: t("rtNoPhotoWarn") }));
    kids.push(msg,
      el("div", { className: "rtfoot" },   // fest am unteren Rand des Fensters, ohne Scrollen sichtbar
        el("button", { type: "button", className: "btn red", text: t("rtSave"), on: { click: (e) => saveRoute(e.currentTarget) } }),
        el("button", { type: "button", className: "linkbtn", text: t("cancel"), on: { click: cancelRoute } })));
    box.replaceChildren(...kids.filter((k) => k != null));   // ohne Startstelle ist ein Eintrag null (sonst Text „null“)
    if (focusId && $(focusId)) $(focusId).focus({ preventScroll: true });   // Schieberegler per Tastatur: Fokus bleibt
    return;
  }

  if (!route) { box.replaceChildren(...kids); return; }

  const n = route.ids.length;
  const done = route.ids.filter((id) => route.spots[id].st !== "todo" && route.spots[id].st !== "skip").length;
  const valid = route.until && new Date(route.until) > new Date();
  kids.push(el("p", { className: "meta rthead" },
    el("b", { text: t("rtWalkT") + " · " + tr("rtStatus", { d: done, n }) }), " · ",
    el("span", { text: valid ? tr("rtResUntil", { time: fmtTime(route.until) }) : t("rtResGone") })));

  // aktuelle Stelle
  const id = route.ids[route.cur], s = route.spots[id];
  const title = t("cat_" + s.category) + (s.stadtteil ? " · " + s.stadtteil : "");
  kids.push(el("p", { className: "note", text: tr("rtSpot", { i: route.cur + 1, n }) + (s.photo ? " · 📷 " + t("rtPhotoSpot") : "") }),
    el("h2", { text: title }));
  if (meLL) kids.push(el("p", { className: "meta", text: tr("rtDist", { m: fmtM(dist(meLL, s)) }) }));
  if (route.cur !== 0) kids.push(el("button", { type: "button", className: "btn line", text: t("rtHereStart"), on: { click: () => setStartHere(route.cur) } }));
  if (s.description) kids.push(el("p", { text: s.description }));
  if (s.photo) kids.push(el("div", { className: "thumbs" }, el("img", { src: CV.photoUrl(s.photo), alt: "", loading: "lazy" })));

  if (s.st !== "todo") {
    kids.push(el("p", { className: "strong", text: t(s.st === "done" ? "rtStDone" : s.st === "fake" ? "rtStFake" : "rtStSkip") }),
      el("button", { type: "button", className: "btn ghost", text: t("rtChange"), on: { click: () => setSpot("todo") } }));
  } else {
    if (!s.disp && route.lastDisp) s.disp = route.lastDisp;
    kids.push(el("p", { className: "dq", text: t("dispQ") }),
      el("div", { className: "disp" }, DISPOSALS.map((d) => el("button", {
        type: "button", className: "dsp" + (s.disp === d ? " on" : ""), text: t("d_" + d),
        on: { click: () => { s.disp = d; route.lastDisp = d; persist(); renderRoute(); } } }))));
    if (s.disp === "depot") kids.push(el("div", { className: "depothint" }, el("p", { className: "dq", text: t("depotBoxT") }),
      el("ul", { className: "tips" }, t("depotTips").map((x) => el("li", { text: x })))));
    if (s.photo) {
      kids.push(el("p", { className: "note strong-note", text: t("rtAfterHint") }),
        el("div", { className: "photos-in one" }, photoBox("after", t("after"), s.after)));
    } else {
      kids.push(el("div", { className: "photos-in" }, photoBox("before", t("before"), s.before), photoBox("after", t("after"), s.after)),
        el("p", { className: "note", text: t("rtOwnPhotos") }));
    }
    kids.push(msg, el("div", { className: "row" },
      el("button", { type: "button", className: "btn green", text: t("rtDone"), on: { click: () => setSpot("done") } }),
      s.photo ? null : el("button", { type: "button", className: "btn line", text: t("rtFake"), on: { click: () => setSpot("fake") } })),
      el("button", { type: "button", className: "linkbtn", text: t("rtSkip"), on: { click: () => setSpot("skip") } }));
  }

  kids.push(el("div", { className: "row rtnav" },
    el("button", { type: "button", className: "btn ghost", text: t("rtPrev"), disabled: route.cur === 0,
      on: { click: () => { route.cur--; persist(); drawRoute(); renderRoute(); } } }),
    el("button", { type: "button", className: "btn ghost", text: t("rtNext"), disabled: route.cur === n - 1,
      on: { click: () => { route.cur++; persist(); drawRoute(); renderRoute(); } } })));

  kids.push(el("details", { className: "rtall" }, el("summary", { text: t("rtAll") }),
    el("ol", { className: "rtlist" }, route.ids.map((x, i) => {
      const p = route.spots[x];
      return el("li", { className: i === route.cur ? "cur" : "" },
        el("button", { type: "button", className: "linkbtn", text: (p.photo ? "📷 " : "") + t("cat_" + p.category) + (p.stadtteil ? " · " + p.stadtteil : ""),
          on: { click: () => { route.cur = i; persist(); drawRoute(); renderRoute(); } } }),
        el("span", { className: p.st === "done" || p.st === "fake" ? "ok" : "", text: p.st === "todo" ? "" : t(p.st === "done" ? "rtStDone" : p.st === "fake" ? "rtStFake" : "rtStSkip") }));
    }))));

  kids.push(ptsBox(route.ids.filter((x) => !route.spots[x].res && route.spots[x].st !== "fake")));
  if (route.token && valid) kids.push(teamBox());
  const ready = route.ids.filter((x) => ["done", "fake"].includes(route.spots[x].st) && !route.spots[x].res).length;
  kids.push(el("button", { type: "button", className: "btn red", text: tr("rtFinish", { n: ready }), on: { click: finishRoute } }),
    el("div", { className: "row" },
      el("button", { type: "button", className: "linkbtn", text: t("rtMap"), on: { click: () => showPanel("p-intro") } }),
      el("button", { type: "button", className: "linkbtn", text: t("rtCancel"), on: { click: cancelRoute } })));
  box.replaceChildren(...kids);
}

const spotName = (r) => t("cat_" + r.category) + (r.stadtteil ? " · " + r.stadtteil : "");

// „Hier starten“: die gewählte Stelle wird Stelle 1, der Rest neu sortiert (Luftlinie, nur im Browser).
// Erledigte Stellen behalten ihren Stand. Die Reservierungen ändern sich nicht.
function setStartHere(i) {
  const sid = route.ids[i];
  const objs = route.ids.map((id) => Object.assign({ id }, route.spots[id]));
  const first = objs.find((o) => o.id === sid);
  route.ids = orderFrom(first, objs).map((o) => o.id);
  route.start = { lat: first.lat, lng: first.lng };
  route.cur = 0;
  persist(); drawRoute(); renderRoute();
  toast(t("rtReordered"));
}

// „Diese Route bringt bis zu X Punkte“: nur die Datenbank rechnet (route_points_preview, Migration _17).
// Der Browser zeigt nur die Zahl an. Ohne Antwort (Netz, Migration fehlt) bleibt der Hinweis weg.
function ptsBox(ids) {
  const box = el("div", { id: "rtPts", hidden: true }, el("p", { className: "rtpts" }), el("p", { className: "note", text: t("rtPtsNote") }));
  const key = [...ids].sort().join(",");
  if (pts.key === key && pts.val != null) fillPts(box, pts.val);
  else if (ids.length) {
    clearTimeout(pts.timer);
    pts.timer = setTimeout(() => loadPts(ids, key), 300);
  }
  return box;
}
function fillPts(box, x) {
  box.hidden = false;
  box.firstChild.textContent = x === 1 ? t("rtPts1") : tr("rtPts", { x });
}
async function loadPts(ids, key) {
  try {
    const x = Number(await CV.rpc("route_points_preview", { p_ids: ids }));
    pts = { key, val: x, timer: null };
    if ($("rtPts")) fillPts($("rtPts"), x);
  } catch (e) { /* kein Hinweis */ }
}

// ---------- Routensymbol als Schalter ----------
// an = volle Farbe, aus = blass (aria-pressed). Ohne Route: Tippen startet die Planung.
function syncRouteUi() {
  const has = !!(route || plan || results || (team && team.info));
  const btn = $("routeBtn");
  btn.classList.toggle("has", has);
  btn.setAttribute("aria-pressed", String(has && routeShown));
  for (const lay of [routeLayer, teamLayer]) {
    if (routeShown && !map.hasLayer(lay)) map.addLayer(lay);
    else if (!routeShown && map.hasLayer(lay)) map.removeLayer(lay);
  }
  document.body.classList.toggle("rt-min", !!plan && planMin && isMobile() && !$("p-route").hidden);
}
// Handy: Fenster der Planung zur Leiste machen, sobald die Karte berührt wird
function collapsePlan() {
  if (!plan || planMin || !isMobile()) return;
  planMin = true;
  syncRouteUi();
}
map.getContainer().addEventListener("pointerdown", collapsePlan);
map.getContainer().addEventListener("wheel", collapsePlan, { passive: true });
function toggleRoute() {
  if (plan) { cancelRoute(); return; }                       // Planung: aus = verwerfen (noch nichts gespeichert)
  if (route || (team && team.info)) {
    routeShown = !routeShown;
    if (!routeShown) {
      if (!$("p-route").hidden || !$("p-team").hidden) closePanel();
      syncRouteUi();
      toast(t("rtHidden"));
    } else {
      syncRouteUi();
      if (route) openRoute(); else openTeam();
    }
    draw();
    return;
  }
  if (results) { openRoute(); return; }
  if (team) { openTeam(); return; }
  askPlan();
}

// ---------- Team: Einladungslink (Host) ----------
const teamUrl = (token) => location.origin + location.pathname + "#team=" + token;
function teamBox() {
  const url = teamUrl(route.token);
  const input = el("input", { type: "text", readOnly: true, value: url, className: "tmlink", "aria-label": t("tmLinkLabel"),
    on: { focus: (e) => e.currentTarget.select() } });
  const canShare = isMobile() && typeof navigator.share === "function";
  return el("div", { className: "tmbox" },
    el("p", { className: "strong", text: t("tmLinkT") }),
    el("p", { className: "note", text: tr("tmLinkP", { time: fmtTime(route.until) }) }),
    input,
    el("div", { className: "row" },
      el("button", { type: "button", className: "btn line", text: t("tmCopy"), on: { click: () => copyLink(url, input) } }),
      canShare ? el("button", { type: "button", className: "btn line", text: t("tmShare"), on: { click: () => shareLink(url, input) } }) : null,
      el("button", { type: "button", className: "linkbtn", text: t("tmRefresh"), on: { click: refreshMembers } })),
    el("p", { className: "meta", id: "tmMembers", text: tr("tmMembers", { n: route.members || 1 }) }),
    el("p", { className: "note", text: t("tmOrderNote") }),
    el("p", { className: "note", text: t("tmPointsNote") }));
}
async function shareLink(url, input) {
  try { await navigator.share({ title: "Clean Veedel", text: t("tmIntro"), url }); return; }
  catch (e) { if (e && e.name === "AbortError") return; }
  copyLink(url, input);   // Teilen nicht möglich: kopieren
}
async function copyLink(url, input) {
  try { await navigator.clipboard.writeText(url); toast(t("tmCopied")); }
  catch (e) { input.focus(); input.select(); toast(t("tmCopyErr")); }
}
async function refreshMembers() {
  if (!route || !route.token) return;
  try {
    const info = await CV.rpc("team_route_info", { p_token: route.token });
    route.members = Number(info.members) || 1;
    await persist();
    if ($("tmMembers")) $("tmMembers").textContent = tr("tmMembers", { n: route.members });
  } catch (e) { /* abgelaufen: Anzeige bleibt */ }
}

// ---------- Team: Link öffnen (Teilnehmende, mit und ohne Konto) ----------
// Token nur im Speicher: kein Cookie, kein localStorage, nichts in der Datenbank ohne Konto.
let team = null;   // { token, info, err, joined }
const teamLayer = L.layerGroup().addTo(map);
function readTeamLink() {
  if (!/^#team=/.test(location.hash)) return;
  const m = /^#team=([0-9a-f]{64})$/.exec(location.hash);
  // Token aus der Adresszeile entfernen (sonst landet er z. B. in Lesezeichen oder Bildschirmfotos).
  // Aus dem Browserverlauf entfernt replaceState ihn nicht sicher.
  history.replaceState(null, "", location.pathname + location.search);
  team = { token: m ? m[1] : null, info: null, err: m ? null : "token", joined: false };
  showPanel("p-team");
  renderTeam();
}
function teamErr(e) {
  const m = (e && e.message) || "";
  return m === "full" ? "full" : m === "login" ? "login" : m === "token" || (e && [400, 404].includes(e.status)) ? "token" : "error";
}
async function teamLoad(join, fit = true) {
  const tm = team;
  if (!tm || !tm.token) return;
  let info = null, err = null;
  try { info = await CV.rpc(join ? "join_team_route" : "team_route_info", { p_token: tm.token }); }
  catch (e) { err = teamErr(e); }
  if (team !== tm) return;   // Route inzwischen ausgeblendet: Antwort verwerfen
  if (err === "login") { openAuth(); return; }
  if (err && $("p-team").hidden) { team = null; teamLayer.clearLayers(); return; }   // im Hintergrund ungültig: weg
  if (err) team.err = err;
  else { team.info = info; team.err = null; if (join) team.joined = true; if (fit) routeShown = true; }
  if (!$("p-team").hidden) renderTeam();
  drawTeam(fit);
  syncRouteUi();
}
function drawTeam(fit) {
  teamLayer.clearLayers();
  if (!team || !team.info) return;   // bleibt auf der Karte, auch wenn das Fenster zu ist
  const sp = team.info.spots || [];
  if (!sp.length) return;
  teamLayer.addLayer(L.polyline(sp.map((x) => [x.lat, x.lng]), { color: "#1A1A1A", weight: 3, opacity: 0.6, dashArray: "6 6", interactive: false }));
  sp.forEach((x, i) => teamLayer.addLayer(L.marker([x.lat, x.lng], {
    keyboard: false, interactive: false, zIndexOffset: 900,
    icon: L.divIcon({ className: "", iconSize: [26, 26], iconAnchor: [13, 13],
      html: '<span class="rmk ' + (x.done ? "done" : "num") + '">' + (x.done ? "✓" : i + 1) + (x.photo ? '<i class="pcam">' + CAM_SVG + "</i>" : "") + "</span>" })
  })));
  if (fit) map.fitBounds(L.latLngBounds(sp.map((x) => [x.lat, x.lng])), { padding: [32, 32], maxZoom: 17 });
}
function renderTeam() {
  const box = $("p-team");
  if (!team) { box.replaceChildren(); return; }
  const kids = [el("h2", { text: t("tmT") })];
  if (team.err) {
    kids.push(el("p", { className: "msg err", role: "alert", text: t(team.err === "full" ? "tmFull" : team.err === "token" ? "tmBad" : "error") }),
      el("button", { type: "button", className: "linkbtn", text: t("close"), on: { click: closePanel } }));
    box.replaceChildren(...kids);
    return;
  }
  const info = team.info;
  // Vor dem Beitritt: Kurzerklärung
  if (!info || (CV.user && !info.is_member && !team.joined)) {
    kids.push(el("p", { className: "strong", text: t("tmIntro") }));
    if (CV.user) {
      kids.push(el("button", { type: "button", className: "btn red", text: t("tmJoin"), on: { click: () => teamLoad(true) } }));
    } else {
      kids.push(el("button", { type: "button", className: "btn red", text: t("tmLoginJoin"), on: { click: openAuth } }),
        el("button", { type: "button", className: "btn line", text: t("tmView"), on: { click: () => teamLoad(false) } }),
        el("p", { className: "note", text: t("tmNoAcc") }),
        el("p", { className: "note", text: t("tmReopen") }));
    }
    kids.push(el("button", { type: "button", className: "linkbtn", text: t("cancel"), on: { click: closePanel } }));
    box.replaceChildren(...kids);
    return;
  }
  const sp = info.spots || [];
  const doneN = sp.filter((x) => x.done).length;
  kids.push(el("p", { className: "meta rthead" },
    el("b", { text: tr("rtStatus", { d: doneN, n: sp.length }) }), " · ", el("span", { text: tr("tmUntil", { time: fmtTime(info.expires_at) }) })),
    el("p", { className: "note", text: t(info.is_host ? "tmYouHost" : info.is_member ? "tmYouIn" : "tmViewOnly") }),
    el("p", { className: "meta", text: tr("tmMembers", { n: info.members }) }),
    el("ol", { className: "rtlist" }, sp.map((x) => el("li", {},
      el("span", { text: t("cat_" + x.category) + (x.stadtteil ? " · " + x.stadtteil : "") + (x.photo ? " · 📷" : "") }),
      el("span", { className: x.done ? "ok" : "", text: " " + (x.done ? t("tmSpotDone") : "") })))));
  if (!CV.user) kids.push(el("button", { type: "button", className: "btn red", text: t("tmLoginJoin"), on: { click: openAuth } }),
    el("p", { className: "note", text: t("tmReopen") }));
  kids.push(el("div", { className: "row" },
    el("button", { type: "button", className: "linkbtn", text: t("tmRefresh"), on: { click: () => teamLoad(false, false) } }),
    el("button", { type: "button", className: "linkbtn", text: t("close"), on: { click: closePanel } })),
    el("button", { type: "button", className: "linkbtn", text: t("tmHide"), on: { click: hideTeam } }));
  box.replaceChildren(...kids);
}
// Fenster zu (X, Wischen, anderes Fenster): eine geladene Team-Route bleibt auf der Karte und lässt sich über das
// Routensymbol wieder öffnen. Der Token bleibt nur im Arbeitsspeicher (weg beim Neuladen). Ohne geladene Route
// (Fehler oder nur Kurzerklärung) wird alles verworfen.
// Mit eigener Route, Planung oder Auswertung öffnet das Routensymbol diese: dann die Team-Route ebenfalls verwerfen,
// sonst bliebe sie unerreichbar auf der Karte.
teamOnClose = (hint) => {
  if (!team) return;
  if (team.err || !team.info || route || plan || results) { team = null; teamLayer.clearLayers(); return; }
  if (hint) toast(t("tmKept"));
};
function hideTeam() { team = null; teamLayer.clearLayers(); closePanel(); syncRouteUi(); }
function openTeam() { showPanel("p-team"); renderTeam(); teamLoad(false, false); }
// Nach der Anmeldung im Team-Fenster: direkt zur Beitrittsfrage bzw. Ansicht mit „dabei“
window.addEventListener("cv-auth", () => {
  if (!team) return;
  if ($("p-team").hidden) { if (CV.user && team.token && !team.err) teamLoad(false, false); return; }
  if (CV.user && team.token && !team.err) { showPanel("p-team"); teamLoad(false); }
  else renderTeam();
});

// ---------- Start, Anmeldung, Sprache ----------
async function restoreRoute() {
  const saved = await routeDb.get();
  if (!saved) return;
  // Vergessene Route: einen Tag nach Ende der Reservierung löschen (auch ohne Anmeldung)
  if (!saved.until || Date.now() > new Date(saved.until).getTime() + 24 * 3600e3) { await routeDb.del(); return; }
  if (!CV.user) return;                                    // erst nach der Anmeldung
  if (saved.user !== CV.user.id || saved.v !== 1) { await routeDb.del(); return; }
  route = saved;
  routeMode = "walk";
  routeShown = true;
  startWatch();
  drawRoute();
  if (!team) openRoute();   // ein gerade geöffneter Team-Link bleibt vorne
  toast(t("rtRestored"));
}
window.addEventListener("cv-auth", (ev) => {
  if (!CV.user && ev.detail && ev.detail.explicit && (route || plan || results)) {
    // Abgemeldet: cv.js löscht die Datenbank, hier nur die Anzeige leeren (Reservierungen laufen von selbst ab).
    // Läuft nur die Sitzung ab, bleibt die Route für die nächste Anmeldung erhalten.
    route = null; plan = null; planMin = false; results = null; routeMode = null; routeShown = true; stopWatch(); drawRoute(); closePanel();
  } else if (CV.user && !route) {
    restoreRoute();
  }
});
routeLang = () => { if (!$("p-route").hidden) renderRoute(); if (!$("p-team").hidden) renderTeam(); drawRoute(); };
// Fenster geschlossen (X, Wischen, Esc): Planung verwerfen, fertige Auswertung schließen. Eine laufende Route bleibt.
// Handy: X oder Wischen während der Planung macht sie zur Leiste (verwerfen über „Abbrechen“ oder Routensymbol)
routeKeepOpen = () => {
  if (!plan || !isMobile()) return false;
  collapsePlan();
  return true;
};
routeOnClose = () => {
  if (plan) { plan = null; planMin = false; routeMode = null; drawRoute(); }
  else if (routeMode === "done" && results && !results.retry) { results = null; routeMode = null; }
};
// Läuft schon eine Planung, nur das Fenster zeigen (Kreis und Auswahl bleiben)
$("routeBtn").addEventListener("click", toggleRoute);
// Host: Zahl der Teilnehmenden, Teilnehmende: Zahl und erledigte Stellen alle 30 Sekunden neu laden (nur bei offenem Fenster,
// sichtbarer Seite und laufender Route)
setInterval(() => {
  // Abgelaufene Team-Route verschwindet, auch wenn ihr Fenster zu ist (Token nicht länger im Speicher als nötig)
  if (team && team.info && new Date(team.info.expires_at) <= new Date()) {
    if ($("p-team").hidden) { team = null; teamLayer.clearLayers(); }
    else { team.err = "token"; teamLayer.clearLayers(); renderTeam(); }
  }
  if (document.hidden) return;
  if (route && route.token && !$("p-route").hidden) refreshMembers();
  if (team && team.info && !team.err && !$("p-team").hidden) teamLoad(false, false);
}, 30000);

applyLang();
loadReservations().then(restoreRoute);
readTeamLink();
addEventListener("hashchange", readTeamLink);
