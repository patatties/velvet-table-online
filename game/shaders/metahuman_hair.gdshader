shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, alpha_to_coverage;
// Kern van de haarkaarten: alpha-scissor met alpha-to-coverage (geen sortering nodig).
#include "metahuman_hair.gdshaderinc"

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = hair_albedo(c.rgb, NORMAL, VIEW);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ROUGHNESS = 0.85;
	SPECULAR = 0.05;
}
