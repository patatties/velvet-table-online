shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;
// Tweede pas: alleen de halfdoorzichtige randen die de scissor-pas weggooit (zie rocketbox_hair_fringe).
#include "metahuman_hair.gdshaderinc"

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	if (c.a >= alpha_cut || c.a < 0.04) {
		discard;
	}
	ALBEDO = hair_albedo(c.rgb, NORMAL, VIEW);
	ALPHA = smoothstep(0.04, alpha_cut, c.a) * 0.9 * (1.0 - gone);
	ROUGHNESS = 0.85;
	SPECULAR = 0.05;
}
