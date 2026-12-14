shader_type spatial;
render_mode diffuse_burley;
#include "common.gdshaderinc"
// Pokervilt: fijne vezelruis, zachte wolkerigheid in de nap, lichte normaal en dof glans.

uniform vec3 felt_color : source_color = vec3(0.02, 0.19, 0.10);
uniform float fiber_scale = 160.0;
uniform float cloud_scale = 7.0;
uniform float sheen = 0.55;
// Goudopdruk van het logo, "ingeweven": de vezels van het vilt lopen door de opdruk heen.
uniform sampler2D print_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_print = false;
uniform vec4 print_rect = vec4(0.0, -0.66, 0.5, 0.19);   // midden x, midden z, halve breedte, halve diepte (m)
uniform vec3 print_gold : source_color = vec3(0.80, 0.63, 0.32);
uniform float print_strength = 0.85;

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
	float pr = 0.0;
	if (has_print) {
		vec2 puv = (p - (print_rect.xy - print_rect.zw)) / (2.0 * print_rect.zw);
		if (puv.x > 0.0 && puv.x < 1.0 && puv.y > 0.0 && puv.y < 1.0) {
			vec4 t = texture(print_tex, puv);
			pr = t.a * print_strength * (0.78 + 0.22 * fine);
			vec3 gold = print_gold * mix(0.75, 1.15, dot(t.rgb, vec3(0.33))) * (0.85 + 0.25 * cloud);
			col = mix(col, gold, pr);
		}
	}
	ALBEDO = col;
	ROUGHNESS = mix(1.0, 0.55, pr);
	METALLIC = pr * 0.55;
	SPECULAR = mix(0.05, 0.5, pr);
	RIM = sheen;
	RIM_TINT = 0.7;
	float e = 0.0015;
	float hx = (vnoise((p + vec2(e, 0.0)) * fiber_scale) - vnoise((p - vec2(e, 0.0)) * fiber_scale));
	float hz = (vnoise((p + vec2(0.0, e)) * fiber_scale) - vnoise((p - vec2(0.0, e)) * fiber_scale));
	NORMAL_MAP = normalize(vec3(-hx * 0.35, -hz * 0.35, 1.0)) * 0.5 + 0.5;
}
