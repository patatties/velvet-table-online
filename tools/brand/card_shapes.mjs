// Kleuren en basisvormen van het kaartspel (zie cards.mjs).
export const PAPER = "#f5f0e2", INK = "#17131b", RED = "#b5111f", DRED = "#780a16", GREEN = "#0d4c38", LGREEN = "#1f7d5d",
	DGREEN = "#062a20", GOLD = "#cd9d40", LGOLD = "#f0d692", DGOLD = "#87601f", IVORY = "#f7f1e1", STEEL = "#dfe4e2", WOOD = "#7a4a24";
export const CLUB = 0, DIAMOND = 1, HEART = 2, SPADE = 3;
export const col = (s) => (s === DIAMOND || s === HEART ? RED : INK);

// tekens in een vak van -50 tot 50
const PIP = [
	`<circle cx="0" cy="-25" r="23.5"/><circle cx="-26" cy="11" r="23.5"/><circle cx="26" cy="11" r="23.5"/><path d="M-10,-12 L10,-12 L14,8 L3,16 C4,34 9,46 20,51 L-20,51 C-9,46 -4,34 -3,16 L-14,8Z"/>`,
	`<path d="M0,-55 C11,-33 25,-14 41,0 C25,14 11,33 0,55 C-11,33 -25,14 -41,0 C-25,-14 -11,-33 0,-55Z"/>`,
	`<path d="M0,51 C-9,30 -50,10 -50,-20 C-50,-39 -37,-49 -24,-49 C-12,-49 -3,-41 0,-30 C3,-41 12,-49 24,-49 C37,-49 50,-39 50,-20 C50,10 9,30 0,51Z"/>`,
	`<path d="M0,-54 C9,-33 49,-12 49,16 C49,33 37,41 25,41 C15,41 7,36 3,27 C4,39 9,48 20,52 L-20,52 C-9,48 -4,39 -3,27 C-7,36 -15,41 -25,41 C-37,41 -49,33 -49,16 C-49,-12 -9,-33 0,-54Z"/>`,
];
export const pip = (s, x, y, size, rot = 0, fill = col(s), extra = "") =>
	`<g transform="translate(${x},${y}) rotate(${rot}) scale(${size / 100})" fill="${fill}" ${extra}>${PIP[s]}</g>`;

export const st = (w = 1.6, c = INK) => `stroke="${c}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
// vlak met omlijning, lijn, parel, herhaling, gespiegeld links en rechts
export const P = (d, fill, w = 1.6, c = INK) => `<path d="${d}" fill="${fill}" fill-rule="evenodd" ${st(w, c)}/>`;
export const Ln = (d, w = 1.4, c = INK) => `<path d="${d}" fill="none" ${st(w, c)}/>`;
export const gem = (x, y, r, fill, w = 1) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" ${st(w)}/>`;
export const rep = (n, fn) => Array.from({ length: n }, (_, i) => fn(i)).join("");
export const both = (fn) => fn(-1) + fn(1);
export const flip = (svg) => svg + `<g transform="scale(-1,1)">${svg}</g>`;

export function leaf(x, y, a, l, fill = GOLD) {
	return `<path transform="translate(${x.toFixed(1)},${y.toFixed(1)}) rotate(${a.toFixed(1)})" d="M0,0 C${l * 0.25},${-l * 0.3} ${l * 0.75},${-l * 0.28} ${l},0 C${l * 0.75},${l * 0.28} ${l * 0.25},${l * 0.3} 0,0Z" fill="${fill}" stroke="${DGOLD}" stroke-width="0.8"/>`;
}
