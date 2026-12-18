shader_type spatial;
render_mode diffuse_burley;
// Pokerfiche: kleur met witte randstrepen (inlay) rondom, een ringlijn, een lichte middenschijf met het embleem en
// het coupurecijfer. Elke waarde heeft een eigen aantal randblokjes (ook in grijstinten herkenbaar) en de rand is
// analytisch geantialiased met fwidth, zodat de rand op afstand rustig blijft (geen witte beeldgruis, review VT-042).

uniform vec3 base_color : source_color = vec3(0.7, 0.1, 0.1);
uniform vec3 stripe_color : source_color = vec3(0.92, 0.9, 0.84);
uniform vec3 inlay_color : source_color = vec3(0.85, 0.8, 0.7);
uniform float chip_radius = 0.03;
uniform int segments = 8;           // randblokjes rondom (per waarde verschillend, zie ChipStack.PATTERNS)
uniform float edge_duty = 0.4;      // deel van elk segment dat inleg is
uniform int chip_value = 0;         // coupurewaarde, als cijfer in de middenschijf
uniform sampler2D emblem_tex : hint_default_transparent, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_emblem = false;
uniform float side_simple = 0.0;    // review R2-068: 1 = rustig, laag-contrast zijpatroon (het bovenvlak blijft gedetailleerd)

varying vec3 lp;
varying vec3 ln;

// 3 x 5 bitmap per cijfer (rijen van boven naar beneden, 3 bits per rij, bit 0 = linkerkolom)
int digit_bits(int d) {
	if (d == 0) { return 31599; }   // 111 101 101 101 111
	if (d == 1) { return 29874; }   // 010 110 010 010 111
	if (d == 2) { return 31183; }   // 111 001 111 100 111
	if (d == 3) { return 29647; }   // 111 001 111 001 111
	if (d == 4) { return 5101; }    // 101 101 111 001 001
	if (d == 5) { return 29671; }   // 111 100 111 001 111
	if (d == 6) { return 31719; }   // 111 100 111 101 111
	if (d == 7) { return 5263; }    // 111 001 010 010 010
	if (d == 8) { return 31727; }   // 111 101 111 101 111
	if (d == 9) { return 29679; }   // 111 101 111 001 111
	return 0;
}

int value_digit(int v, int from_right) {
	int q = v;
	for (int i = 0; i < from_right; i++) {
		q /= 10;
	}
	return q - (q / 10) * 10;
}

int value_digits(int v) {
	int n = 1;
	while (v >= 10) {
		v /= 10;
		n += 1;
	}
	return n;
}

// 1 als de cel op (col, rij) van teken `d` gevuld is
float digit_bit(int d, int col, int row) {
	if (col < 0 || col > 2 || row < 0 || row > 4) { return 0.0; }
	int bit = row * 3 + col;
	return float((digit_bits(d) >> bit) & 1);
}

// Cijferwaarde in de middenschijf: pixel in fiche-eenheden (r = 0..1), 4-voudig gesampled voor zachte randjes.
float value_label(vec2 p) {
	int v = chip_value;
	if (v <= 0) { return 0.0; }
	int n = value_digits(v);
	float ch = min(0.34, (0.80 / float(n)) * (5.0 / 3.0) * 0.72);
	float cw = ch * 0.6;
	float slot = 0.80 / float(n);
	float x0 = -slot * float(n) * 0.5;
	float ink = 0.0;
	for (int sy = 0; sy < 2; sy++) {
		for (int sx = 0; sx < 2; sx++) {
			vec2 q = p + (vec2(float(sx), float(sy)) - 0.5) * vec2(0.012, 0.02);
			float fx = (q.x - x0) / slot;
			if (fx < 0.0 || fx >= float(n)) { continue; }
			int idx = int(floor(fx));
			float lx = (fx - float(idx)) * slot + (slot - cw) * 0.5;
			float ly = q.y + ch * 0.5;
			if (lx < 0.0 || lx > cw || ly < 0.0 || ly > ch) { continue; }
			int d = value_digit(v, n - 1 - idx);
			// y omhoog = bovenkant van het cijfer (rij 0)
			int col = int(floor(lx / cw * 3.0));
			int row = int(floor(ly / ch * 5.0));
			ink += digit_bit(d, col, row);
		}
	}
	return ink * 0.25;
}

// Dekking van een inlegblokje in een rondlopend patroon van `segments` blokjes, geantialiased.
float stripe_mask(float ang, float fw) {
	float segf = ang * float(segments);
	// ver van de camera valt een blokje kleiner uit dan een pixel: dan vloeit het patroon uit (geen beeldgruis)
	// review R2-068: eerder uitfaden (vanaf fw 0.08), zodat de witte randjes op afstand geen zaagpatroon meer maken
	float fade = clamp(1.0 - (fw - 0.08) * 2.2, 0.0, 1.0);
	float fw_c = clamp(fw, 0.0001, 0.5);
	float s = fract(segf);
	float d = abs(s - 0.5);
	float hd = edge_duty * 0.5;
	float m = 1.0 - smoothstep(hd - fw_c, hd + fw_c, d);
	return m * fade;
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec2 pn = lp.xz / chip_radius;
	float r = length(pn);
	float ang = atan(lp.z, lp.x) / 6.28318 + 0.5;
	// hoekvoetafdruk van een pixel (zonder de naad van atan): rustige filtering onder een schuine hoek
	float fw = max(length(fwidth(pn)) / max(r, 0.05) * float(segments) * 0.5, 0.0001);
	vec3 col = base_color;
	float rough = 0.5;     // klei is mat: te glad en het bovenvlak spiegelt de lucht (leek een gat)
	if (abs(ln.y) > 0.8) {
		// bovenvlak
		float spot = stripe_mask(ang, fw) * smoothstep(0.80, 0.83, r);
		float ring = smoothstep(0.012, 0.0, abs(r - 0.72));
		float disc = smoothstep(0.64, 0.62, r);
		float disc_ring = smoothstep(0.012, 0.0, abs(r - 0.54));
		col = mix(col, stripe_color, max(spot, ring * 0.9));
		col = mix(col, inlay_color, disc);
		col = mix(col, base_color * 0.85, disc_ring * disc);
		// coupurecijfer in de middenschijf, donkerder dan de inleg (leesbaar op elke kleur)
		float lab = value_label(lp.xz / chip_radius);
		vec3 ink = mix(base_color * 0.26, vec3(0.05, 0.04, 0.03), 0.4);
		col = mix(col, ink, lab * disc * 0.92);
		rough = mix(0.58, 0.66, disc);
		if (has_emblem) {
			// embleem als watermerk achter het cijfer, in de kleur van de fiche gedrukt (onderkant gespiegeld)
			vec2 euv = vec2(lp.x, lp.z * sign(ln.y)) / (chip_radius * 1.02) + 0.5;
			float e = texture(emblem_tex, euv).a * disc * (1.0 - lab);
			float lum = dot(base_color, vec3(0.3, 0.59, 0.11));
			col = mix(col, base_color * mix(0.8, 0.3, smoothstep(0.35, 0.6, lum)), e * 0.45);
		}
	} else {
		// zijkant en afschuining: strepen in de lengte. Review R2-068: het drukke zaagpatroon op de zijkant is
		// vereenvoudigd (laag contrast, snel fadend met de kijkafstand); het bovenvlak hierboven houdt embleem, inlay
		// en het coupurecijfer volledig.
		float stripe = stripe_mask(ang, fw);
		float vis = mix(1.0, 0.18, clamp(side_simple, 0.0, 1.0));
		col = mix(base_color * mix(0.90, 0.80, clamp(side_simple, 0.0, 1.0)), stripe_color, stripe * vis);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	CLEARCOAT = 0.08;
	CLEARCOAT_ROUGHNESS = 0.45;
}
