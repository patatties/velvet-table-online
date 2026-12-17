shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Procedureel marmer met aders en een zachte glans. UV in (0..1) per vlak; `scale` herhaalt het patroon.
#include "common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.9, 0.89, 0.86);
uniform vec3 vein_color : source_color = vec3(0.42, 0.41, 0.4);
uniform float scale = 3.0;
uniform float vein_strength = 0.6;
uniform float roughness = 0.18;
uniform float clearcoat_amount = 0.5;

void fragment() {
	vec2 p = UV * scale;
	// twee vervormde aders (domein-warp) plus fijne nevel
	float w = fbm(p * 0.7);
	vec2 q = p + vec2(w, fbm(p * 0.7 + vec2(5.2, 1.3))) * 1.6;
	float v1 = abs(sin((q.x + q.y * 0.55) * 3.0 + fbm(q * 1.7) * 4.0));
	float vein = smoothstep(0.075, 0.0, v1);
	float v2 = abs(sin((q.x * 0.6 - q.y) * 5.0 + w * 5.0));
	vein = max(vein, smoothstep(0.035, 0.0, v2) * 0.55);
	float cloud = fbm(p * 2.6) * 0.18;
	vec3 col = mix(base_color * (0.86 + cloud), vein_color, clamp(vein * vein_strength, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = roughness + cloud * 0.25;
	SPECULAR = 0.55;
	CLEARCOAT = clearcoat_amount;
	CLEARCOAT_ROUGHNESS = 0.08;
}
