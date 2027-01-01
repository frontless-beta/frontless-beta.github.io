/* FRONTLESS: Räume zum Zusammenfahren.
 * Der Server merkt sich nur, wer gerade im Raum ist, und reicht Nachrichten weiter. Kein Chat, keine Konten, nichts wird auf Dauer gespeichert.
 * Erstes Zeichen einer Nachricht = Art. Vom Server kommt dahinter immer die Nummer des Absenders (ein Zeichen).
 *  i{json}  meine Daten (Name, Fahrzeug, Kleidung), werden für Nachzügler aufgehoben
 *  r{json}  Daten des Raums (Map, Start), nur vom Gastgeber, werden aufgehoben
 *  d<nr>…   nur an einen Mitspieler
 *  k<nr>    Gastgeber wirft jemanden raus
 *  p<zahl>  Uhr abgleichen: zurück kommt p<zahl>,<Serverzeit>
 *  sonst    an alle anderen
 * Vom Server: w{json} Willkommen | l<nr> ist weg | h<nr> neuer Gastgeber | x<grund> Verbindung wird beendet */
import { DurableObject } from "cloudflare:workers";

const MAX = 8, GROSS = 4096, STILL = 25000, LEER = 15 * 60000, NR = "0123456789", ABC = "BCDFGHJKLMNPQRSTVWXZ23456789";
const CODE = /^[BCDFGHJKLMNPQRSTVWXZ2-9]{5}$/;
const darf = o => !o || o === "null" || o === "file://" || /^https:\/\/frontless-beta\.github\.io$/.test(o) || /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(o);
const kopf = o => ({ "access-control-allow-origin": o && darf(o) ? o : "https://frontless-beta.github.io", "cache-control": "no-store", "vary": "origin" });

export default {
  async fetch(q, env) {
    const u = new URL(q.url), o = q.headers.get("origin"), H = kopf(o);
    if (!darf(o)) return new Response("nein", { status: 403 });
    if (u.pathname === "/neu") {
      const z = crypto.getRandomValues(new Uint8Array(5));
      return Response.json({ code: [...z].map(b => ABC[b % ABC.length]).join("") }, { headers: H });
    }
    const m = u.pathname.match(/^\/r\/([^/]+)$/);
    if (m) {
      const c = m[1].toUpperCase();
      if (!CODE.test(c)) return new Response("code", { status: 400, headers: H });
      return env.MY_DURABLE_OBJECT.get(env.MY_DURABLE_OBJECT.idFromName(c)).fetch(q);
    }
    return new Response("FRONTLESS 1", { headers: H });
  }
};

export class MyDurableObject extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.z = new Map(); // Verbindung -> {t: zuletzt gehört, n: Guthaben, b: böse}
    this.pr = 0;
  }
  // Nur Verbindungen, die wirklich dabei sind
  alle() { const L = []; for (const w of this.ctx.getWebSockets()) { const a = w.deserializeAttachment(); if (a && !a.weg && w.readyState === 1) L.push([w, a]); } return L.sort((a, b) => a[1].seit - b[1].seit); }
  send(w, s) { try { w.send(s); } catch (_) {} }
  rest(s, ohne) { for (const [w] of this.alle()) if (w !== ohne) this.send(w, s); }
  chef(L, R) { const e = L.find(q => q[1].k === R.k) || L[0]; return e ? e[1].nr : ""; }

  async fetch(q) {
    const u = new URL(q.url), P = u.searchParams, R = (await this.ctx.storage.get("raum")) || null, da = this.alle();
    const lebt = R && (da.length || Date.now() - (R.leer || R.t) < LEER);
    if (q.headers.get("upgrade") !== "websocket") return Response.json({ n: lebt ? da.length : -1, v: lebt ? R.v : "" }, { headers: kopf(q.headers.get("origin")) });
    const [ich, du] = Object.values(new WebSocketPair()), k = (P.get("k") || "").replace(/[^0-9a-z]/gi, "").slice(0, 24), v = (P.get("v") || "").slice(0, 12), neu = P.get("neu") === "1";
    const nein = g => { du.accept(); this.send(du, "x" + g); du.close(4000, g); return new Response(null, { status: 101, webSocket: ich }); };
    if (k.length < 8) return nein("code");
    let r = R;
    if (neu) { if (lebt && R.k !== k) return nein("belegt"); if (!lebt) r = { t: Date.now(), k, v, r: "{}", leer: 0 }; }
    else if (!lebt) return nein("leer");
    if (r.v !== v) return nein("version" + r.v);
    if (r.sperre && r.sperre.includes(k)) return nein("raus");
    // Wiedergekommen: die alte Verbindung wird ersetzt, die Nummer bleibt
    let nr = "", seit = Date.now(), i = "";
    for (const [w, a] of da) if (a.k === k) { nr = a.nr; seit = a.seit; i = a.i; a.weg = 1; w.serializeAttachment(a); try { w.close(4001, "ersetzt"); } catch (_) {} }
    const L = da.filter(e => e[1].k !== k);
    if (!nr) { if (L.length >= MAX) return nein("voll"); nr = [...NR].find(c => !L.some(e => e[1].nr === c)); }
    r.leer = 0; await this.ctx.storage.put("raum", r); await this.ctx.storage.deleteAlarm();
    this.ctx.acceptWebSocket(du); du.serializeAttachment({ nr, k, seit, i }); this.z.set(du, { t: Date.now(), n: 80, b: 0 });
    const A = this.alle();
    this.send(du, "w" + JSON.stringify({ nr, chef: this.chef(A, r), max: MAX, t: Date.now(), r: r.r, p: L.map(e => [e[1].nr, e[1].i]) }));
    this.rest("h" + this.chef(A, r), du);
    return new Response(null, { status: 101, webSocket: ich });
  }

  async webSocketMessage(w, m) {
    const a = w.deserializeAttachment(); if (!a || a.weg) return;
    const t = Date.now(); let z = this.z.get(w); if (!z) this.z.set(w, z = { t, n: 80, b: 0 });
    z.n = Math.min(80, z.n + (t - z.t) * .04); z.t = t;
    if (--z.n < 0) { z.n = 0; if (++z.b > 400) this.raus(w, a, "zuviel"); return; }
    if (typeof m !== "string" || !m.length || m.length > GROSS) return;
    if (t - this.pr > 5000) { this.pr = t; for (const [x, b] of this.alle()) { const y = this.z.get(x); if (!y) this.z.set(x, { t, n: 80, b: 0 }); else if (t - y.t > STILL) this.raus(x, b, "still"); } }
    const c = m[0];
    if (c === "p") { this.send(w, m.slice(0, 20) + "," + t); return; }
    if (c === "i") { const s = m.slice(1); if (s.length > 1500) return; a.i = s; w.serializeAttachment(a); this.rest("i" + a.nr + s, w); return; }
    if (c === "r" || c === "k") {
      const R = await this.ctx.storage.get("raum"), L = this.alle(); if (!R || this.chef(L, R) !== a.nr) return;
      if (c === "r") { R.r = m.slice(1); await this.ctx.storage.put("raum", R); this.rest("r" + a.nr + R.r, w); return; }
      const e = L.find(e => e[1].nr === m[1]); if (!e || e[0] === w) return;
      R.sperre = [...(R.sperre || []), e[1].k].slice(-20); await this.ctx.storage.put("raum", R); this.raus(e[0], e[1], "raus"); return;
    }
    if (c === "d") { const e = this.alle().find(e => e[1].nr === m[1]); if (e) this.send(e[0], "d" + a.nr + m.slice(2)); return; }
    if ("wlhx".includes(c)) return;
    this.rest(c + a.nr + m.slice(1), w);
  }
  raus(w, a, g) { this.send(w, "x" + g); try { w.close(4000, g); } catch (_) {} this.weg(w, a); }
  weg(w, a) {
    if (a.weg) return; a.weg = 1; try { w.serializeAttachment(a); } catch (_) {} this.z.delete(w);
    this.rest("l" + a.nr, w);
    this.ctx.waitUntil((async () => {
      const R = await this.ctx.storage.get("raum"), L = this.alle(); if (!R) return;
      if (L.length) { const h = "h" + this.chef(L, R); for (const [x] of L) this.send(x, h); return; }
      R.leer = Date.now(); await this.ctx.storage.put("raum", R); await this.ctx.storage.setAlarm(Date.now() + LEER + 5000);
    })());
  }
  async webSocketClose(w, c, g) { const a = w.deserializeAttachment(); if (a) this.weg(w, a); try { w.close(1000, ""); } catch (_) {} }
  async webSocketError(w) { const a = w.deserializeAttachment(); if (a) this.weg(w, a); }
  async alarm() { if (!this.alle().length) await this.ctx.storage.deleteAll(); }
}
