shader_type spatial;
render_mode diffuse_burley;
#include "common.gdshaderinc"
// Gelakt donker hout met clearcoat. De nerf loopt langs de gekozen lokale as (0 = x, 1 = y, 2 = z).

uniform vec3 wood_dark : source_color = vec3(0.07, 0.03, 0.018);
uniform vec3 wood_light : source_color = vec3(0.19, 0.095, 0.05);
uniform int grain_axis = 0;
uniform float across_scale = 60.0;
uniform float along_scale = 4.0;
uniform float roughness_base = 0.36;
uniform float clearcoat_amount = 1.0;

varying vec3 lpos;

void vertex() {
	lpos = VERTEX * model_scale(MODEL_MATRIX);
}

void fragment() {
	float al = grain_axis == 0 ? lpos.x : (grain_axis == 1 ? lpos.y : lpos.z);
	float ac = grain_axis == 0 ? lpos.y + lpos.z * 0.73 : (grain_axis == 1 ? lpos.x + lpos.z * 0.73 : lpos.x + lpos.y * 0.73);
	vec2 g = vec2(ac * across_scale, al * along_scale);
	float rings = fbm(g * vec2(0.35, 0.5));
	float stripes = sin(ac * across_scale * 0.9 + rings * 9.0) * 0.5 + 0.5;
	float fine = vnoise(vec2(ac * across_scale * 5.0, al * along_scale * 0.8));
	float t = clamp(stripes * 0.5 + rings * 0.55 + fine * 0.15 - 0.12, 0.0, 1.0);
	ALBEDO = mix(wood_dark, wood_light, t);
	ROUGHNESS = roughness_base + 0.08 * fine;
	SPECULAR = 0.5;
	CLEARCOAT = clearcoat_amount;
	CLEARCOAT_ROUGHNESS = 0.05;
}
