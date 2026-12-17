shader_type spatial;
render_mode unshaded;
// Skyline-gebouw met procedurele verlichte ramen. UV is in meters (zie stage_kit.uv_box).
#include "common.gdshaderinc"

uniform vec3 wall_color : source_color = vec3(0.012, 0.014, 0.022);
uniform vec3 warm_color : source_color = vec3(1.0, 0.72, 0.4);
uniform vec3 cool_color : source_color = vec3(0.62, 0.78, 1.0);
uniform float win_w = 1.5;
uniform float floor_h = 1.35;
uniform float lit_fraction = 0.42;
uniform float energy = 2.4;
uniform float seed = 0.0;

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031 + seed);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 cell = vec2(UV.x / win_w, UV.y / floor_h);
	vec2 id = floor(cell);
	vec2 f = fract(cell);
	// raam binnen de gevel met kozijnrand
	float fx = smoothstep(0.14, 0.2, f.x) * smoothstep(0.86, 0.8, f.x);
	float fy = smoothstep(0.22, 0.28, f.y) * smoothstep(0.82, 0.76, f.y);
	float mask = fx * fy;
	float r = h21(id);
	float on = step(1.0 - lit_fraction, r);
	// verdiepingen kunnen in staven oplichten
	float band = step(0.72, h21(vec2(floor(id.y / 3.0), 7.3)));
	on = max(on, band * step(0.45, h21(id + 11.0)));
	float tone = h21(id + 3.7);
	vec3 wc = mix(warm_color, cool_color, step(0.68, tone));
	vec3 col = wall_color;
	// zwakke gevelreflectie + raamlicht
	col += wall_color * 1.8;
	float flick = 0.55 + 0.45 * h21(id + 9.1);
	col = mix(col, wc * (0.5 + 0.8 * tone) * energy * flick, mask * on);
	// some dim unlit windows with glass sheen
	col = mix(col, vec3(0.03, 0.04, 0.06), mask * (1.0 - on) * 0.7);
	ALBEDO = col;
}
