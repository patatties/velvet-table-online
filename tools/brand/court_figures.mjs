// De twaalf boeren, vrouwen en heren van het kaartspel (eigen ontwerp, zie cards.mjs). Ieder heeft een eigen gezicht, haardracht,
// hoofddeksel, kleding en attribuut. Getekend als halve figuur in een vak van x -80..80, y -191..0 (0 = midden van de kaart);
// de andere helft is dezelfde, 180 graden gedraaid, gescheiden door een schuine gouden sjerp.
import { INK, RED, DRED, GREEN, LGREEN, DGREEN, GOLD, LGOLD, DGOLD, IVORY, STEEL, WOOD, CLUB, DIAMOND, HEART, SPADE, st, P, Ln, gem, rep, both, flip, leaf } from "./card_shapes.mjs";

const FAIR = { skin: "#f1cfac", shade: "#d9a67f" }, PALE = { skin: "#f6dcc0", shade: "#dfb391" }, OLIVE = { skin: "#e6bb8d", shade: "#c48f5f" },
	WARM = { skin: "#dca678", shade: "#b87d50", line: "#6b3b20" }, DARK = { skin: "#94603c", shade: "#6f4226", line: "#3b1d0e", lip: "#6d2d26" };

function face(f) {
	const t = (f.turn ?? 0) * 3.5, j = f.jaw ?? 0, fem = f.fem, d = t >= 0 ? 1 : -1, look = f.look ?? t * 0.5;
	let o = P(`M-11,-92 L-12,-62 C-6,-54 6,-54 12,-62 L11,-92Z`, f.skin) + `<path d="M-11,-84 C-4,-74 6,-74 11,-84 L12,-74 C4,-66 -5,-67 -11,-76Z" fill="${f.shade}"/>`;
	o += P(`M-23,-124 C-24,-146 24,-146 23,-124 C24,-110 ${21 + j},-98 ${13 + j},-88 C8,-81 -8,-81 ${-13 - j},-88 C${-21 - j},-98 -24,-110 -23,-124Z`, f.skin);
	o += `<path d="M${-d * 22.4},-126 C${-d * 23.4},-110 ${-d * (20.5 + j)},-98 ${-d * (12.5 + j)},-88.4 C${-d * 15},-100 ${-d * 17},-112 ${-d * 16},-128Z" fill="${f.shade}" opacity="0.75"/>`;
	for (const m of [-1, 1]) {
		const x = t + m * 10;
		o += `<path d="M${x - 6.2},-114 C${x - 3},-118.5 ${x + 3},-118.5 ${x + 6.2},-114 C${x + 3},-111 ${x - 3},-111 ${x - 6.2},-114Z" fill="#fbf7ee"/>`;
		o += `<circle cx="${x + look}" cy="-114.6" r="2.9" fill="${f.eye ?? "#2c1d14"}"/><circle cx="${x + 0.9 + look}" cy="-115.6" r="0.8" fill="#fff"/>`;
		o += Ln(`M${x - 6.6},-113.8 C${x - 3},-119 ${x + 3},-119 ${x + 6.6},-113.8`, fem ? 2.1 : 1.7) + (fem ? Ln(`M${x + m * 6.4},-114 l${m * 2.8},-2.4`, 1.8) : "");
		// wenkbrauw: hoog en dun bij vrouwen, zwaarder en naar binnen aflopend bij mannen
		o += fem ? Ln(`M${x - m * 6},-121 C${x - m * 2},-125 ${x + m * 3},-125.6 ${x + m * 7.5},-121.6`, 1.7, f.brow ?? f.hair) : Ln(`M${x - m * 6.6},-119.4 C${x - m * 2},-122.6 ${x + m * 3},-124 ${x + m * 7.4},-120.6`, 2.8, f.brow ?? f.hair);
	}
	o += Ln(`M${t * 1.3 - 2.2 * d},-115 C${t * 1.5 + d},-108 ${t * 1.6 + 4.4 * d},-104 ${t * 1.5 + 3.4 * d},-101.4 C${t * 1.4 + d},-99.8 ${t * 1.2 - 2 * d},-100 ${t * 1.2 - 3 * d},-101`, 1.5, f.line ?? "#7a4a30");
	const x = t * 1.1, w = fem ? 6.2 : 7.2, low = fem ? -89.2 : -90.8;
	o += `<path d="M${x - w},-93.6 C${x - 2.5},-96.6 ${x - 1},-96 ${x},-95.3 C${x + 1},-96 ${x + 2.5},-96.6 ${x + w},-93.6 C${x + 2.5},${low} ${x - 2.5},${low} ${x - w},-93.6Z" fill="${f.lip ?? "#a5574a"}"/>` + Ln(`M${x - w},-93.6 C${x - 2},-92.8 ${x + 2},-92.8 ${x + w},-93.6`, 1);
	return o;
}

// vuist om een steel, mouw schuin naar beneden buiten
const hand = (x, y, f, sleeve, m) => `<g transform="translate(${x},${y}) scale(${m},1)">` + P(`M-13,10 L15,10 L26,60 L-22,60Z`, sleeve) + P(`M-14,7 C-5,12 8,12 16,7 L18,16 C8,22 -6,22 -16,16Z`, IVORY)
	+ P(`M-11,-9 C-12,-13 -6,-14 4,-13 C12,-12 14,-8 13,0 C13,8 8,11 0,11 C-9,11 -12,6 -11,-9Z`, f.skin) + Ln(`M-10,-7.5 L6,-7 M-10.5,-2 L6.5,-1.5 M-10,3.5 L6,4`, 1.2) + Ln(`M6,-12 C10,-8 10,3 6,8`, 1.2) + `</g>`;

// ---- kleding
const torso = (a, b, deco = "") => P(`M-84,50 L-84,-30 C-70,-48 -40,-54 -20,-62 L20,-62 C40,-54 70,-48 84,-30 L84,50Z`, a) + P(`M-20,-62 L0,-44 L20,-62 C26,-40 26,0 24,50 L-24,50 C-26,0 -26,-40 -20,-62Z`, b) + deco;
const ermine = (fl = INK) => P(`M-22,-70 C-52,-62 -74,-52 -84,-36 L-84,-12 C-64,-30 -40,-34 -18,-32 C-8,-38 -4,-44 0,-50 C4,-44 8,-38 18,-32 C40,-34 64,-30 84,-12 L84,-36 C74,-52 52,-62 22,-70 C14,-58 6,-54 0,-52 C-6,-54 -14,-58 -22,-70Z`, IVORY)
	+ flip([[-66, -34], [-48, -46], [-32, -42], [-74, -24], [-16, -50], [-56, -36]].map(([x, y]) => `<path d="M${x},${y - 5} c2.6,4 2.2,7 2.6,10 l-2.6,-2.4 l-2.6,2.4 c.4,-3 0,-6 2.6,-10Z" fill="${fl}"/>`).join(""));
const chain = (y, main) => Ln(`M-44,-38 C-30,${y} 30,${y} 44,-38`, 4.6, DGOLD) + Ln(`M-44,-38 C-30,${y} 30,${y} 44,-38`, 2.6, LGOLD) + gem(0, y - 5, 7.5, GOLD) + gem(0, y - 5, 4, main);

// ---- kronen en hoeden
function crownKing(kind, jewel) {
	const band = P(`M-29,-133 C-14,-127 14,-127 29,-133 L30,-144 C14,-138 -14,-138 -30,-144Z`, GOLD) + rep(5, (i) => gem(-20 + i * 10, -135.2 - Math.abs(i - 2) * 1.3, 2.5, i % 2 ? IVORY : jewel));
	if (kind === 0) return P(`M-30,-143 L-37,-170 L-21,-156 L-13,-178 L0,-158 L13,-178 L21,-156 L37,-170 L30,-143 C14,-138 -14,-138 -30,-143Z`, LGOLD) + Ln(`M-27,-148 C-12,-143 12,-143 27,-148`, 1, DGOLD) + [[-37, -172], [-13, -180], [13, -180], [37, -172]].map(([x, y]) => gem(x, y, 3.6, jewel)).join("") + band;
	if (kind === 1) return P(`M-28,-143 C-40,-170 -16,-178 0,-172 C16,-178 40,-170 28,-143 C14,-138 -14,-138 -28,-143Z`, jewel) + P(`M-30,-143 C-38,-166 -18,-176 0,-176 C18,-176 38,-166 30,-143 L23,-142 C30,-160 14,-169 3,-169 L3,-139 L-3,-139 L-3,-169 C-14,-169 -30,-160 -23,-142Z`, LGOLD) + gem(0, -180, 5, GOLD) + band;
	if (kind === 2) return rep(5, (i) => { const x = -27 + i * 13.5, y = -141 + Math.abs(i - 2) * -1.6, h = i % 2 ? 18 : 30; return P(`M${x - 7},${y + 3} L${x - 5.5},${y - h * 0.5} L${x},${y - h} L${x + 5.5},${y - h * 0.5} L${x + 7},${y + 3}Z`, i % 2 ? GOLD : LGOLD) + gem(x, y - h * 0.42, 2.4, jewel); }) + band;
	return P(`M-30,-143 C-32,-152 -40,-156 -39,-166 C-31,-168 -26,-162 -22,-154 C-20,-164 -18,-172 -8,-176 C-6,-170 -4,-164 0,-182 C4,-164 6,-170 8,-176 C18,-172 20,-164 22,-154 C26,-162 31,-168 39,-166 C40,-156 32,-152 30,-143 C14,-138 -14,-138 -30,-143Z`, LGOLD) + gem(0, -156, 4.4, jewel) + gem(-15, -152, 2.8, jewel) + gem(15, -152, 2.8, jewel) + band;
}
function crownQueen(kind, jewel) {
	const band = P(`M-25,-138 C-12,-145 12,-145 25,-138 L24,-145 C12,-152 -12,-152 -24,-145Z`, GOLD);
	if (kind === 0) return P(`M-24,-145 C-22,-158 -12,-156 -9,-163 C-5,-156 -3,-168 0,-181 C3,-168 5,-156 9,-163 C12,-156 22,-158 24,-145 C12,-152 -12,-152 -24,-145Z`, LGOLD) + gem(0, -160, 4, jewel) + gem(-14, -153, 2.6, jewel) + gem(14, -153, 2.6, jewel) + band;
	if (kind === 1) return rep(7, (i) => { const a = ((-63 + i * 21) * Math.PI) / 180, x = Math.sin(a) * 27, y = -134 - Math.cos(a) * 14, x2 = Math.sin(a) * 39, y2 = -134 - Math.cos(a) * 40; return Ln(`M${x},${y} L${x2},${y2}`, 4.6, DGOLD) + Ln(`M${x},${y} L${x2},${y2}`, 2.6, LGOLD) + gem(x2, y2, i % 2 ? 3 : 4.2, i % 2 ? IVORY : jewel); }) + band;
	if (kind === 2) return P(`M-25,-143 L-27,-164 L-14,-153 L0,-172 L14,-153 L27,-164 L25,-143 C12,-151 -12,-151 -25,-143Z`, LGOLD) + gem(-27, -166, 3.2, IVORY) + gem(0, -175, 4, jewel) + gem(27, -166, 3.2, IVORY) + gem(0, -157, 3.4, jewel) + band;
	return flip(rep(6, (i) => leaf(28 - i * 4.4, -136 - i * 4, -100 - i * 9, 19, i % 2 ? LGREEN : LGOLD) + leaf(28 - i * 4.4, -136 - i * 4, -30 - i * 6, 13, i % 2 ? GOLD : GREEN))) + gem(0, -160, 5, LGOLD) + gem(0, -160, 2.6, jewel);
}
const plume = (x, y, m, c, d) => P(`M${x},${y} C${x + m * 4},${y - 22} ${x + m * 22},${y - 36} ${x + m * 40},${y - 26} C${x + m * 48},${y - 20} ${x + m * 42},${y - 10} ${x + m * 34},${y - 10} C${x + m * 24},${y - 3} ${x + m * 12},${y + 4} ${x},${y}Z`, c)
	+ Ln(`M${x + m * 2},${y - 2} C${x + m * 10},${y - 16} ${x + m * 22},${y - 24} ${x + m * 37},${y - 19}`, 1.4, d) + rep(5, (i) => Ln(`M${x + m * (9 + i * 5.4)},${y - 11 - i * 2.2} l${m * 3},${9 - i}`, 1, d));
function hat(kind, a, b) {
	if (kind === 0) return plume(6, -156, 1, b, DGOLD) + P(`M-30,-134 C-46,-150 -32,-174 0,-172 C26,-172 36,-156 29,-138 C16,-146 -14,-146 -30,-134Z`, a) + Ln(`M-34,-148 C-28,-162 -14,-167 2,-165`, 1.4, LGREEN) + P(`M-31,-133 C-14,-144 14,-146 30,-137 L29,-143 C14,-152 -16,-150 -32,-139Z`, GOLD) + gem(8, -152, 4.6, b);
	if (kind === 1) return P(`M-27,-139 C-28,-168 -10,-176 4,-174 C22,-172 28,-158 26,-139Z`, a) + P(`M-46,-138 C-30,-150 -14,-147 0,-147 C18,-147 32,-152 47,-142 C32,-130 -28,-128 -46,-138Z`, a) + P(`M-27,-147 C-12,-152 14,-152 26,-147 L26,-153 C14,-158 -12,-158 -27,-153Z`, GOLD, 1) + plume(16, -154, -1, b, DGOLD);
	if (kind === 2) return P(`M-28,-136 C-36,-160 -20,-174 6,-173 C34,-172 46,-154 40,-140 C34,-134 28,-140 27,-146 C10,-150 -14,-148 -28,-136Z`, a) + rep(4, (i) => Ln(`M${-18 + i * 13},-146 C${-16 + i * 13},-158 ${-10 + i * 11},-166 ${i * 6},-172`, 1.6, GOLD)) + P(`M-29,-133 C-12,-146 12,-148 28,-142 L27,-151 C12,-157 -14,-155 -31,-142Z`, b) + gem(-4, -149.5, 5, GOLD) + gem(-4, -149.5, 2.6, GREEN);
	return plume(10, -158, 1, LGREEN, LGOLD) + P(`M-50,-146 C-34,-140 -28,-166 0,-178 C28,-166 34,-140 50,-146 C40,-126 18,-138 0,-138 C-18,-138 -40,-126 -50,-146Z`, a) + Ln(`M-47,-143.5 C-32,-137 -25,-161 0,-172 C25,-161 32,-137 47,-143.5`, 2.6, GOLD) + gem(0, -153, 3.9, LGOLD);
}

// ---- attributen: x = 0 is de steel, de vuist zit op y = -4
const PROP = {
	sword: () => P(`M-4,26 L-4,-134 L0,-150 L4,-134 L4,26Z`, STEEL) + Ln(`M0,-140 L0,-30`, 1, "#8b9794") + P(`M-18,-26 C-8,-21 8,-21 18,-26 L18,-18 C8,-13 -8,-13 -18,-18Z`, GOLD),
	sabre: () => P(`M-4,26 C-8,-50 -8,-110 10,-146 C10,-104 4,-50 4,26Z`, STEEL) + P(`M-16,-24 C-6,-20 8,-22 15,-30 L18,-22 C8,-13 -8,-13 -16,-17Z`, GOLD),
	sceptre: (j) => P(`M-3,40 L-3,-108 L3,-108 L3,40Z`, GOLD) + P(`M-6,-106 L6,-106 L9,-115 L-9,-115Z`, LGOLD) + P(`M0,-146 C14,-133 14,-123 0,-113 C-14,-123 -14,-133 0,-146Z`, j) + gem(0, -148, 3.2, LGOLD) + gem(0, -56, 4.6, LGOLD),
	orb: (j) => gem(0, -34, 20, j, 1.6) + `<ellipse cx="-7" cy="-43" rx="5" ry="3.4" fill="#fff" opacity="0.35" transform="rotate(-35 -7 -43)"/>` + P(`M-20,-37 C-8,-31 8,-31 20,-37 L19.6,-29 C8,-24 -8,-24 -19.6,-29Z`, GOLD) + P(`M-3,-54 L-3,-64 L-10,-64 L-10,-70 L-3,-70 L-3,-78 L3,-78 L3,-70 L10,-70 L10,-64 L3,-64 L3,-54Z`, LGOLD),
	axe: () => P(`M-3,40 L-3,-142 L3,-142 L3,40Z`, WOOD) + P(`M3,-134 C10,-142 17,-146 21,-143 C15,-128 15,-112 21,-97 C17,-94 10,-98 3,-104Z`, STEEL) + P(`M-3,-134 C-10,-142 -17,-146 -21,-143 C-15,-128 -15,-112 -21,-97 C-17,-94 -10,-98 -3,-104Z`, STEEL) + gem(0, -119, 4.4, GOLD),
	rose: () => Ln(`M0,30 C2,-20 -2,-46 0,-66`, 3.6, GREEN) + leaf(0, -30, -30, 20, LGREEN) + leaf(0, -42, 205, 18, LGREEN) + P(`M0,-64 C-21,-66 -22,-90 -9,-97 C-2,-103 9,-101 13,-95 C24,-86 20,-66 0,-64Z`, RED) + Ln(`M-11,-88 C-4,-97 9,-95 9,-85 C9,-77 -2,-76 -3,-84 M-16,-80 C-9,-68 11,-70 16,-84`, 1.7, "#5a0510"),
	fan: () => rep(7, (i) => `<g transform="rotate(${-48 + i * 16} 0 -8)">` + P(`M-2,-8 L-9,-62 C-5,-68 5,-68 9,-62 L2,-8Z`, i % 2 ? LGREEN : IVORY) + gem(0, -56, 2.4, GOLD) + `</g>`),
	lily: () => Ln(`M0,30 C-2,-20 2,-46 0,-68`, 3.6, GREEN) + leaf(0, -26, -40, 22, LGREEN) + leaf(0, -40, 215, 20, LGREEN) + P(`M0,-64 C-10,-74 -22,-80 -24,-95 C-13,-95 -7,-90 -5,-84 C-7,-98 -5,-106 0,-113 C5,-106 7,-98 5,-84 C7,-90 13,-95 24,-95 C22,-80 10,-74 0,-64Z`, IVORY) + Ln(`M0,-72 L0,-90 M-3,-74 L-9,-84 M3,-74 L9,-84`, 1.6, GOLD),
	halberd: () => P(`M-3,40 L-3,-122 L3,-122 L3,40Z`, WOOD) + P(`M0,-150 L6,-124 L0,-116 L-6,-124Z`, STEEL) + P(`M3,-118 C13,-126 19,-114 18,-96 C12,-102 8,-102 3,-98Z`, STEEL) + P(`M-3,-114 L-16,-108 L-3,-101Z`, STEEL) + P(`M-4,-95 L4,-95 L9,-78 L0,-84 L-9,-78Z`, GOLD),
	cup: (j) => P(`M-18,-66 L18,-66 C18,-42 9,-34 3,-32 L3,-14 L-3,-14 L-3,-32 C-9,-34 -18,-42 -18,-66Z`, LGOLD) + P(`M-18,-66 C-10,-71 10,-71 18,-66 C10,-61 -10,-61 -18,-66Z`, "#5a0510") + gem(0, -50, 3.9, j),
	compass: () => gem(0, -34, 21, LGOLD, 1.6) + gem(0, -34, 16, IVORY) + `<path transform="translate(0,-34) rotate(20)" d="M0,-14 L3.4,0 L0,14 L-3.4,0Z" fill="${GREEN}"/><path transform="translate(0,-34) rotate(20)" d="M0,-14 L3.4,0 L-3.4,0Z" fill="${RED}"/>` + Ln(`M-14,-34 h3 M11,-34 h3 M0,-48 v3 M0,-23 v3`, 1.4) + gem(0, -58, 3.6, GOLD),
	lute: () => P(`M-4,-60 L-4,-118 L-8,-138 L8,-138 L4,-118 L4,-60Z`, WOOD) + flip(rep(3, (i) => gem(-9, -134 + i * 7, 2.2, IVORY))) + P(`M0,-74 C16,-70 24,-44 21,-26 C17,-10 -17,-10 -21,-26 C-24,-44 -16,-70 0,-74Z`, "#b9793a") + gem(0, -46, 6.5, "#4d2c14") + Ln(`M-2,-128 L-2,-20 M2,-128 L2,-20`, 0.9, LGOLD),
};

// ---- de twaalf: back (haar achter), f (gezicht), front (baard, pony), hat, body, prop [naam, x, kleur], cor (kant van het hoekteken)
const WHO = {
	K: {
		[SPADE]: () => {                      // zwarte baard in twee punten, recht zwaard, hermelijn
			const f = { ...OLIVE, hair: "#1d1820", turn: 1, jaw: 1 };
			return { f, prop: ["sword", 61], hat: crownKing(0, LGREEN), body: torso(GREEN, LGREEN, rep(4, (i) => gem(0, -12 + i * 13, 3, GOLD))) + ermine() + chain(-10, LGREEN),
				back: P(`M-27,-140 C-40,-118 -40,-90 -30,-68 L30,-68 C40,-90 40,-118 27,-140Z`, f.hair),
				front: P(`M-23,-112 C-21,-104 -14,-100 -7,-100 C-2,-102 8,-102 12,-100 C18,-100 22,-104 23,-112 C27,-90 20,-68 11,-48 C8,-58 5,-63 1,-66 C-1,-60 -5,-54 -9,-46 C-20,-66 -28,-90 -23,-112Z M-4,-94 C0,-88.5 8,-88.5 12,-94 C8,-97.5 0,-97.5 -4,-94Z`, f.hair) + Ln(`M-14,-94 C-13,-80 -11,-68 -9,-56 M16,-94 C15,-80 13,-68 10,-58 M-5,-85 L-5,-67 M8,-85 L7,-69`, 1.2, "#6b6072") };
		},
		[HEART]: () => {                      // kastanjebruine krullen en krulbaard, sabel
			const f = { ...FAIR, hair: "#8c3d17", turn: -1, jaw: 2 };
			return { f, prop: ["sabre", 60], hat: crownKing(1, RED), body: torso(RED, GREEN, rep(4, (i) => P(`M-6,${-8 + i * 14} l6,-7 l6,7 l-6,7Z`, GOLD, 1))) + ermine(DRED) + chain(-12, RED),
				back: both((m) => rep(5, (i) => gem(m * (27 + (i % 2) * 4), -130 + i * 13, 9.5, f.hair))),
				front: P(`M-23,-108 C-20,-100 -13,-102 -8,-100 C-3,-102 3,-102 8,-100 C14,-102 20,-100 23,-108 C28,-84 16,-60 0,-60 C-16,-60 -28,-84 -23,-108Z M-12,-94 C-8,-88.5 1,-88.5 4,-94 C0,-97.5 -8,-97.5 -12,-94Z`, f.hair) + Ln(`M-16,-92 c-3,6 3,8 0,14 M-7,-83 c-3,5 3,8 0,14 M4,-83 c3,5 -3,8 0,14 M15,-92 c3,6 -3,8 0,14`, 1.3, "#d98649") };
		},
		[DIAMOND]: () => {                    // donkere huid, zilvergrijs haar, snor en kinbaardje, dubbele bijl
			const f = { ...DARK, hair: "#dcd7cc", turn: 1, jaw: 3, brow: "#cfc9bb" };
			return { f, prop: ["axe", -54], hat: crownKing(2, RED), body: torso(GREEN, RED, rep(3, (i) => P(`M0,${-10 + i * 18} l7,8 l-7,8 l-7,-8Z`, LGOLD, 1))) + flip(P(`M20,-63 L48,-55 L25,0 L22,-40Z`, LGOLD) + Ln(`M80,-22 C60,-36 52,-40 46,-42`, 3, GOLD)) + chain(-14, RED),
				back: P(`M-26,-138 C-34,-122 -33,-104 -28,-92 L28,-92 C33,-104 34,-122 26,-138Z`, f.hair),
				front: P(`M4,-100 C-4,-103 -14,-98 -21,-88 C-12,-90 -2,-92 4,-96.4 C10,-92 18,-90 27,-88 C22,-98 12,-103 4,-100Z`, f.hair) + P(`M-1,-87 C2,-85 6,-85 9,-87 C10,-78 7,-72 4,-66 C1,-72 -2,-78 -1,-87Z`, f.hair, 1.2) };
		},
		[CLUB]: () => {                       // oude koning met lange witte baard, rijksappel
			const f = { ...PALE, hair: "#f1ecdf", turn: -1, brow: "#c9c1b0", line: "#93654a" };
			return { f, prop: ["orb", 53, LGREEN], hat: crownKing(3, LGREEN), body: torso(GREEN, INK) + flip(P(`M-84,-30 C-66,-46 -44,-52 -24,-60 L-24,50 L-52,50 C-50,0 -60,-18 -84,-14Z`, GREEN) + rep(4, (i) => gem(-37, -34 + i * 18, 3.6, LGOLD))),
				back: P(`M-27,-138 C-38,-114 -42,-86 -34,-58 L34,-58 C42,-86 38,-114 27,-138Z`, f.hair) + flip(Ln(`M-31,-112 C-34,-94 -33,-78 -30,-62`, 1.2, "#b9b09c")),
				front: P(`M-23,-108 C-18,-101 -12,-102 -6,-100 C-2,-102 2,-102 5,-100 C12,-102 18,-101 23,-108 C27,-78 18,-34 -2,-10 C-20,-34 -28,-78 -23,-108Z M-12,-94 C-8,-88.5 1,-88.5 4,-94 C0,-97.5 -8,-97.5 -12,-94Z`, f.hair) + Ln(`M-15,-90 C-14,-70 -10,-46 -4,-26 M13,-90 C13,-70 8,-46 1,-26 M-6,-84 C-6,-66 -4,-46 -3,-36 M5,-84 C5,-66 2,-50 0,-38`, 1.2, "#b9b09c") };
		},
	},
	Q: {
		[SPADE]: () => {                      // strak zwart haar, hoge gouden kraag, scepter
			const f = { ...PALE, hair: "#17131b", fem: 1, turn: -1, lip: "#8f1522", eye: "#1f5a45" };
			return { f, prop: ["sceptre", 60, LGREEN], hat: crownQueen(0, LGREEN), body: flip(P(`M-16,-58 C-42,-72 -54,-100 -47,-122 C-32,-108 -20,-86 -10,-66Z`, LGOLD) + Ln(`M-18,-64 L-44,-114 M-22,-63 L-47,-98`, 1.2, DGOLD)) + torso(INK, GREEN, Ln(`M-20,-61 L0,-34 L20,-61`, 3, GOLD) + rep(4, (i) => gem(0, -18 + i * 16, 3.6, LGOLD))) + flip(P(`M-84,-30 C-70,-48 -50,-50 -38,-54 C-34,-30 -44,-10 -60,0 L-84,10Z`, GREEN) + Ln(`M-76,-30 C-64,-20 -52,-20 -42,-28 M-76,-18 C-66,-9 -56,-9 -46,-16`, 2, GOLD)),
				back: P(`M-26,-134 C-36,-116 -33,-92 -25,-82 L25,-82 C33,-92 36,-116 26,-134Z`, f.hair),
				front: P(`M-24,-110 C-31,-146 -8,-150 0,-144 C8,-150 31,-146 24,-110 C22,-126 12,-134 0,-139 C-12,-134 -22,-126 -24,-110Z`, f.hair) + both((m) => Ln(`M${m * 25},-102 L${m * 25},-96`, 1.4, GOLD) + gem(m * 25, -92, 3.6, LGREEN)) };
		},
		[HEART]: () => {                      // rood golvend haar, roos
			const f = { ...FAIR, hair: "#a8421a", fem: 1, turn: 1, lip: RED, eye: "#356b46" };
			return { f, prop: ["rose", 54], hat: crownQueen(2, RED), body: torso(RED, IVORY, P(`M-20,-62 C-12,-38 12,-38 20,-62 L26,-40 C12,-22 -12,-22 -26,-40Z`, f.skin) + Ln(`M-25,-42 C-12,-25 12,-25 25,-42`, 2.4, GOLD) + rep(4, (i) => Ln(`M-15,${-12 + i * 12} L15,${-4 + i * 12} M15,${-12 + i * 12} L-15,${-4 + i * 12}`, 1.8, GOLD))) + Ln(`M-14,-58 C-8,-46 8,-46 14,-58`, 1.4, GOLD) + gem(0, -44, 3.6, RED) + flip(rep(3, (i) => Ln(`M${40 + i * 13},${-50 + i * 7} C${36 + i * 13},-30 ${40 + i * 13},-10 ${38 + i * 13},20`, 2, DRED))),
				back: P(`M-26,-136 C-46,-124 -34,-106 -44,-92 C-52,-78 -36,-66 -44,-48 C-34,-38 -22,-48 -22,-64 L22,-64 C22,-48 34,-38 44,-48 C36,-66 52,-78 44,-92 C34,-106 46,-124 26,-136Z`, f.hair) + flip(Ln(`M-32,-116 C-28,-100 -42,-86 -34,-60 M-38,-92 C-44,-80 -32,-70 -38,-54`, 1.5, "#e08a48")),
				front: P(`M-24,-108 C-32,-144 -6,-150 2,-143 C20,-150 32,-136 24,-108 C23,-122 16,-132 4,-138 C-8,-132 -22,-126 -24,-108Z`, f.hair) + Ln(`M1,-140 C-10,-136 -20,-130 -23,-120 M5,-140 C14,-137 22,-130 24,-120`, 1.3, "#e08a48") };
		},
		[DIAMOND]: () => {                    // blonde vlechten, stralenkroon, waaier
			const f = { ...PALE, hair: "#dfb04e", fem: 1, turn: -1, lip: "#c23a3c", eye: "#2f5f86", brow: "#9a7226" };
			const braid = flip(rep(6, (i) => P(`M26,${-104 + i * 12} c11,-3 13,10 3,14 c-10,-1 -12,-11 -3,-14Z`, f.hair)) + P(`M22,-32 h12 l-2,7 h-8Z`, RED));
			return { f, prop: ["fan", -47], hat: crownQueen(1, RED), mid: braid, body: torso(GREEN, RED, P(`M-20,-62 L0,-38 L20,-62 C16,-46 10,-32 0,-26 C-10,-32 -16,-46 -20,-62Z`, f.skin) + rep(4, (i) => P(`M0,${-20 + i * 17} l6,8 l-6,8 l-6,-8Z`, LGOLD, 1))) + flip(P(`M-84,-30 C-66,-50 -44,-54 -22,-63 L-26,-46 C-46,-40 -64,-34 -84,-12Z`, IVORY) + Ln(`M-80,-20 C-64,-38 -46,-44 -26,-52`, 1.4, GOLD)),
				back: P(`M-25,-138 C-36,-126 -36,-110 -32,-96 L32,-96 C36,-110 36,-126 25,-138Z`, f.hair),
				front: P(`M-24,-108 C-30,-142 -12,-150 0,-146 C12,-150 30,-142 24,-108 C20,-126 14,-132 0,-133 C-14,-132 -20,-126 -24,-108Z`, f.hair) + Ln(`M-18,-130 C-10,-138 10,-138 18,-130 M-21,-122 C-14,-135 14,-135 21,-122`, 1.2, "#a87a24") };
		},
		[CLUB]: () => {                       // volle donkere krullen, lauwerkrans, lelie
			const f = { ...DARK, hair: "#231813", fem: 1, turn: 1, lip: "#8e2c34", eye: "#1b100a" };
			return { f, prop: ["lily", 55], hat: crownQueen(3, LGREEN), body: torso(GREEN, GREEN, P(`M-20,-62 C-12,-42 12,-42 20,-62 L32,-48 C14,-24 -14,-24 -32,-48Z`, f.skin) + P(`M-84,-24 C-50,-42 -30,-38 0,-26 C30,-38 50,-42 84,-24 L84,-12 C50,-29 30,-24 0,-13 C-30,-24 -50,-29 -84,-12Z`, LGOLD)) + rep(7, (i) => gem(-18 + i * 6, -45.5 - (i - 3) ** 2 * 0.95, 2.8, IVORY)) + [-30, 0, 30].map((x) => gem(x, 6, 4.2, LGOLD)).join(""),
				back: `<path d="M-36,-134 L36,-134 L38,-84 L-38,-84Z" fill="${f.hair}"/>` + flip([[-28, -134], [-38, -120], [-41, -103], [-36, -87], [-14, -146]].map(([x, y]) => gem(x, y, 12.5, f.hair)).join("") + Ln(`M-34,-124 c-6,2 -6,8 0,9 M-38,-106 c-6,2 -6,8 0,9 M-34,-92 c-5,2 -5,7 0,8`, 1.3, "#6b5040")),
				front: P(`M-24,-112 C-28,-136 -14,-146 0,-146 C14,-146 28,-136 24,-112 C21,-124 14,-131 8,-130 C2,-134 -6,-134 -10,-130 C-16,-131 -21,-124 -24,-112Z`, f.hair) + both((m) => `<circle cx="${m * 26}" cy="-93" r="5" fill="none" ${st(2.4, LGOLD)}/>`) };
		},
	},
	J: {
		[SPADE]: () => {                      // baret met veer, snorretje, hellebaard
			const f = { ...WARM, hair: "#1c171d", turn: -1 };
			return { f, prop: ["halberd", -60], hat: hat(0, GREEN, LGOLD), body: torso(INK, GREEN, rep(5, (i) => gem(0, -34 + i * 14, 2.8, LGOLD))) + flip(rep(3, (i) => P(`M${34 + i * 16},${-50 + i * 6} l8,3 l2,70 l-9,0Z`, LGREEN, 1.2))) + P(`M-24,-68 C-36,-62 -38,-52 -30,-45 C-20,-52 -10,-46 0,-41 C10,-46 20,-52 30,-45 C38,-52 36,-62 24,-68 C12,-58 -12,-58 -24,-68Z`, IVORY) + Ln(`M-22,-62 L-22,-50 M-11,-57 L-10,-47 M11,-57 L10,-47 M22,-62 L22,-50`, 1.1, "#a99f88"),
				back: P(`M-25,-138 C-32,-124 -31,-106 -27,-96 L27,-96 C31,-106 32,-124 25,-138Z`, f.hair),
				front: P(`M-24,-110 C-28,-136 -14,-144 0,-143 C14,-144 28,-136 24,-110 C21,-120 20,-128 14,-131 C4,-127 -14,-128 -19,-124 C-22,-120 -23,-116 -24,-110Z`, f.hair) + Ln(`M-12,-97.6 C-9,-99.6 -6,-99.4 -4,-98 C-2,-99.4 1,-99.6 4,-97.6`, 2.2, f.hair) };
		},
		[HEART]: () => {                      // blonde krullen, hoed met veer, bokaal
			const f = { ...PALE, hair: "#d9a441", turn: 1, brow: "#94691f", lip: "#b65046", eye: "#2f5f86" };
			return { f, prop: ["cup", 54, RED], hat: hat(1, RED, IVORY), body: torso(RED, LGOLD, rep(5, (i) => Ln(`M-18,${-30 + i * 14} L0,${-23 + i * 14} L18,${-30 + i * 14}`, 2.6, RED))) + flip(rep(3, (i) => Ln(`M${38 + i * 14},${-50 + i * 6} l3,70`, 3, LGOLD))) + P(`M-22,-67 L-40,-50 L-18,-36 L0,-48 L18,-36 L40,-50 L22,-67 C10,-56 -10,-56 -22,-67Z`, GREEN) + gem(0, -48, 4.4, LGOLD),
				back: both((m) => rep(4, (i) => gem(m * (26 + (i % 2) * 5), -126 + i * 12, 9, f.hair))),
				front: both((m) => gem(m * 20, -130, 7, f.hair)) + gem(-8, -134, 7, f.hair) + gem(6, -134, 7, f.hair) };
		},
		[DIAMOND]: () => {                    // tulband met juweel, sikje, kompas
			const f = { ...DARK, hair: "#1a1210", turn: -1 };
			return { f, prop: ["compass", 53], hat: hat(2, IVORY, RED), body: torso(GREEN, IVORY, rep(4, (i) => P(`M-24,${-32 + i * 19} L24,${-38 + i * 19} L24,${-30 + i * 19} L-24,${-24 + i * 19}Z`, RED, 1))) + flip(P(`M22,-64 C34,-40 34,0 28,50 L52,50 C58,0 56,-40 42,-56Z`, RED) + Ln(`M23,-62 C35,-40 35,0 29,50`, 3, LGOLD)),
				back: P(`M-24,-134 C-28,-122 -27,-108 -24,-102 L24,-102 C27,-108 28,-122 24,-134Z`, f.hair),
				front: P(`M-9,-87 C-6,-85 -1,-85 2,-87 C3,-80 0,-72 -3.5,-66 C-7,-72 -10,-80 -9,-87Z`, f.hair, 1.2) + Ln(`M-13,-95 C-9,-99.6 -6,-99 -4,-98 C-2,-99 2,-99.6 6,-95`, 2.2, f.hair) + gem(-25, -97, 4, LGOLD) };
		},
		[CLUB]: () => {                       // driekantige hoed, bruin halflang haar, luit
			const f = { ...FAIR, hair: "#7b4320", turn: 1, eye: "#2f6a4a" };
			return { f, prop: ["lute", -55], hat: hat(3, INK, LGREEN), body: torso(GREEN, IVORY, P(`M-8,-52 L8,-52 L12,-28 L0,-12 L-12,-28Z`, INK)) + flip(P(`M20,-64 L46,-54 L33,-26 L24,50 L14,50 C16,0 20,-34 6,-48Z`, INK) + Ln(`M44,-53 L31,-27 L22,48`, 1.8, GOLD) + rep(4, (i) => gem(38, -10 + i * 13, 2.8, LGOLD))),
				back: P(`M-25,-138 C-38,-120 -30,-104 -38,-82 C-30,-74 -22,-78 -20,-88 L20,-88 C22,-78 30,-74 38,-82 C30,-104 38,-120 25,-138Z`, f.hair),
				front: P(`M-24,-106 C-30,-136 -14,-144 0,-143 C16,-144 30,-134 24,-106 C23,-120 18,-128 10,-132 C2,-128 -8,-124 -18,-125 C-22,-120 -23,-114 -24,-106Z`, f.hair) + [[-13, -105], [-9, -103], [-11, -100], [16, -105], [13, -102]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="1" fill="#b9764a"/>`).join("") };
		},
	},
};

/// Figuurvak van een plaatje, gecentreerd op (0, 0): 160 x 382.
export function court(s, letter) {
	const w = WHO[letter][s](), red = s === DIAMOND || s === HEART, [name, x, jewel] = w.prop;
	const bg = red ? "#f7e6da" : "#e4ecde", ray = red ? "#f0d3c6" : "#cfdfce";
	const rays = rep(13, (i) => { const a = ((-93 + i * 15) * Math.PI) / 180, b = a + 0.105; return `<path d="M0,-110 L${(Math.sin(a) * 260).toFixed(1)},${(-110 - Math.cos(a) * 260).toFixed(1)} L${(Math.sin(b) * 260).toFixed(1)},${(-110 - Math.cos(b) * 260).toFixed(1)}Z" fill="${ray}"/>`; });
	const half = `<g clip-path="url(#half)"><rect x="-80" y="-192" width="160" height="240" fill="${bg}"/>${rays}${w.back}${w.body}${w.mid ?? ""}<g transform="translate(${x},-14)">${PROP[name](jewel)}</g>`
		+ hand(x, -18, w.f, red ? RED : GREEN, x > 0 ? 1 : -1) + face(w.f) + w.front + w.hat + `</g>`;
	const sash = P(`M-90,45 L90,-25 L90,-45 L-90,25Z`, GOLD, 1.8) + `<g transform="rotate(-21.25)">` + rep(11, (i) => (i === 5 ? "" : leaf(-85 + i * 17 - 7, 0, 0, 14, GREEN))) + `<circle r="10.5" fill="${red ? RED : GREEN}" stroke="${LGOLD}" stroke-width="2"/>` + `</g>`;
	return `<rect x="-80" y="-191" width="160" height="382" fill="${bg}"/>${half}<g transform="rotate(180)">${half}</g><g clip-path="url(#frame)">${sash}</g>`
		+ `<rect x="-80" y="-191" width="160" height="382" rx="5" fill="none" ${st(2.4, red ? DRED : DGREEN)}/><rect x="-77" y="-188" width="154" height="376" rx="3" fill="none" ${st(1.6, GOLD)}/>`;
}
