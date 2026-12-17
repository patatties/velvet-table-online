shader_type spatial;
render_mode unshaded;
// Skyline-gebouw met procedurele verlichte ramen. UV is in meters (zie stage_kit.uv_box).
// Grote donkere zones per verdieping (kantoorblokken), lichtsterkte verschilt per gebouw en het contrast zakt met de
// afstand tot de nevel (review VT-088: geen druk raster van witte puntjes).
#include "common.gdshaderinc"

uniform vec3 wall_color : source_color = vec3(0.012, 0.014, 0.022);
uniform vec3 warm_color : source_color = vec3(1.0, 0.72, 0.4);
uniform vec3 cool_color : source_color = vec3(0.62, 0.78, 1.0);
uniform vec3 haze_color : source_color = vec3(0.07, 0.065, 0.11);
uniform float win_w = 1.5;
uniform float floor_h = 1.35;
uniform float lit_fraction = 0.42;
uniform float energy = 2.4;
uniform float seed = 0.0;
uniform float far_start = 110.0;
uniform float far_end = 420.0;

varying vec3 b_origin;

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031 + seed);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	b_origin = MODEL_MATRIX[3].xyz;
}

void fragment() {
	vec2 cell = vec2(UV.x / win_w, UV.y / floor_h);
	vec2 id = floor(cell);
	vec2 f = fract(cell);
	// raam binnen de gevel met kozijnrand
	float fx = smoothstep(0.16, 0.23, f.x) * smoothstep(0.84, 0.77, f.x);
	float fy = smoothstep(0.24, 0.31, f.y) * smoothstep(0.80, 0.73, f.y);
	float mask = fx * fy;
	// per gebouw eigen helderheid en eigen ritme van donkere zones
	float bseed = h21(b_origin.xz * 0.137 + 3.1);
	float b_bright = mix(0.45, 1.12, bseed);
	float zone = floor(id.y / 4.0);                 // verdiepingen in blokken van 4
	float bay = floor(id.x / 3.0);                  // raamkolommen in baaien van 3
	float dark_zone = step(0.58, h21(vec2(zone * 3.17 + bseed * 19.0, bseed * 7.0)));
	float dark_bay = step(0.62, h21(vec2(bay * 5.31 + bseed * 11.0, zone * 1.7)));
	float dark = max(dark_zone, dark_bay);
	float r = h21(id + vec2(bseed * 37.0, seed));
	float lit_frac = lit_fraction * mix(1.0, 0.18, dark);
	float on = step(1.0 - lit_frac, r);
	// hele verdiepingen in een baai kunnen samen oplichten (kantooretage), maar niet in een donker blok
	float band = step(0.80, h21(vec2(floor(id.y / 2.0) * 2.3 + bseed * 5.0, bay * 1.9 + 7.3)));
	on = max(on, band * step(0.45, h21(id + 11.0)) * (1.0 - dark));
	float tone = h21(id + 3.7);
	vec3 wc = mix(warm_color, cool_color, step(0.7, tone));
	vec3 col = wall_color;
	// zwakke gevelreflectie + raamlicht
	col += wall_color * 1.8;
	float flick = 0.6 + 0.4 * tone;
	col = mix(col, wc * (0.45 + 0.55 * tone) * energy * b_bright * flick, mask * on);
	// donkere ramen met glans
	col = mix(col, vec3(0.028, 0.036, 0.055), mask * (1.0 - on) * 0.65);
	// contrast zakt met de afstand: verre torens zakken weg in de nevel
	float far = smoothstep(far_start, far_end, length(VERTEX));
	vec3 haze = haze_color * (0.75 + 0.5 * bseed);
	col = mix(col, haze, far * 0.72);
	ALBEDO = col;
}
