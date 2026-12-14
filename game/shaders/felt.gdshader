shader_type spatial;
render_mode diffuse_burley;
#include "common.gdshaderinc"
// Pokervilt: fijne vezelruis, zachte wolkerigheid in de nap, lichte normaal en dof glans.

uniform vec3 felt_color : source_color = vec3(0.02, 0.19, 0.10);
uniform float fiber_scale = 160.0;
uniform float cloud_scale = 7.0;
uniform float sheen = 0.55;

varying vec3 lpos;
varying vec3 vnrm;

void vertex() {
	lpos = VERTEX * model_scale(MODEL_MATRIX);
}

void fragment() {
	vec2 p = lpos.xz;
	float fine = vnoise(p * fiber_scale) * 0.6 + vnoise(p * fiber_scale * 2.3 + 11.0) * 0.4;
	float cloud = fbm(p * cloud_scale);
	vec3 col = felt_color * (0.82 + 0.36 * cloud) * (0.9 + 0.2 * fine);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
	RIM = sheen;
	RIM_TINT = 0.7;
	float e = 0.0015;
	float hx = (vnoise((p + vec2(e, 0.0)) * fiber_scale) - vnoise((p - vec2(e, 0.0)) * fiber_scale));
	float hz = (vnoise((p + vec2(0.0, e)) * fiber_scale) - vnoise((p - vec2(0.0, e)) * fiber_scale));
	NORMAL_MAP = normalize(vec3(-hx * 0.35, -hz * 0.35, 1.0)) * 0.5 + 0.5;
}
