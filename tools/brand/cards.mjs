// Tekent de 52 voorkanten van het kaartspel bij "Laurel Royale" (eigen ontwerp) en rendert ze naar de kaartatlas:
//   node tools/brand/cards.mjs                      -> assets/brand/card_faces.png (13 x 4 cellen van 320 x 448)
//   node tools/brand/cards.mjs --sheet f.png [1.5]  -> controlevel van de twaalf plaatjes, vergroot
// Rijen: klaveren, ruiten, harten, schoppen. Kolommen: 2 ... 10, J, Q, K, A (= CardArt.cell_for).
// Alles is SVG uit deze code (figuren: court_figures.mjs); headless Edge rendert het met het lettertype van het spel.
import { writeFileSync, mkdtempSync, rmSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { tmpdir } from "node:os";
import { join, dirname, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { PAPER, GOLD, LGOLD, DGOLD, GREEN, LGREEN, SPADE, col, pip, leaf } from "./card_shapes.mjs";
import { court } from "./court_figures.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(here, "../..");
const EDGE = process.env.EDGE ?? "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe";
const W = 320, H = 448, M = W / 2, C = H / 2;

// hoekindex: alleen het cijfer of de letter. Het aantal tekens op een kaart is precies de waarde (aas: een); alleen bij
// boer, vrouw en heer staat het teken een keer per hoek onder de letter, want daar is het nergens anders te zien.
function index(s, label) {
	const c = col(s);
	// [breedte, hoogte, onderkant]: J en Q hebben een staart onder de regel en worden daarom lager en hoger gezet
	const [sx, sy, y] = { 10: [0.57, 1, 102], J: [0.96, 0.79, 84], Q: [0.67, 0.86, 92], K: [0.7, 1, 102], A: [0.71, 1, 102] }[label] ?? [0.92, 1, 102];
	const t = `<text transform="translate(${label === "J" ? 44 : "QKA".includes(label) ? 42 : 39},${y}) scale(${sx},${sy})" text-anchor="middle" font-size="126"${label === "10" ? ' letter-spacing="-7"' : ""}>${label}</text>`;
	const g = `<g fill="${c}" stroke="${c}" stroke-width="5" stroke-linejoin="round" class="ix">${t}</g>${"JQK".includes(label) ? pip(s, 42, 143, 56) : ""}`;
	return g + `<g transform="rotate(180 ${M} ${C})">${g}</g>`;
}

// 2 t/m 10: klassieke plaatsing in drie kolommen tussen de indexen
// en zo groot als past: de kleur moet van de tekens zelf te lezen zijn, ook vanuit de stoel
const L = 117, R = 203, T = 72, B = H - 72, D = (B - T) / 3;
const LAY = {
	2: [[M, 92], [M, H - 92]], 3: [[M, 82], [M, C], [M, H - 82]],
	4: [[L, T], [R, T], [L, B], [R, B]], 5: [[L, T], [R, T], [M, C], [L, B], [R, B]],
	6: [[L, T], [R, T], [L, C], [R, C], [L, B], [R, B]],
	7: [[L, T], [R, T], [M, (T + C) / 2], [L, C], [R, C], [L, B], [R, B]],
	8: [[L, T], [R, T], [M, (T + C) / 2], [L, C], [R, C], [M, (B + C) / 2], [L, B], [R, B]],
	9: [[L, T], [R, T], [L, T + D], [R, T + D], [M, C], [L, B - D], [R, B - D], [L, B], [R, B]],
	10: [[L, T], [R, T], [M, T + D / 2], [L, T + D], [R, T + D], [L, B - D], [R, B - D], [M, B - D / 2], [L, B], [R, B]],
};
const SIZE = { 2: 104, 3: 98, 4: 62, 5: 62, 6: 62, 7: 60, 8: 60, 9: 54, 10: 51 };
const pips = (s, n) => LAY[n].map(([x, y]) => pip(s, x, y, SIZE[n], y > C + 1 ? 180 : 0)).join("");

// aas: lauwerkrans om een enkel groot teken; de schoppenaas heeft een kroontje erin
function ace(s) {
	let o = "";
	const rx = 92, ry = 112;
	for (const m of [-1, 1]) {
		const pts = Array.from({ length: 31 }, (_, i) => { const t = i * 0.09; return `${(M + m * Math.sin(t) * rx).toFixed(1)},${(C + Math.cos(t) * ry).toFixed(1)}`; });
		o += `<polyline points="${pts.join(" ")}" fill="none" stroke="${DGOLD}" stroke-width="2.4"/>`;
		for (let i = 0; i < 11; i++) {
			const t = 0.12 + i * 0.245;          // 0 = onder, loopt omhoog
			const x = M + m * Math.sin(t) * rx, y = C + Math.cos(t) * ry;
			const dir = (Math.atan2(-Math.sin(t) * ry, m * Math.cos(t) * rx) * 180) / Math.PI;
			o += leaf(x, y, dir - 36 * m, 19, GOLD) + leaf(x, y, dir + 36 * m, 17, i % 2 ? LGREEN : GREEN);
		}
	}
	o += `<circle cx="${M}" cy="${C + ry}" r="5" fill="${GOLD}" stroke="${DGOLD}"/>` + pip(s, M, C - 2, 136);
	if (s === SPADE)
		o += `<path transform="translate(${M},${C + 5})" d="M-13,9 L-16,-8 L-6,0 L0,-13 L6,0 L16,-8 L13,9Z" fill="${LGOLD}" stroke="${DGOLD}"/>`;
	return o;
}

function card(s, r) {
	const label = r <= 10 ? String(r) : "JQKA"[r - 11];
	const mid = r <= 10 ? pips(s, r) : r === 14 ? ace(s) : `<g transform="translate(${M},${C})">${court(s, label)}</g>`;
	return `<rect width="${W}" height="${H}" fill="${PAPER}"/><rect x="6" y="6" width="${W - 12}" height="${H - 12}" rx="20" fill="none" stroke="${GOLD}" stroke-opacity="0.35" stroke-width="1.6"/>${mid}${index(s, label)}`;
}

const DEFS = `<defs><clipPath id="half"><path d="M-80,-191 L80,-191 L80,-31 L-80,31Z"/></clipPath><clipPath id="frame"><rect x="-79" y="-190" width="158" height="380"/></clipPath></defs>`;

function render(cells, cols, rows, scale, out) {
	const w = Math.round(cols * W * scale), h = Math.round(rows * H * scale);
	const body = cells.map(([s, r], i) => `<svg x="${(i % cols) * W}" y="${Math.floor(i / cols) * H}" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${card(s, r)}</svg>`).join("");
	const font = pathToFileURL(join(ROOT, "assets/fonts/CormorantGaramond-VF.ttf")).href;
	const css = `@font-face{font-family:VT;src:url("${font}");font-weight:300 700}html,body{margin:0;background:${PAPER}}svg{display:block}.ix text{font-family:VT;font-weight:700;font-feature-settings:"lnum" 1}`;
	const dir = mkdtempSync(join(tmpdir(), "vt-cards-"));
	try {
		writeFileSync(join(dir, "a.html"), `<!doctype html><meta charset="utf-8"><style>${css}</style><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${cols * W} ${rows * H}" width="${w}" height="${h}">${DEFS}${body}</svg>`);
		execFileSync(EDGE, ["--headless=new", "--disable-gpu", "--no-first-run", "--hide-scrollbars", "--allow-file-access-from-files", `--user-data-dir=${join(dir, "p")}`,
			"--force-device-scale-factor=1", `--window-size=${w},${h}`, "--virtual-time-budget=5000", `--screenshot=${out}`, pathToFileURL(join(dir, "a.html")).href], { stdio: "ignore" });
		console.log(out);
	} finally {
		try { rmSync(dir, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 }); } catch {}
	}
}

const k = process.argv.indexOf("--sheet");
const cells = [];
if (k > 0) {
	for (const r of [13, 12, 11]) for (const s of [3, 2, 1, 0]) cells.push([s, r]);
	render(cells, 4, 3, Number(process.argv[k + 2] ?? 1.5), resolve(process.argv[k + 1]));
} else {
	for (let s = 0; s < 4; s++) for (let r = 2; r <= 14; r++) cells.push([s, r]);
	render(cells, 13, 4, 1, join(ROOT, "assets/brand/card_faces.png"));
}
