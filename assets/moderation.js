// Clean Veedel – Moderation für Admin und Moderatoren (Übergabe Version 5, PR B, 18.12.2026)
// Wird von index.html nur nachgeladen, wenn die Datenbank dem angemeldeten Konto eine Rolle meldet (my_staff_role).
// Das ist Komfort, kein Schutz: Jede Aktion prüft die Datenbank selbst (Migration 20261218_19, Edge Function „moderate“).
// Nutzt die gemeinsamen Teile aus index.html: $, t, T, mkEl, map, reports, openPin, closePanel, toast, CV.
"use strict";

(() => {
  Object.assign(T.de, {
    mdT: "Moderation", mdOwn: "Eigene Stelle: Das muss jemand anderes prüfen.",
    mdQueue: "Prüfliste", mdLog: "Protokoll", mdTeam: "Team", mdEmpty: "Nichts zu prüfen. 👍", mdLogEmpty: "Noch keine Einträge.",
    mdMore: "Mehr laden", mdShow: "Auf der Karte", mdErr: "Das hat nicht geklappt. Bitte versuche es noch einmal.",
    md_hide: "Ausblenden", md_unhide: "Einblenden", md_edit: "Bearbeiten", md_reset: "Wieder öffnen", md_restore: "Abhakung wiederherstellen",
    md_dismiss: "Hinweise verwerfen", md_photo: "Foto entfernen", md_delete: "Endgültig löschen",
    md_staff_add: "Moderation: ernannt", md_staff_remove: "Moderation: entfernt", md_setting: "Schalter geändert",
    mdq_hide: "Die Stelle verschwindet von der Karte. Punkte bleiben. Du kannst sie wieder einblenden.",
    mdq_unhide: "Die Stelle erscheint wieder wie vorher.",
    mdq_edit: "Veedel und Gefahr rechnet die Datenbank neu.",
    mdq_reset: "Die Abhakung gilt nicht mehr: Stelle wieder offen, Punkte weg.",
    mdq_restore: "Die letzte Abhakung gilt wieder, mit Punkten.",
    mdq_dismiss: "Die Hinweise werden gelöscht. Die Stelle bleibt, wie sie ist.",
    mdq_photo: "Das Foto wird gelöscht und lässt sich nicht wiederherstellen. Punkte bleiben.",
    mdq_delete: "Nur für Testdaten und rechtswidrige Inhalte. Nicht umkehrbar. Verschwindet mit: Abhakungen {c}, Punkte {p}, Fotos {f}.",
    mdReason: "Grund", mdChoose: "– bitte wählen –", mdNeedReason: "Bitte wähle einen Grund.",
    mr_fake: "Fake", mr_doppelt: "Doppelt", mr_unangemessen: "Unangemessen", mr_person: "Person/Kennzeichen im Foto", mr_ort: "Falscher Ort",
    mr_test: "Test", mr_geprueft: "Geprüft, in Ordnung", mr_sonstiges: "Sonstiges",
    mdDup: "Welche Stelle bleibt?", mdDupNone: "keine Angabe",
    mdSave: "Speichern", mdMove: "Position ändern", mdMoveHint: "Zieh den roten Punkt an die richtige Stelle.", mdMoveOk: "Übernehmen", mdMoved: "Neue Position gewählt.",
    mdDone_hide: "Ausgeblendet.", mdDone_unhide: "Wieder eingeblendet.", mdDone_edit: "Gespeichert.", mdDone_reset: "Die Stelle ist wieder offen.",
    mdDone_restore: "Die Abhakung gilt wieder.", mdDone_dismiss: "Hinweise verworfen.", mdDone_delete: "Endgültig gelöscht.",
    mdDone_photo: "Foto gelöscht. Zwischenspeicher zeigen es vielleicht noch bis zu einer Stunde.",
    mdReauth: "Zur Sicherheit: Bitte melde dich neu an. Danach hast du 15 Minuten.", mdReauthBtn: "Neu anmelden",
    me_forbidden: "Dafür fehlt dir die Berechtigung.", me_outside: "Die Position liegt nicht in Köln.", me_wording: "Der Text enthält ein gesperrtes Wort.",
    me_category: "Bitte wähle mindestens eine Kategorie.", me_unchanged: "Es hat sich nichts geändert.", me_gone: "Der Stand hat sich geändert. Bitte neu öffnen.",
    me_photos: "Die Datei ließ sich nicht löschen. Bitte versuche es noch einmal.", me_already: "Das Konto hat schon eine Rolle.",
    me_nouser: "Kein Konto mit dieser Adresse.", me_dup: "Diese Stelle gibt es nicht mehr auf der Karte.",
    ma_dispute: "Nicht sauber", ma_fake: "Fake-Hinweis", ma_hidden: "Ausgeblendet", maCommunity: "durch Hinweise", mdClean: "Ist sauber", mdNoFake: "Kein Fake",
    st_hidden: "Ausgeblendet", mdUndone: "rückgängig gemacht", mdNobody: "gelöschtes Konto",
    mdRole_admin: "Admin", mdRole_moderator: "Moderation", mdActions: "{n} Aktionen, davon {u} von dir rückgängig gemacht ({p} %)",
    mdRemove: "Entfernen", mdRemoveQ: "{name} entfernen? Die Rolle endet sofort.", mdAddT: "Für die Moderation ernennen", mdMail: "E-Mail-Adresse des Kontos",
    mdFind: "Suchen", mdFound: "{name}, angemeldet seit {d}. Ist das die richtige Person?", mdAdd: "Ernennen", mdAdded: "Ernannt.", mdRemoved: "Entfernt.",
    mdCleanOk: "Nächtliches Aufräumen: zuletzt geklappt am {d}.", mdCleanBad: "Das nächtliche Aufräumen klappt nicht mehr, zuletzt am {d}. Bitte prüfen.",
    mdSwitch: "Zwei Konten können abgehakte Stellen wieder öffnen", mdSwitchI: "Aus: Hinweise kommen nur in die Prüfliste, wieder öffnen können nur Admin und Moderation.",
    mdBtn: "Moderation öffnen",
  });
  Object.assign(T.en, {
    mdT: "Moderation", mdOwn: "Your own spot: someone else has to check this.",
    mdQueue: "To check", mdLog: "Log", mdTeam: "Team", mdEmpty: "Nothing to check. 👍", mdLogEmpty: "No entries yet.",
    mdMore: "Load more", mdShow: "On the map", mdErr: "That didn't work. Please try again.",
    md_hide: "Hide", md_unhide: "Show again", md_edit: "Edit", md_reset: "Reopen", md_restore: "Restore check-off",
    md_dismiss: "Dismiss hints", md_photo: "Remove photo", md_delete: "Delete for good",
    md_staff_add: "Moderator appointed", md_staff_remove: "Moderator removed", md_setting: "Switch changed",
    mdq_hide: "The spot disappears from the map. Points stay. You can show it again.",
    mdq_unhide: "The spot appears again as before.",
    mdq_edit: "The database recalculates Veedel and danger.",
    mdq_reset: "The check-off no longer counts: spot open again, points gone.",
    mdq_restore: "The last check-off counts again, with points.",
    mdq_dismiss: "The hints are deleted. The spot stays as it is.",
    mdq_photo: "The photo is deleted and cannot be restored. Points stay.",
    mdq_delete: "Only for test data and illegal content. Cannot be undone. Also removed: check-offs {c}, points {p}, photos {f}.",
    mdReason: "Reason", mdChoose: "– please choose –", mdNeedReason: "Please choose a reason.",
    mr_fake: "Fake", mr_doppelt: "Duplicate", mr_unangemessen: "Inappropriate", mr_person: "Person/number plate in photo", mr_ort: "Wrong place",
    mr_test: "Test", mr_geprueft: "Checked, all fine", mr_sonstiges: "Other",
    mdDup: "Which spot stays?", mdDupNone: "not specified",
    mdSave: "Save", mdMove: "Change position", mdMoveHint: "Drag the red dot to the right place.", mdMoveOk: "Apply", mdMoved: "New position chosen.",
    mdDone_hide: "Hidden.", mdDone_unhide: "Visible again.", mdDone_edit: "Saved.", mdDone_reset: "The spot is open again.",
    mdDone_restore: "The check-off counts again.", mdDone_dismiss: "Hints dismissed.", mdDone_delete: "Deleted for good.",
    mdDone_photo: "Photo deleted. Caches may still show it for up to an hour.",
    mdReauth: "For security, please sign in again. You then have 15 minutes.", mdReauthBtn: "Sign in again",
    me_forbidden: "You don't have permission for this.", me_outside: "The position is not in Cologne.", me_wording: "The text contains a blocked word.",
    me_category: "Please choose at least one category.", me_unchanged: "Nothing has changed.", me_gone: "Things have changed. Please open it again.",
    me_photos: "The file could not be deleted. Please try again.", me_already: "This account already has a role.",
    me_nouser: "No account with this address.", me_dup: "That spot is no longer on the map.",
    ma_dispute: "Not clean", ma_fake: "Fake hint", ma_hidden: "Hidden", maCommunity: "by hints", mdClean: "Is clean", mdNoFake: "Not fake",
    st_hidden: "Hidden", mdUndone: "undone", mdNobody: "deleted account",
    mdRole_admin: "Admin", mdRole_moderator: "Moderator", mdActions: "{n} actions, {u} of them undone by you ({p}%)",
    mdRemove: "Remove", mdRemoveQ: "Remove {name}? The role ends immediately.", mdAddT: "Appoint a moderator", mdMail: "Email address of the account",
    mdFind: "Search", mdFound: "{name}, signed up {d}. Is this the right person?", mdAdd: "Appoint", mdAdded: "Appointed.", mdRemoved: "Removed.",
    mdCleanOk: "Nightly clean-up: last worked on {d}.", mdCleanBad: "The nightly clean-up has stopped working, last success on {d}. Please check.",
    mdSwitch: "Two accounts can reopen checked-off spots", mdSwitchI: "Off: hints only go to the checklist; only admin and moderators can reopen.",
    mdBtn: "Open moderation",
  });
  LOOK.hidden = { cls: "modhid", mark: "–", color: "#4B5563" };

  const REASONS = ["fake", "doppelt", "unangemessen", "person", "ort", "test", "sonstiges"];
  const PHOTO_REASONS = ["person", "unangemessen", "fake", "test", "sonstiges"];
  const OK_FIRST = ["unhide", "restore", "dismiss"];            // „Geprüft, in Ordnung“ nur, wo etwas bestätigt wird
  const fill = (k, o) => Object.entries(o).reduce((s, [a, b]) => s.replace("{" + a + "}", b), t(k));
  const btn = (text, cls, fn) => { const b = mkEl("button", cls, text); b.type = "button"; b.addEventListener("click", fn); return b; };
  const stamp = (d) => new Date(d).toLocaleString(lang === "de" ? "de-DE" : "en-GB", { day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" });
  const errKey = (m) => ({ own: "mdOwn", reason: "mdNeedReason", forbidden: "me_forbidden", outside: "me_outside", wording: "me_wording", category: "me_category",
    unchanged: "me_unchanged", photos: "me_photos", already: "me_already", duplicate_of: "me_dup", not_visible: "me_gone", not_hidden: "me_gone",
    not_clean: "me_gone", not_open: "me_gone", not_demoted: "me_gone", nothing: "me_gone", not_found: "me_gone", photo: "me_gone" }[m] || "mdErr");
  let role = null, moving = false;

  // ---------- Stile und Grundgerüst ----------
  document.head.append(mkEl("style", "", `
    .modbtn { position: absolute; z-index: 500; left: 10px; bottom: 134px; width: 44px; height: 44px; border-radius: 10px; padding: 0;
      border: 2px solid var(--ink); background: #fff; box-shadow: 0 2px 6px rgba(0,0,0,.2); display: flex; align-items: center; justify-content: center; color: var(--ink); cursor: pointer; }
    .modbtn[hidden], body.demo-on .modbtn { display: none; }
    .modbtn svg { width: 26px; height: 26px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
    .modbtn i { position: absolute; top: -8px; right: -8px; min-width: 20px; height: 20px; padding: 0 5px; border-radius: 10px; background: var(--red); color: #fff; font: 700 12px/20px Inter, sans-serif; }
    .modbtn i[hidden] { display: none; }
    @media (max-width: 899px) { body.sheet-open:not(.rt-min) .modbtn { display: none; } body.rt-min .modbtn { bottom: calc(var(--sheet-h, 90px) + 120px); } }
    .modbox { display: flex; flex-direction: column; gap: 10px; padding: 12px; border-radius: 12px; background: var(--sand); box-shadow: inset 4px 0 0 var(--ink); }
    .modbox[hidden] { display: none; }
    .modbox h3 { margin: 0; font-size: 15px; } .modbox p { margin: 0; font-size: 14px; }
    .mrow { display: flex; flex-wrap: wrap; gap: 8px; }
    .mbtn { min-height: 44px; padding: 8px 14px; border-radius: 22px; border: 1.5px solid var(--ink); background: #fff; color: var(--ink); font: 600 14px/1.2 Inter, sans-serif; cursor: pointer; }
    .mbtn.dark { background: var(--ink); color: #fff; } .mbtn.warn { border-color: var(--red); color: var(--red); } .mbtn:disabled { opacity: .45; }
    .mphs { display: flex; flex-wrap: wrap; gap: 10px; } .mphs figure { margin: 0; width: 104px; display: flex; flex-direction: column; gap: 6px; }
    .mphs img { width: 104px; height: 78px; object-fit: cover; border-radius: 8px; background: var(--line); }
    .mphs .mbtn { padding: 6px 8px; font-size: 13px; }
    .pin.modhid { background: #4B5563; }
    dialog.moddlg { width: min(560px, calc(100% - 24px)); }
    .mtabs { display: flex; gap: 6px; margin: 0 0 12px; border-bottom: 1px solid var(--line); }
    .mtabs button { min-height: 44px; padding: 0 12px; border: 0; border-bottom: 3px solid transparent; background: none; color: var(--muted); font: 600 15px Inter, sans-serif; cursor: pointer; }
    .mtabs button[aria-selected="true"] { color: var(--ink); border-color: var(--red); }
    .mlist { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 12px; }
    .mlist > li { display: flex; flex-direction: column; gap: 8px; padding: 12px; border: 1px solid var(--line); border-radius: 12px; }
    .mlist p { margin: 0; overflow-wrap: anywhere; } .mlist .sm { font-size: 13px; color: var(--muted); }
    .mlist .mimg { display: flex; gap: 8px; overflow-x: auto; } .mlist .mimg img { height: 130px; width: 150px; object-fit: cover; border-radius: 8px; flex: none; display: block; }
    .mlist .mimg figure { margin: 0; flex: none; width: 150px; display: flex; flex-direction: column; gap: 6px; }
    .phdel { width: 100%; margin-top: 6px; padding: 6px 8px; font-size: 13px; } .mphs .phdel, .mimg .phdel { margin-top: 0; }
    .mform { display: flex; flex-direction: column; gap: 12px; }
    .mform .field select, .mform .field input { height: 46px; border: 1px solid var(--input); border-radius: 10px; padding: 0 10px; background: #fff; font: 400 16px Inter, sans-serif; width: 100%; }
    .mform .field textarea { width: 100%; font: 400 16px/1.4 Inter, sans-serif; border: 1px solid var(--input); border-radius: 10px; padding: 10px; }
    .mform .cats { display: flex; flex-wrap: wrap; gap: 8px; }
    .mform .acts { display: flex; gap: 10px; } .mform .acts .btn { height: auto; min-height: 48px; padding: 6px 14px; line-height: 1.2; flex: 1; }
    .mswitch { display: flex; align-items: flex-start; gap: 10px; font-size: 15px; font-weight: 600; } .mswitch input { width: 24px; height: 24px; flex: none; accent-color: var(--green); }
    .modmove { position: absolute; z-index: 1200; left: 50%; top: 12px; transform: translateX(-50%); width: min(360px, calc(100% - 24px)); box-sizing: border-box; padding: 12px; border-radius: 12px;
      background: #fff; box-shadow: 0 4px 16px rgba(0,0,0,.3); display: flex; flex-direction: column; gap: 10px; }
    body.mod-move .leaflet-marker-pane > :not(.modmv) { pointer-events: none !important; }
    body.mod-move :is(.modbtn, .evbtn, .profbtn) { display: none; }
    .modmove p { margin: 0; font-size: 15px; }
  `));
  const box = mkEl("div", "modbox"); box.id = "modBox"; box.hidden = true;
  $("p-pin").insertBefore(box, $("p-pin").lastElementChild);     // vor „Schließen“
  const mapBtn = mkEl("button", "modbtn"); mapBtn.type = "button"; mapBtn.id = "modBtn"; mapBtn.setAttribute("aria-haspopup", "dialog");
  mapBtn.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3l7.5 3v5.5c0 4.6-3.1 7.9-7.5 9.5-4.4-1.6-7.5-4.9-7.5-9.5V6z"/><path d="m8.6 12 2.4 2.4 4.4-4.6"/></svg><i hidden></i>';
  $("profBtn").after(mapBtn);
  const dialog = (id, cls) => {
    const d = mkEl("dialog", "overlay " + cls), inner = mkEl("div", "ovl-in"), body = mkEl("div");
    const x = btn("×", "sheet-x", () => d.close());
    d.id = id; inner.append(body, x); d.append(inner); document.body.append(d);
    d.addEventListener("click", (e) => { if (e.target === d && !d.dataset.busy) d.close(); });
    d.addEventListener("cancel", (e) => { if (d.dataset.busy) e.preventDefault(); });
    return { d, body, x };
  };
  const main = dialog("dlg-mod", "moddlg"), ask = dialog("modAsk", "moddlg");

  // Fehler in einem Fenster zeigen; bei „reauth“ mit Knopf zum neuen Anmelden
  function showErr(msg, err, special) {
    const m = err && err.message;
    msg.className = "msg err";
    if (m === "reauth") {
      msg.replaceChildren(t("mdReauth") + " ", btn(t("mdReauthBtn"), "linkbtn", async () => { main.d.close(); ask.d.close(); closePanel(); await CV.signOut(); openAuth(); }));
    } else if (err && err.status === 401) { msg.textContent = ""; ask.d.close(); main.d.close(); openAuth(); }
    else msg.textContent = t((special && special[m]) || errKey(m));
  }

  // ---------- Eine Aktion: Rückfrage mit Grund, dann ausführen ----------
  const dist = (a, b) => map.distance([a.lat, a.lng], [b.lat, b.lng]);
  function run(action, r, o) {
    const args = { p_report: r.id, p_reason: o.reason };
    const edge = (extra) => CV.api("/functions/v1/moderate", { method: "POST", body: JSON.stringify({ report: r.id, reason: o.reason, ...extra }) });
    switch (action) {
      case "hide": return CV.rpc("mod_hide", { ...args, p_duplicate_of: o.dup || null });
      case "edit": return CV.rpc("mod_edit", { ...args, p_categories: o.cats, p_description: o.text || null, p_lat: o.lat, p_lng: o.lng });
      case "photo": return edge({ action: "photo", photo: o.photo });
      case "delete": return edge({ action: "delete" });
      default: return CV.rpc("mod_" + action, args);             // unhide, reset, restore, dismiss
    }
  }
  async function act(action, r, o = {}) {
    const form = mkEl("form", "mform"), msg = mkEl("p", "msg"); msg.setAttribute("role", "status");
    const h = mkEl("h2", "", t("md_" + action)); h.id = "modAskT"; ask.d.setAttribute("aria-labelledby", h.id);
    const q = mkEl("p", "", t("mdq_" + action));
    form.noValidate = true;
    form.append(h, mkEl("p", "note", catText(r) + (r.stadtteil ? " · " + r.stadtteil : "")), q);
    if (action === "delete") {
      q.textContent = "…";
      try { const c = await CV.rpc("mod_delete_preview", { p_report: r.id }); q.textContent = fill("mdq_delete", { c: c.cleanups, p: c.points, f: c.photos }); }
      catch (e) { toast(t(errKey(e.message))); return; }
    }
    if (action === "photo") { const img = mkEl("img"); img.crossOrigin = "anonymous"; img.src = CV.photoUrl(o.photo); img.alt = ""; img.style.cssText = "max-width:100%;max-height:30svh;object-fit:contain;border-radius:8px"; form.append(zoomable(img)); }
    if (action === "edit") editFields(form, r, o);
    // Grund
    const lab = mkEl("label", "field"), sel = mkEl("select");
    lab.append(mkEl("span", "", t("mdReason")), sel);
    const list = OK_FIRST.includes(action) ? ["geprueft", "test", "sonstiges"] : action === "photo" ? PHOTO_REASONS : REASONS;
    sel.append(new Option(t("mdChoose"), ""), ...list.map((x) => new Option(t("mr_" + x), x)));
    sel.value = o.reason || "";
    sel.addEventListener("change", () => { o.reason = sel.value; msg.textContent = ""; });
    form.append(lab);
    // Doppelt: welche Stelle bleibt? Nur sichtbare Stellen in der Nähe
    let dup = null;
    if (action === "hide") {
      const near = reports.filter((x) => x.id !== r.id && x.status !== "hidden" && dist(x, r) <= 150).sort((a, b) => dist(a, r) - dist(b, r)).slice(0, 8);
      const dl = mkEl("label", "field"); dup = mkEl("select"); dl.hidden = true;
      dup.append(new Option(t("mdDupNone"), ""), ...near.map((x) => new Option(Math.round(dist(x, r)) + " m · " + catText(x) + " · " + t(stKey(x)), x.id)));
      dl.append(mkEl("span", "", t("mdDup")), dup);
      sel.addEventListener("change", () => { dl.hidden = sel.value !== "doppelt" || !near.length; });
      form.append(dl);
    }
    const acts = mkEl("div", "acts"), no = btn(t("cancel"), "btn line", () => ask.d.close());
    const yes = mkEl("button", "btn red", t(action === "edit" ? "mdSave" : "md_" + action)); yes.type = "submit";
    acts.append(no, yes);
    form.append(msg, acts);
    form.addEventListener("submit", async (e) => {
      e.preventDefault();
      if (ask.d.dataset.busy) return;
      if (!sel.value) { msg.className = "msg err"; msg.textContent = t("mdNeedReason"); sel.focus(); return; }
      o.reason = sel.value;
      if (dup) o.dup = sel.value === "doppelt" ? dup.value : null;
      yes.disabled = no.disabled = ask.x.disabled = true; ask.d.dataset.busy = "1";
      msg.className = "msg"; msg.textContent = t("sending");
      let err = null;
      try { await run(action, r, o); } catch (x) { err = x; }
      yes.disabled = no.disabled = ask.x.disabled = false; delete ask.d.dataset.busy;
      if (err) { showErr(msg, err); return; }
      ask.d.close();
      await after(action, r, o);
    });
    ask.body.replaceChildren(form);
    if (!ask.d.open) ask.d.showModal();
    no.focus();
  }
  async function after(action, r, o) {
    toast(t("mdDone_" + action));
    const wasOpen = selId === r.id;
    await loadReports();
    loadStats(); loadRanking(); loadQueue();
    if (!wasOpen) return;
    // Foto einer ausgeblendeten Stelle entfernt: sie ist nicht in der Karte, das Fenster soll aber offen bleiben
    if (action === "photo" && r.status === "hidden") reports.push({ ...r, photo_path: r.photo_path === o.photo ? null : r.photo_path });
    const now = reports.find((x) => x.id === r.id);
    if (now) openPin(now); else closePanel();
  }

  // Bearbeiten: Kategorien, Text, Position (auf der Karte verschieben)
  function editFields(form, r, o) {
    if (!o.cats) Object.assign(o, { cats: [...(r.categories || [r.category])], text: r.description || "", lat: r.lat, lng: r.lng });
    const cats = mkEl("div", "cats");
    const values = [...ALL_CATS, ...(o.cats.includes("kleinmuell") ? ["kleinmuell"] : [])];
    cats.append(...values.map((c) => {
      const b = btn(t("cat_" + c), "chip", () => {
        o.cats = o.cats.includes(c) ? o.cats.filter((x) => x !== c) : [...o.cats, c];
        b.setAttribute("aria-pressed", String(o.cats.includes(c)));
      });
      b.setAttribute("aria-pressed", String(o.cats.includes(c)));
      return b;
    }));
    const lab = mkEl("label", "field"), ta = mkEl("textarea"); ta.maxLength = 500; ta.rows = 3; ta.value = o.text;
    ta.addEventListener("input", () => { o.text = ta.value.trim(); });
    lab.append(mkEl("span", "", t("descL")), ta);
    const pos = mkEl("div", "mrow");
    pos.append(btn(t("mdMove"), "mbtn", () => movePin(r, o)));
    if (o.lat !== r.lat || o.lng !== r.lng) pos.append(mkEl("p", "note", "✓ " + t("mdMoved")));
    form.append(cats, lab, pos);
  }
  function movePin(r, o) {
    ask.d.close(); main.d.close(); closePanel();
    map.setView([o.lat, o.lng], Math.max(map.getZoom(), 18), { animate: false });
    const m = L.marker([o.lat, o.lng], { draggable: true, autoPan: true, zIndexOffset: 5000,
      icon: L.divIcon({ className: "modmv", html: '<span class="draft"></span>', iconSize: [26, 26], iconAnchor: [13, 13] }) }).addTo(map);
    moving = true; document.body.classList.add("mod-move");   // Kartenklick meldet währenddessen nicht
    const bar = mkEl("div", "modmove"), row = mkEl("div", "mrow");
    const end = (ok) => {
      const ll = m.getLatLng();
      map.removeLayer(m); bar.remove();
      moving = false; document.body.classList.remove("mod-move");
      if (ok) { o.lat = Math.round(ll.lat * 1e6) / 1e6; o.lng = Math.round(ll.lng * 1e6) / 1e6; }
      openPin(r); act("edit", r, o);
    };
    const yes = btn(t("mdMoveOk"), "mbtn dark", () => end(true));
    row.append(yes, btn(t("cancel"), "mbtn", () => end(false)));
    bar.append(mkEl("p", "", t("mdMoveHint")), row);
    L.DomEvent.disableClickPropagation(bar);
    document.querySelector(".mapwrap").append(bar);
    yes.focus();
  }

  // ---------- Bereich „Moderation“ im Fenster einer Stelle ----------
  let pinReq = 0;
  async function pinBox(r) {
    const n = ++pinReq;
    pinInfo = null; pinPhotos();
    if (!role || r.demo) { box.hidden = true; return; }
    if (box.dataset.rid !== r.id) { box.hidden = true; box.dataset.rid = r.id; }
    let i;
    try { i = await CV.rpc("mod_info", { p_report: r.id }); }
    catch (e) { if (n === pinReq) { box.hidden = true; if (e.message === "forbidden") setRole(null); } return; }
    if (n !== pinReq || selId !== r.id) return;
    if (!i) { box.hidden = true; return; }
    const h = mkEl("h3", "", t("mdT"));
    if (i.own) { box.replaceChildren(h, mkEl("p", "", t("mdOwn"))); box.hidden = false; return; }
    const row = mkEl("div", "mrow"), add = (a, cls = "") => row.append(btn(t("md_" + a), "mbtn " + cls, () => act(a, r)));
    if (i.status === "hidden") { $("pinBadge").textContent = t("st_hidden"); $("pinBadge").style.background = LOOK.hidden.color; $("pinBadge").classList.remove("bdanger"); }
    if (i.status === "hidden") add("unhide", "dark"); else add("hide", "dark");
    add("edit");
    if (i.status === "cleaned" || i.status === "depot") add("reset");
    if (i.demoted && (i.status === "open" || i.status === "marked")) add("restore");
    const hints = i.status === "cleaned" ? i.disputes : i.status === "open" || i.status === "marked" ? i.fakes : 0;
    if (hints) row.append(btn(t("md_dismiss") + " (" + hints + ")", "mbtn", () => act("dismiss", r)));
    box.replaceChildren(h, row, mkEl("div", "mphs"));
    if (role === "admin") { const last = mkEl("div", "mrow"); last.append(btn(t("md_delete") + " …", "mbtn warn", () => act("delete", r))); box.append(last); }
    box.hidden = false;
    pinInfo = { r, photos: i.photos };
    pinPhotos();
  }
  // Knopf „Foto entfernen“ direkt an jedem Foto im Fenster. Fotos, die oben nicht zu sehen sind (ausgeblendete Stelle,
  // laufende „nicht sauber“-Hinweise), stehen im Bereich „Moderation“. Läuft nach mod_info und nach renderPinPhotos.
  let pinInfo = null;
  const delBtn = (r, p) => btn(t("md_photo"), "mbtn warn phdel", () => act("photo", r, { photo: p }));
  function pinPhotos() {
    const pin = $("p-pin"), extra = box.querySelector(".mphs");
    pin.querySelectorAll(".phdel").forEach((b) => b.remove());
    if (extra) extra.replaceChildren();
    if (!role || !extra || !pinInfo || selId !== pinInfo.r.id || box.hidden) return;
    const left = new Set(pinInfo.photos);
    pin.querySelectorAll("figure[data-photo]").forEach((f) => {
      const p = f.dataset.photo;
      if (pinInfo.photos.includes(p)) { f.append(delBtn(pinInfo.r, p)); left.delete(p); }
    });
    extra.append(...[...left].map((p) => photoDel(pinInfo.r, p)));
  }
  function photoDel(r, p) {
    const f = mkEl("figure"), img = mkEl("img"); img.crossOrigin = "anonymous"; img.src = CV.photoUrl(p); img.alt = ""; img.loading = "lazy";
    f.append(zoomable(img), delBtn(r, p));
    return f;
  }

  // ---------- Prüfliste, Protokoll, Team ----------
  let tab = "queue", queue = [];
  function setCount() {
    const b = mapBtn.querySelector("i"), n = queue.filter((q) => q.art !== "hidden" && !q.own).length;
    b.textContent = n; b.hidden = !n;
    mapBtn.setAttribute("aria-label", t("mdBtn") + (n ? " (" + n + ")" : "")); mapBtn.title = t("mdBtn");
  }
  async function loadQueue() {
    try { queue = await CV.rpc("mod_queue"); } catch (e) { if (e.message === "forbidden") setRole(null); return; }
    setCount();
    if (main.d.open && tab === "queue") renderQueue();
  }
  // Ausgeblendete Stellen sind nicht in der Karte: für diesen Seitenaufruf dazulegen, bis neu geladen wird
  function goto(q) {
    main.d.close();
    let r = reports.find((x) => x.id === q.id);
    if (!r) { r = { ...q }; reports.push(r); }
    map.setView([r.lat, r.lng], Math.max(map.getZoom(), 17), { animate: false });
    openPin(r);
  }
  function content() { return main.body.querySelector("[role=tabpanel]"); }
  function renderQueue() {
    const ul = mkEl("ul", "mlist");
    ul.append(...queue.map((q) => {
      const li = mkEl("li"), head = mkEl("p"), row = mkEl("div", "mrow");
      head.append(mkEl("strong", "", t("ma_" + q.art) + (q.art === "hidden" ? " · " + t(q.reason ? "mr_" + q.reason : "maCommunity") : " (" + q.hinweise + ")")));
      li.append(head, mkEl("p", "", catText(q) + (q.stadtteil ? " · " + q.stadtteil : "")));
      if (q.photos.length) {
        const im = mkEl("div", "mimg");
        im.append(...q.photos.map((p) => {
          if (!q.own) return photoDel(q, p);
          const a = mkEl("img"); a.crossOrigin = "anonymous"; a.src = CV.photoUrl(p); a.alt = ""; a.loading = "lazy"; return zoomable(a);
        }));
        li.append(im);
      }
      if (q.description) li.append(mkEl("p", "", q.description));
      for (const x of q.notes || []) li.append(mkEl("p", "", "„" + x + "“"));
      li.append(mkEl("p", "sm", stamp(q.seit)));
      if (q.own) li.append(mkEl("p", "sm", t("mdOwn")));
      else if (q.art === "dispute") row.append(btn(t("md_reset"), "mbtn dark", () => act("reset", q)), btn(t("mdClean"), "mbtn", () => act("dismiss", q, { reason: "geprueft" })));
      else if (q.art === "fake") row.append(btn(t("md_hide"), "mbtn dark", () => act("hide", q, { reason: "fake" })), btn(t("mdNoFake"), "mbtn", () => act("dismiss", q, { reason: "geprueft" })));
      else row.append(btn(t("md_unhide"), "mbtn dark", () => act("unhide", q)));
      row.append(btn(t("mdShow"), "mbtn", () => goto(q)));
      li.append(row);
      return li;
    }));
    content().replaceChildren(queue.length ? ul : mkEl("p", "", t("mdEmpty")));
  }

  const val = (k, v) => (k === "status" ? t("st_" + v) : k === "categories" ? (v || []).map((c) => t("cat_" + c)).join(", ") : k === "foto" ? v.join(", ") : v === null ? "–" : String(v));
  // Vorher → nachher, nur was sich geändert hat
  function diff(l) {
    const b = l.before || {}, a = l.after || {}, out = [];
    for (const k of new Set([...Object.keys(b), ...Object.keys(a)])) {
      if (["lng", "duplicate_of", "community_reset_enabled", "hinweise"].includes(k) || JSON.stringify(b[k]) === JSON.stringify(a[k])) continue;
      if (k === "lat") out.push((b.lat + ", " + b.lng) + " → " + (a.lat + ", " + a.lng));
      else out.push((k in b ? val(k, b[k]) : "") + (k in b && k in a ? " → " : "") + (k in a ? val(k, a[k]) : ""));
    }
    if ("lng" in b && b.lat === a.lat && b.lng !== a.lng) out.push(b.lat + ", " + b.lng + " → " + a.lat + ", " + a.lng);
    return out;
  }
  async function renderLog() {
    const p = content(), ul = mkEl("ul", "mlist"), more = btn(t("mdMore"), "mbtn", () => next());
    let last = null;
    p.replaceChildren(ul, more);
    const next = async () => {
      more.disabled = true;
      let rows;
      try { rows = await CV.rpc("mod_log", { p_before: last }); }
      catch (e) { if (ul.isConnected) { const m = mkEl("p", "msg err"); showErr(m, e); p.replaceChildren(m); } return; }
      more.disabled = false; more.hidden = rows.length < 50;
      if (rows.length) last = rows[rows.length - 1].id;
      ul.append(...rows.map((l) => {
        const li = mkEl("li"), h = mkEl("p");
        h.append(mkEl("strong", "", t("md_" + l.action)), (l.reason ? " · " + t("mr_" + l.reason) : "") + (l.target ? " · " + l.target : "") + (l.undone ? " · " + t("mdUndone") : ""));
        li.append(h, ...diff(l).map((x) => mkEl("p", "", x)), mkEl("p", "sm", stamp(l.created_at) + " · " + (l.actor || t("mdNobody"))));
        const r = reports.find((x) => x.id === l.report_id) || queue.find((x) => x.id === l.report_id);
        if (r) { const row = mkEl("div", "mrow"); row.append(btn(t("mdShow"), "mbtn", () => goto(r))); li.append(row); }
        return li;
      }));
      if (!ul.childElementCount) p.replaceChildren(mkEl("p", "", t("mdLogEmpty")));
    };
    await next();
  }

  async function renderTeam() {
    const p = content();
    let s;
    try { s = await CV.rpc("staff_list"); } catch (e) { const m = mkEl("p", "msg err"); showErr(m, e); p.replaceChildren(m); return; }
    const msg = mkEl("p", "msg"); msg.setAttribute("role", "status");
    const ok = async (k) => { await renderTeam(); toast(t(k)); };
    const ul = mkEl("ul", "mlist");
    ul.append(...(s.staff || []).map((x) => {
      const li = mkEl("li"), h = mkEl("p"); h.append(mkEl("strong", "", x.name || "–"), " · " + t("mdRole_" + x.role));
      li.append(h);
      if (x.role === "admin") return li;
      li.append(mkEl("p", "sm", fill("mdActions", { n: x.actions, u: x.undone, p: x.actions ? Math.round(x.undone / x.actions * 100) : 0 })));
      const row = mkEl("div", "mrow");
      row.append(btn(t("mdRemove"), "mbtn warn", async () => {
        if (!confirm(fill("mdRemoveQ", { name: x.name || "–" }))) return;
        try { await CV.rpc("staff_remove", { p_user: x.user_id }); await ok("mdRemoved"); } catch (e) { showErr(msg, e); }
      }));
      li.append(row);
      return li;
    }));
    // Ernennen: über die E-Mail-Adresse suchen, Name und Anmeldedatum zeigen, dann bestätigen
    const form = mkEl("form", "mform"), lab = mkEl("label", "field"), inp = mkEl("input"), res = mkEl("div", "mform");
    inp.type = "email"; inp.autocomplete = "off"; inp.required = true;
    lab.append(mkEl("span", "", t("mdMail")), inp);
    const go = mkEl("button", "mbtn dark", t("mdFind")); go.type = "submit"; go.style.alignSelf = "flex-start";
    form.append(mkEl("h3", "", t("mdAddT")), lab, go, res, msg);
    form.addEventListener("submit", async (e) => {
      e.preventDefault(); res.replaceChildren(); msg.textContent = "";
      if (!inp.value.trim()) return;
      try {
        const u = await CV.rpc("staff_find", { p_email: inp.value.trim() });
        if (u.role) { showErr(msg, { message: "already" }); return; }
        res.append(mkEl("p", "", fill("mdFound", { name: u.name, d: fmtDate(u.since) })), btn(t("mdAdd"), "mbtn dark", async () => {
          try { await CV.rpc("staff_add", { p_user: u.user_id }); await ok("mdAdded"); } catch (x) { showErr(msg, x); }
        }));
      } catch (x) { showErr(msg, x, { not_found: "me_nouser" }); }
    });
    // Schalter: Community-Zurücksetzen
    const sw = mkEl("label", "mswitch"), cb = mkEl("input"); cb.type = "checkbox"; cb.checked = s.community_reset_enabled;
    sw.append(cb, mkEl("span", "", t("mdSwitch")));
    const info = mkEl("p", "sm winfo", t("mdSwitchI")); info.id = "mdSwI"; info.hidden = true;
    const ib = mkEl("button", "ibtn", "i"); ib.type = "button"; ib.setAttribute("aria-expanded", "false"); ib.setAttribute("aria-controls", info.id); ib.setAttribute("aria-label", t("moreInfo"));
    const swRow = mkEl("div", "mrow"); swRow.style.cssText = "margin:16px 0;flex-wrap:nowrap;align-items:flex-start"; swRow.append(sw, ib);
    cb.addEventListener("change", async () => {
      cb.disabled = true;
      try { await CV.rpc("admin_set_community_reset", { p_on: cb.checked }); toast(t("mdDone_edit")); } catch (e) { cb.checked = !cb.checked; showErr(msg, e); }
      cb.disabled = false;
    });
    // Verwaiste Fotos und unbestätigte Konten: Haben die Nachtläufe geklappt? (Migration 20261218_23)
    const cl = s.cleanup ? mkEl("p", s.cleanup.ok ? "sm" : "msg err", fill(s.cleanup.ok ? "mdCleanOk" : "mdCleanBad", { d: s.cleanup.last_ok ? fmtDate(s.cleanup.last_ok) : "–" })) : "";
    p.replaceChildren(ul, swRow, info, form);
    if (cl) p[s.cleanup.ok ? "append" : "prepend"](cl);   // Warnung nach oben
    wireIbtn(ib);
  }

  function renderMain() {
    const h = mkEl("h2", "", t("mdT")); h.id = "modT"; main.d.setAttribute("aria-labelledby", h.id);
    const tabs = mkEl("div", "mtabs"); tabs.setAttribute("role", "tablist");
    const names = role === "admin" ? ["queue", "log", "team"] : ["queue", "log"];
    if (!names.includes(tab)) tab = "queue";
    tabs.append(...names.map((n) => {
      const b = btn(t({ queue: "mdQueue", log: "mdLog", team: "mdTeam" }[n]), "", () => { tab = n; renderMain(); });
      b.setAttribute("role", "tab"); b.setAttribute("aria-selected", String(n === tab));
      return b;
    }));
    const p = mkEl("div"); p.setAttribute("role", "tabpanel");
    main.body.replaceChildren(h, tabs, p);
    for (const d of [main, ask]) d.x.setAttribute("aria-label", t("close"));
    if (tab === "queue") { renderQueue(); loadQueue(); } else if (tab === "log") renderLog(); else renderTeam();
  }
  mapBtn.addEventListener("click", () => { tab = "queue"; closeWelcome(false); renderMain(); if (!main.d.open) main.d.showModal(); });

  // ---------- Schnittstelle zu index.html ----------
  function setRole(r) {
    role = r;
    mapBtn.hidden = !r;
    if (!r) { queue = []; box.hidden = true; pinPhotos(); if (main.d.open) main.d.close(); if (ask.d.open) ask.d.close(); 
      const gone = reports.find((x) => x.id === selId && x.status === "hidden");
      reports = reports.filter((x) => x.status !== "hidden");
      if (gone) closePanel(); else draw();
      return;
    }
    setCount(); loadQueue();
    const sel = selId !== null && reports.find((x) => x.id === selId);
    if (sel) pinBox(sel);
  }
  modUi = { setRole, pin: pinBox, photos: pinPhotos, lang: () => { setCount(); if (main.d.open) renderMain(); }, get moving() { return moving; } };
})();
