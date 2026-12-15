// Rendert de masters van de huisstijl "Emerald Salon" en het kaartdeck "Laurel Royale" uit de SVG-bronnen:
//   node tools/brand/render_masters.mjs
// De SVG's gebruiken filters en twee lettertypen (Playfair Display, Cinzel) die Godot en deze pc niet hebben. Daarom
// rendert headless Edge de vormen, en komen de letters uit de originele render logo_emerald_salon_1600.png (alleen
// binnen het dekkende ovaal en het lint). De groene gloed (halo) achter het logo laten we weg: die gaf een gerasterde rand.
// Uitvoer (assets/brand/set): velvet_table_logo.png, velvet_table_embleem.png, velvet_table_medaillon.png, laurel_royale.png.
import { readFileSync, writeFileSync, mkdtempSync, rmSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { tmpdir } from "node:os";
import { join, dirname, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const SET = resolve(process.argv[2] ?? join(here, "../../assets/brand/set"));
const BRON = join(SET, "bron");
const EDGE = process.env.EDGE ?? "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe";
const read = (f) => readFileSync(join(BRON, f), "utf8");
const png = "data:image/png;base64," + readFileSync(join(BRON, "logo_emerald_salon_1600.png")).toString("base64");

// letters uit de originele render, in het coordinatenstelsel van het logo (800 x 560 vanaf y = 25)
const defs = `<defs><clipPath id="pOval"><ellipse cx="400" cy="300" rx="134" ry="174"/></clipPath>
<clipPath id="pRib"><path d="M180,474 Q400,516 620,474 L620,517 Q400,562 180,517 Z"/></clipPath></defs>`;
const oval = `<image href="${png}" x="0" y="25" width="800" height="560" clip-path="url(#pOval)"/>`;
const lint = `<image href="${png}" x="0" y="25" width="800" height="560" clip-path="url(#pRib)"/>`;

function clean(svg) {
	svg = svg.replace(/<metadata>[\s\S]*?<\/metadata>/, "");
	svg = svg.replace(/<ellipse[^>]*fill="url\(#e3halo\)"\/>/g, "");
	svg = svg.replace(/<g fill="#021510"[^>]*><text[\s\S]*?<\/g>/g, "");                 // schaduw van V en T
	svg = svg.replace(/<g filter="url\(#e3bevel\)"[^>]*><text[^>]*>V<\/text><\/g>/g, "");
	svg = svg.replace(/<g filter="url\(#e3bevel\)"[^>]*><text[^>]*>T<\/text><\/g>/g, oval);
	let k = 0;
	svg = svg.replace(/<text[^>]*><textPath[\s\S]*?<\/text>/g, () => (k++ % 2 ? lint : ""));
	if (/<text/.test(svg)) throw new Error("nog tekst over");
	return svg.replace(/(<svg[^>]*>)/, "$1" + defs);
}

const logo = clean(read("logo_emerald_salon.svg"));
// embleem: hetzelfde logo zonder lint (alles vanaf het eerste lintpad weg)
const embleem = logo.slice(0, logo.indexOf('<path d="M150,524 L116,546')) + "</svg>";
// medaillon: alleen het ovaal met schoppen erop, zonder lauwer
const medaillon = embleem.replace(/<g filter="url\(#e3sm\)"><path d="M373[\s\S]*?(?=<g filter="url\(#e3sm\)"><path d="M386,94)/, "");
const kaart = clean(read("laurel_royale.svg"));

function render(svg, viewBox, w, h, out) {
	const dir = mkdtempSync(join(tmpdir(), "vt-brand-"));
	try {
		const s = svg.replace(/<svg[^>]*>/, `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${viewBox}" width="${w}" height="${h}">`);
		writeFileSync(join(dir, "a.html"), `<!doctype html><style>html,body{margin:0;background:transparent}svg{display:block}</style>${s}`);
		execFileSync(EDGE, ["--headless=new", "--disable-gpu", "--no-first-run", "--hide-scrollbars", `--user-data-dir=${join(dir, "p")}`,
			"--default-background-color=00000000", "--force-device-scale-factor=1", `--window-size=${w},${h}`, "--virtual-time-budget=4000",
			`--screenshot=${join(SET, out)}`, pathToFileURL(join(dir, "a.html")).href], { stdio: "ignore" });
		console.log("  " + out);
	} finally {
		try { rmSync(dir, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 }); } catch {}
	}
}

render(logo, "0 25 800 560", 2000, 1400, "velvet_table_logo.png");
render(embleem, "160 50 480 500", 1440, 1500, "velvet_table_embleem.png");
render(medaillon, "220 50 360 466", 1440, 1864, "velvet_table_medaillon.png");
render(kaart, "0 0 1000 1400", 1536, 2150, "laurel_royale.png");
