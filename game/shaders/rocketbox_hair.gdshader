shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;
// Haar, wenkbrauwen en wimpers van de realistische personages: kaarten met alpha. Alpha-scissor (geen sortering nodig,
// werpt schaduw) met alpha-to-coverage voor zachte randen als MSAA aan staat.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float alpha_cut = 0.42;
uniform float rough = 0.8;
uniform float spec = 0.07;      // laag: anders spiegelen de haarkaarten de lucht als witte banen
uniform float albedo_gain = 1.0;
uniform vec3 dye : source_color = vec3(1.0);   // haarkleur voor grijze haartexturen (character creator)
instance uniform float gone = 0.0;  // 0 = gewoon, 1 = weg (AvatarLeave: van tafel weglopen)
// Paardenstaart/beweging (review VT-079): het laatste stuk haar achter het hoofd volgt de hoofdbeweging met
// vertraging (veer, zie RocketboxRig). In rustruimte van de kop (Z omhoog, +Y = achterkant).
uniform float hair_tail_top = 0.0;   // 0 = uit
uniform float hair_tail_bot = 0.0;
uniform float hair_back_y = 0.0;
uniform float hair_break = 0.0;      // 0..1: silhouet breken met kleine plukken (krullen, review VT-078)
instance uniform vec3 hair_sway = vec3(0.0);

void vertex() {
	if (hair_tail_top > 0.0) {
		float w = (1.0 - smoothstep(hair_tail_bot, hair_tail_top, VERTEX.z)) * smoothstep(hair_back_y, hair_back_y + 0.07, VERTEX.y);
		VERTEX += hair_sway * w;
	}
	if (hair_break > 0.0) {
		float n = sin(VERTEX.x * 41.0 + VERTEX.y * 27.0) * sin(VERTEX.z * 33.0 + VERTEX.y * 47.0);
		float n2 = sin(VERTEX.x * 79.0 - VERTEX.y * 61.0 + VERTEX.z * 57.0);
		VERTEX += NORMAL * ((n * 0.0085 + n2 * 0.0035) * hair_break);
		VERTEX.z += n2 * 0.0035 * hair_break;
	}
}

void fragment() {
	if (gone > 0.0 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) < gone) {
		discard;
	}
	vec4 c = texture(albedo_tex, UV);
	// kaarten die we bijna van opzij zien iets donkerder: verbergt de platte "plank" van een haarkaart
	float facing = abs(dot(normalize(NORMAL), VIEW));
	c.rgb *= dye;
	ALBEDO = c.rgb * albedo_gain * mix(0.62, 1.0, smoothstep(0.05, 0.55, facing));
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ROUGHNESS = rough;
	SPECULAR = spec;
	BACKLIGHT = c.rgb * 0.25;
}
