shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "common.gdshaderinc"
// Teakhouten dek: planken in de lengterichting (z), zwarte naden, verspringende kopse naden, nerf.

uniform vec3 wood_a : source_color = vec3(0.62, 0.40, 0.20);
uniform vec3 wood_b : source_color = vec3(0.45, 0.27, 0.12);
uniform vec3 seam_color : source_color = vec3(0.025, 0.02, 0.015);
uniform float plank_width = 0.075;
uniform float plank_length = 1.35;
uniform float seam_width = 0.0045;
uniform float wetness = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float plank_height(vec2 p, out float plank_id, out float along) {
	float col = floor(p.x / plank_width);
	float off = hash11(col * 7.31) * plank_length;
	float q = p.y + off;
	float row = floor(q / plank_length);
	plank_id = hash21(vec2(col, row));
	along = fract(q / plank_length);
	float fx = fract(p.x / plank_width);
	float edge_x = min(fx, 1.0 - fx) * plank_width;
	float edge_z = min(along, 1.0 - along) * plank_length;
	float groove = smoothstep(seam_width, seam_width * 0.2, edge_x);
	float groove2 = smoothstep(seam_width * 0.8, seam_width * 0.1, edge_z);
	return max(groove, groove2);
}

void fragment() {
	vec2 p = wpos.xz;
	float id;
	float along;
	float g = plank_height(p, id, along);
	// nerf: lange strepen in de lengterichting van de plank
	float grain = fbm(vec2(p.x * 95.0 + id * 31.0, p.y * 2.2 + id * 13.0));
	float fine = vnoise(vec2(p.x * 380.0, p.y * 9.0));
	vec3 base = mix(wood_a, wood_b, clamp(id * 0.8 + grain * 0.6 - 0.2, 0.0, 1.0));
	base *= 0.86 + 0.28 * grain + 0.08 * fine;
	base = mix(base, base * vec3(1.05, 0.92, 0.8), smoothstep(0.55, 0.9, hash21(vec2(floor(p.x / plank_width), 3.0))));
	vec3 col = mix(base, seam_color, g);
	ALBEDO = col * (1.0 - wetness * 0.25);
	ROUGHNESS = mix(0.72, 0.28, wetness) + (1.0 - g) * 0.1 * (fine - 0.5);
	SPECULAR = 0.4;
	AO = 1.0 - g * 0.8;
	AO_LIGHT_AFFECT = 0.7;
	// kleine groeven in de normaal
	float e = 0.0012;
	float id2;
	float al2;
	float hx = plank_height(p + vec2(e, 0.0), id2, al2) - plank_height(p - vec2(e, 0.0), id2, al2);
	float hz = plank_height(p + vec2(0.0, e), id2, al2) - plank_height(p - vec2(0.0, e), id2, al2);
	float gr = (grain - 0.5) * 0.15;
	NORMAL_MAP = normalize(vec3(-hx * 0.6 - gr * 0.2, -hz * 0.6, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
}
