// Telt de uitvoer van tempo_flow.gd op: node tempo_report.js bestand...   (per bestand en samen)
const fs = require("fs");
const med = a => { a = [...a].sort((x, y) => x - y); return a.length ? a[a.length >> 1] : NaN; };
const avg = a => a.length ? a.reduce((x, y) => x + y, 0) / a.length : NaN;
const f = a => a.length ? `gem ${avg(a).toFixed(1)}  med ${med(a).toFixed(1)}  max ${Math.max(...a).toFixed(1)}  (n=${a.length})` : "-";
function read(file) {
  const ev = fs.readFileSync(file, "utf8").split("\n").filter(Boolean).map(l => { const m = l.match(/^T (\d+) (\S+) (.*)$/); return m && { t: m[1] / 1000, k: m[2], d: JSON.parse(m[3]) }; }).filter(Boolean);
  const o = { gap: { showdown: [], gepast_mee: [], gepast_weg: [], moment: [] }, duur: [], klein: [], groot: [], denk: {}, allin: [], sprong: 0, groteSprong: 0, verhuist: 0, min: 0, lijst: [], nahand: [] };
  let h = null, turn = null, ended = null;
  for (const e of ev) {
    if (e.k == "hand") {
      if (h && ended) {
        const g = e.t - ended.t;
        const kind = h.moment ? "moment" : ended.d.showdown ? "showdown" : ended.d.weg ? "gepast_weg" : "gepast_mee";
        o.gap[kind].push(g);
        if (h.runout && h.lastAllin) { const tot = e.t - h.lastAllin; (h.pot / h.bb < 20 ? o.klein : o.groot).push(tot); o.lijst.push(`runout pot ${(h.pot / h.bb).toFixed(0)}bb: all-in -> volgende hand ${tot.toFixed(1)} s (uitslag na ${(ended.t - h.lastAllin).toFixed(1)}, daarna ${g.toFixed(1)}${h.moment ? ", moment" : ""})`); }
      }
      h = { t: e.t, bb: e.d.bb, pot: 0, open: false, runout: false, lastAllin: 0, moment: false }; ended = null; h.first = true;
    } else if (!h) continue;
    else if (e.k == "beurt") { if (h.first) { o.nahand.push(e.t - h.t); h.first = false; } turn = e; }
    else if (e.k == "doet") {
      h.pot = e.d.pot;
      if (turn && turn.d.s == e.d.s && !turn.d.ik && !e.d.a.startsWith("post")) {
        const dt = e.t - turn.t, bb = e.d.n / h.bb, allin = e.d.a == "allin" || (e.d.n > 0 && e.d.over == 0);
        const k = allin ? (bb < 10 ? "all-in <10bb" : "all-in groot") : e.d.a == "call" ? (bb <= 4 ? "call <=4bb" : "call groter") : e.d.a;
        (o.denk[k] = o.denk[k] || []).push(dt);
      }
      if (e.d.a == "allin" || (e.d.n > 0 && e.d.over == 0)) { if (!h.lastAllin) h.lastAllin = e.t; }
      turn = null;
    } else if (e.k == "open") h.open = true;
    else if (e.k == "bord") { if (h.open) h.runout = true; }
    else if (e.k == "uitslag") { ended = e; o.duur.push(e.t - h.t); }
    else if (e.k == "moment" && e.d.is) h.moment = true;
    else if (e.k == "sprong") { o.sprong++; if (e.d.px > 40) o.groteSprong++; }
    else if (e.k == "verhuist") o.verhuist++;
  }
  o.min = (ev[ev.length - 1].t - ev[0].t) / 60; o.klaar = ev[ev.length - 1].k;
  return o;
}
const all = process.argv.slice(2).map(p => [p, read(p)]);
const sum = (a, b) => { for (const k in b) if (Array.isArray(b[k])) a[k] = (a[k] || []).concat(b[k]); else if (typeof b[k] == "object") a[k] = sum(a[k] || {}, b[k]); else if (typeof b[k] == "number") a[k] = (a[k] || 0) + b[k]; return a; };
const show = (name, o) => {
  console.log(`== ${name}  ${o.min.toFixed(1)} min  ${o.klaar || ""}`);
  for (const k in o.gap) console.log(`  uitslag -> volgende hand, ${k}: ${f(o.gap[k])}`);
  console.log(`  uitslag -> volgende hand, alle: ${f([].concat(...Object.values(o.gap)))}`);
  console.log(`  begin hand -> eerste beurt: ${f(o.nahand)}\n  handduur tot de uitslag: ${f(o.duur)}`);
  console.log(`  kleine runout (<20bb): ${f(o.klein)}\n  grote runout: ${f(o.groot)}`);
  for (const k of Object.keys(o.denk).sort()) console.log(`  bot ${k}: ${f(o.denk[k])}`);
  console.log(`  plaatjes: ${o.sprong} sprongen >12 px (${o.groteSprong} >40 px), ${o.verhuist} verhuizingen; per min ${(o.sprong / o.min).toFixed(1)} / ${(o.verhuist / o.min).toFixed(1)}`);
  for (const l of o.lijst) console.log("    " + l);
};
for (const [p, o] of all) show(p, o);
if (all.length > 1) show("SAMEN", all.reduce((a, [, o]) => sum(a, o), {}));
